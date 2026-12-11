// Loopback-only simulator services. Calls the same Edge handler and database rules as production.
import {
  handler,
  json,
  photoContent,
} from "../supabase/functions/_shared/api.ts";
const base = Deno.env.get("SUPABASE_URL")!;
const interruptedUploads = new Set<string>();
const lit = (s: unknown) => "'" + String(s).replaceAll("'", "''") + "'";
async function query(sql: string) {
  const p = new Deno.Command("psql", {
    args: ["-XAtq", "-v", "ON_ERROR_STOP=1"],
    stdin: "piped",
    stdout: "piped",
    stderr: "piped",
  }).spawn();
  const writer = p.stdin.getWriter();
  await writer.write(new TextEncoder().encode(sql));
  await writer.close();
  const r = await p.output();
  if (!r.success) {
    throw new Error(
      new TextDecoder().decode(r.stderr).split("\n")[0].replace(
        /^ERROR:\s*/,
        "",
      ),
    );
  }
  return new TextDecoder().decode(r.stdout).trim();
}
const methods: Record<string, string[]> = {
  raft_action: ["actor", "command", "args"],
  raft_billing: ["actor", "product", "expires", "observed"],
  raft_invite_preview: ["token"],
};
async function user(req: Request) {
  const token = req.headers.get("Authorization")?.replace(/^Bearer /, "") ?? "";
  return /^[a-f\d-]{36}$/i.test(token)
    ? await query(
      "select user_id from auth.dev_sessions where token=" + lit(token) +
        " and expires>now()",
    )
    : "";
}
Deno.serve(
  { hostname: "127.0.0.1", port: Number(new URL(base).port) },
  async (req) => {
    try {
      const url = new URL(req.url), path = url.pathname;
      if (path === "/dev/signin" && req.method === "POST") {
        const id = await query(
          "insert into auth.users default values returning id",
        );
        const token = await query(
          "insert into auth.dev_sessions(user_id) values(" + lit(id) +
            ") returning token",
        );
        return json({
          access_token: token,
          refresh_token: token,
          expires_in: 604800,
          user: { id },
        });
      }
      if (path === "/dev/trial" && req.method === "POST") {
        const id = await user(req);
        if (!id) return json({}, 401);
        await query(
          "select public.raft_billing(" + lit(id) +
            ",'local-trial',now()+interval '7 days',now())",
        );
        return json({});
      }
      if (path === "/auth/v1/user") {
        const id = await user(req);
        return id ? json({ id }) : json({}, 401);
      }
      if (path === "/auth/v1/token") {
        const b = await req.json(),
          id = await query(
            "select user_id from auth.dev_sessions where token=" +
              lit(b.refresh_token) + " and expires>now()",
          );
        return id
          ? json({
            access_token: b.refresh_token,
            refresh_token: b.refresh_token,
            expires_in: 3600,
            user: { id },
          })
          : json({}, 401);
      }
      if (path === "/dev/uploads" && req.method === "POST") {
        const id = await user(req);
        if (!id) return json({}, 401);
        const pairID = await query(
          "select pair_id from raft.members where active and user_id=" +
            lit(id),
        );
        if (!pairID) return json({}, 409);
        const { online } = await req.json();
        if (online) interruptedUploads.delete(pairID);
        else interruptedUploads.add(pairID);
        return json({ online });
      }
      if (
        path.startsWith("/storage/v1/object/workouts/") &&
        req.method === "POST" && interruptedUploads.size
      ) {
        const pairID =
          path.slice("/storage/v1/object/workouts/".length).split("/")[0];
        if (interruptedUploads.has(pairID)) {
          return json({
            error: "The local upload service is temporarily unavailable.",
          }, 503);
        }
      }
      if (path === "/functions/v1/photo-content") {
        return await photoContent(
          req,
        );
      }
      if (path.startsWith("/functions/v1/")) {
        return await handler(
          path.split("/").pop()!,
        )(req);
      }
      if (
        path.startsWith("/storage/v1/object/sign/workouts/") &&
        req.method === "GET"
      ) {
        const name = path.slice("/storage/v1/object/sign/workouts/".length);
        const sig = url.searchParams.get("token") ?? "",
          expires = Number(url.searchParams.get("expires"));
        if (!Number.isFinite(expires) || Date.now() > expires) {
          return json(
            {},
            403,
          );
        }
        const data = await query(
          "select encode(jpeg,'hex') from auth.dev_photos where name=" +
            lit(name) + " and md5(signature::text||" + lit(expires) + ")=" +
            lit(sig),
        );
        if (!data) return json({}, 404);
        return new Response(
          Uint8Array.from(data.match(/../g)!, (s) => parseInt(s, 16)),
          {
            headers: {
              "Content-Type": "image/jpeg",
              "Cache-Control": "private, no-store",
            },
          },
        );
      }
      if (
        req.headers.get("apikey") !== Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")
      ) return json({}, 403);
      if (path.startsWith("/rest/v1/rpc/")) {
        const fn = path.split("/").pop()!, keys = methods[fn];
        if (!keys) return json({}, 404);
        const b = await req.json();
        const args = keys.map((k) =>
          lit(typeof b[k] === "object" ? JSON.stringify(b[k]) : b[k])
        );
        const out = await query("select " + fn + "(" + args.join(",") + ")");
        return out
          ? json(JSON.parse(out))
          : new Response(null, { status: 204 });
      }
      if (path.startsWith("/storage/v1/object/sign/workouts/")) {
        const name = path.slice("/storage/v1/object/sign/workouts/".length),
          expires = Date.now() + 3600000;
        const token = await query(
          "select md5(signature::text||" + lit(expires) +
            ") from auth.dev_photos where name=" + lit(name),
        );
        return token
          ? json({
            signedURL: "/object/sign/workouts/" + name + "?expires=" + expires +
              "&token=" + token,
          })
          : json({}, 404);
      }
      if (path.startsWith("/storage/v1/object/workouts/")) {
        const name = path.slice("/storage/v1/object/workouts/".length);
        const bytes = new Uint8Array(await req.arrayBuffer());
        const hex = Array.from(bytes, (b) => b.toString(16).padStart(2, "0"))
          .join("");
        const stored = await query(
          "insert into auth.dev_photos(name,jpeg) values(" + lit(name) +
            ",decode(" + lit(hex) +
            ",'hex')) on conflict do nothing returning name",
        );
        if (stored) {
          await query(
            "insert into storage.objects(bucket_id,name) values('workouts'," +
              lit(name) + ") on conflict do nothing",
          );
        }
        return stored ? json({}) : json({ error: "Duplicate" }, 409);
      }
      return json({}, 404);
    } catch (e) {
      return json({ code: "P0001", message: (e as Error).message }, 400);
    }
  },
);

// Complete development-account cleanup and rollovers without external services.
setInterval(async () => {
  try {
    await query("select raft_maintenance()");
    await query(
      "delete from auth.dev_photos using raft.garbage where name=path; delete from storage.objects using raft.garbage where bucket_id='workouts' and name=path; delete from raft.garbage;",
    );
    await query(
      "delete from auth.users using raft.delete_users where auth.users.id=raft.delete_users.id; delete from raft.delete_users where not exists(select from auth.users a where a.id=raft.delete_users.id);",
    );
  } catch (error) {
    console.error("Local maintenance:", (error as Error).message);
  }
}, 60_000);

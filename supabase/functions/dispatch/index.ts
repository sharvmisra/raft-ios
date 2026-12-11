import { env, json, photoLink, rpc, service } from "../_shared/api.ts";
import { revokeAppleGrant } from "../_shared/apple.ts";
const b64 = (a: Uint8Array) =>
  btoa(String.fromCharCode(...a)).replaceAll("+", "-").replaceAll("/", "_")
    .replace(/=+$/, "");
let token = "", expires = 0;
async function apnsToken() {
  if (Date.now() < expires) return token;
  const pem = env("APNS_PRIVATE_KEY").replaceAll("\\n", "\n").replace(
    /-----[^-]+-----|\s/g,
    "",
  );
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (x) => x.charCodeAt(0)),
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"],
  );
  const enc = (o: unknown) => b64(new TextEncoder().encode(JSON.stringify(o)));
  const data = enc({ alg: "ES256", kid: env("APNS_KEY_ID") }) + "." +
    enc({ iss: env("APPLE_TEAM_ID"), iat: Math.floor(Date.now() / 1000) });
  token = data + "." +
    b64(
      new Uint8Array(
        await crypto.subtle.sign(
          { name: "ECDSA", hash: "SHA-256" },
          key,
          new TextEncoder().encode(data),
        ),
      ),
    );
  expires = Date.now() + 45 * 60_000;
  return token;
}
Deno.serve(async (req) => {
  if (
    req.headers.get("Authorization") !== "Bearer " + env("RAFT_WORKER_SECRET")
  ) return json({ error: "Unauthorized" }, 401);
  const jobs = await rpc("raft_jobs", {});
  let failed = 0;
  for (const j of jobs.pushes) {
    try {
      const host = Deno.env.get("APNS_SANDBOX") === "true"
        ? "api.sandbox.push.apple.com"
        : "api.push.apple.com";
      const silent = j.kind === "refresh";
      const notification = {
        aps: {
          alert: { title: "Raft", body: j.message },
          sound: "default",
          "content-available": 1,
          "mutable-content": 1,
        },
        pair: j.pair,
        photo: j.photo
          ? await photoLink(
            j.user,
            j.photo.split("/").pop().replace(".jpg", ""),
          )
          : undefined,
      };
      const r = await fetch("https://" + host + "/3/device/" + j.token, {
        method: "POST",
        headers: {
          authorization: "bearer " + await apnsToken(),
          "apns-topic": env("APPLE_CLIENT_ID"),
          "apns-push-type": silent ? "background" : "alert",
          "apns-priority": silent ? "5" : "10",
          "apns-expiration": String(Math.floor(Date.now() / 1000) + 3600),
        },
        body: JSON.stringify(
          silent
            ? { aps: { "content-available": 1 }, pair: j.pair }
            : notification,
        ),
      });
      if (r.ok || r.status === 410) {
        await rpc("raft_ack", { kind: "push", value: j.id });
      } else failed++;
    } catch {
      failed++;
    }
  }
  for (const path of jobs.files) {
    const r = await service("/storage/v1/object/workouts/" + path, {
      method: "DELETE",
    });
    if (r.ok || r.status === 404) {
      await rpc("raft_ack", { kind: "file", value: path });
    } else failed++;
  }
  for (const id of jobs.users) {
    try {
      await revokeAppleGrant(id);
    } catch {
      failed++;
      continue;
    }
    const r = await service("/auth/v1/admin/users/" + id, { method: "DELETE" });
    if (r.ok || r.status === 404) {
      await rpc("raft_ack", { kind: "user", value: id });
    } else failed++;
  }
  return json({ failed }, failed ? 503 : 200);
});

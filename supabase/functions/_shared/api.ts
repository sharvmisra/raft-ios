type RecordJSON = Record<string, any>;
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
class TemporaryServiceError extends Error {}
function checkAvailability(response: Response) {
  if (response.status >= 500 || [408, 429].includes(response.status)) {
    throw new TemporaryServiceError(
      "The service is temporarily unavailable. Please retry.",
    );
  }
}
export function env(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error("Service configuration is incomplete");
  return value;
}
export function json(body: unknown, status = 200) {
  return Response.json(body, {
    status,
    headers: { "Cache-Control": "no-store" },
  });
}
export async function service(path: string, options: RequestInit = {}) {
  const key = env("SUPABASE_SERVICE_ROLE_KEY");
  return await fetch(env("SUPABASE_URL") + path, {
    ...options,
    headers: {
      apikey: key,
      Authorization: "Bearer " + key,
      ...options.headers,
    },
  });
}
export async function rpc(name: string, payload: RecordJSON) {
  const r = await service("/rest/v1/rpc/" + name, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  });
  checkAvailability(r);
  if (!r.ok) {
    const detail = await r.json().catch(() => ({}));
    throw new Error(
      detail.code === "P0001"
        ? detail.message
        : "The request could not be completed. Check your details.",
    );
  }
  const body = await r.text();
  return body ? JSON.parse(body) : null;
}
async function authenticate(req: Request) {
  const r = await fetch(env("SUPABASE_URL") + "/auth/v1/user", {
    headers: {
      apikey: env("SUPABASE_ANON_KEY"),
      Authorization: req.headers.get("Authorization") ?? "",
    },
  });
  checkAvailability(r);
  if (!r.ok) throw new Error("Please sign in again");
  return (await r.json()).id as string;
}
export async function signedPhoto(path: string) {
  const r = await service("/storage/v1/object/sign/workouts/" + path, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: '{"expiresIn":3600}',
  });
  if (!r.ok) throw new Error("Photo unavailable");
  return env("SUPABASE_URL") + "/storage/v1" + (await r.json()).signedURL;
}
// An hour-long link is still checked against current membership on every read.
async function photoMAC(payload: string) {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(env("SUPABASE_SERVICE_ROLE_KEY")),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const mac = new Uint8Array(
    await crypto.subtle.sign("HMAC", key, enc.encode("raft-photo:" + payload)),
  );
  return Array.from(mac, (b) => b.toString(16).padStart(2, "0")).join("");
}
export async function photoLink(actor: string, id: string) {
  const payload = [actor, id, Math.floor(Date.now() / 1000) + 3600].join(".");
  return (Deno.env.get("RAFT_PUBLIC_URL") ?? env("SUPABASE_URL")) +
    "/functions/v1/photo-content?t=" + payload + "." + await photoMAC(payload);
}
export async function photoContent(req: Request) {
  try {
    const parts = (new URL(req.url).searchParams.get("t") ?? "").split(".");
    const [actor, id, end, mac] = parts;
    if (
      parts.length !== 4 || !uuid.test(actor) || !uuid.test(id) ||
      !/^\d+$/.test(end) || Number(end) < Date.now() / 1000 ||
      mac !== await photoMAC(parts.slice(0, 3).join("."))
    ) return json({ error: "Photo unavailable" }, 403);
    const result = await rpc("raft_action", {
      actor,
      command: "photo",
      args: { id },
    });
    const source = await fetch(await signedPhoto(result.path));
    if (!source.ok) return json({ error: "Photo unavailable" }, 404);
    return new Response(source.body, {
      headers: {
        "Content-Type": "image/jpeg",
        "Cache-Control": "private, no-store",
      },
    });
  } catch {
    return json({ error: "Photo unavailable" }, 404);
  }
}
async function syncBilling(actor: string) {
  const observed = new Date().toISOString();
  const r = await fetch("https://api.revenuecat.com/v1/subscribers/" + actor, {
    headers: { Authorization: "Bearer " + env("RC_SECRET_KEY") },
  });
  checkAvailability(r);
  if (!r.ok) throw new Error("Could not refresh the subscription");
  const subscriber = (await r.json()).subscriber;
  const e =
    subscriber.entitlements[Deno.env.get("RC_ENTITLEMENT") ?? "raft_pair"];
  const until = e
    ? [e.expires_date, e.grace_period_expires_date].filter(Boolean).sort().at(
      -1,
    )
    : null;
  await rpc("raft_billing", {
    actor,
    product: e?.product_identifier ?? "",
    expires: until ?? "1970-01-01T00:00:00Z",
    observed,
  });
  if (e && until && Date.parse(until) > Date.now()) {
    const period = subscriber.subscriptions?.[e.product_identifier]
      ?.period_type;
    if (period) {
      await rpc("raft_billing_metric", {
        actor,
        kind: period === "trial" ? "trial" : "paid",
      });
    }
  }
}
export function handler(endpoint: string) {
  return async (req: Request): Promise<Response> => {
    try {
      if (req.method !== "POST") return json({ error: "Use POST" }, 405);
      if (Number(req.headers.get("content-length") ?? 0) > 5_500_000) {
        return json({ error: "Photo too large" }, 413);
      }
      const b = await req.json() as RecordJSON;
      if (endpoint === "revenuecat-webhook") {
        if (
          req.headers.get("Authorization") !==
            "Bearer " + env("RC_WEBHOOK_SECRET")
        ) return json({ error: "Unauthorized" }, 401);
        if (!b.event) return json({ error: "Missing event" }, 400);
        const ids = new Set([
          b.event.app_user_id,
          b.event.original_app_user_id,
          ...(b.event.aliases ?? []),
          ...(b.event.transferred_from ?? []),
          ...(b.event.transferred_to ?? []),
        ]);
        for (const id of ids) {
          if (typeof id === "string" && uuid.test(id)) await syncBilling(id);
        }
        return json({ ok: true });
      }
      if (endpoint === "invite-preview") {
        const preview = await rpc("raft_invite_preview", { token: b.code });
        return preview
          ? json(preview)
          : json({ error: "This invitation has expired or was used." }, 404);
      }
      const actor = await authenticate(req);
      const command = endpoint === "pair" ? String(b.command) : endpoint;
      const args: RecordJSON = endpoint === "pair" ? (b.args ?? {}) : b;
      const call = (op: string, data: RecordJSON) =>
        rpc("raft_action", { actor, command: op, args: data });
      if (command === "sync-subscription") {
        await syncBilling(actor);
        return json(await call("state", {}));
      }
      if (command === "photo") {
        await call("photo", args);
        return json({ url: await photoLink(actor, args.id) });
      }
      if (command === "submit-checkin") {
        if (
          !uuid.test(args.id) || !uuid.test(args.pairID) ||
          typeof args.jpeg !== "string" || args.jpeg.length > 5_340_000
        ) return json({ error: "Invalid photo" }, 400);
        const { pair } = await call("state", { pairID: args.pairID });
        if (!pair?.paid) {
          return json({ error: "An active pair plan is required" }, 402);
        }
        const bytes = Uint8Array.from(atob(args.jpeg), (c) => c.charCodeAt(0));
        if (
          bytes.length < 8 || bytes[0] !== 255 || bytes[1] !== 216 ||
          bytes[2] !== 255
        ) return json({ error: "Choose a JPEG photo" }, 400);
        const path = [pair.id, actor, args.id.toLowerCase() + ".jpg"].join("/");
        const upload = await service("/storage/v1/object/workouts/" + path, {
          method: "POST",
          headers: { "Content-Type": "image/jpeg", "x-upsert": "false" },
          body: bytes,
        });
        checkAvailability(upload);
        if (!upload.ok) {
          const err = await upload.json().catch(() => ({}));
          if (
            !(upload.status === 409 || err.statusCode === "409" ||
              err.error === "Duplicate")
          ) throw new Error("Upload interrupted. Please retry.");
        }
        delete args.jpeg;
      }
      return json(await call(command, args));
    } catch (error) {
      if (
        error instanceof TemporaryServiceError ||
        (error instanceof TypeError &&
          /fetch|network|connect/i.test(error.message))
      ) {
        return json({
          error: "The service is temporarily unavailable. Please retry.",
        }, 503);
      }
      const message = error instanceof Error ? error.message : "Request failed";
      return json(
        { error: message },
        message === "Please sign in again" ? 401 : 422,
      );
    }
  };
}

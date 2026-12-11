import { env, json } from "../_shared/api.ts";
import { storeAppleGrant } from "../_shared/apple.ts";
Deno.serve(async (req) => {
  try {
    const res = await fetch(env("SUPABASE_URL") + "/auth/v1/user", {
      headers: {
        apikey: env("SUPABASE_ANON_KEY"),
        Authorization: req.headers.get("Authorization") ?? "",
      },
    });
    if (!res.ok) return json({ error: "Please sign in again" }, 401);
    const user = await res.json(),
      apple = user.identities?.find((i: { provider: string }) =>
        i.provider === "apple"
      );
    if (!apple?.identity_data?.sub) {
      return json({ error: "An Apple identity is required" }, 403);
    }
    const { code } = await req.json();
    await storeAppleGrant(user.id, apple.identity_data.sub, code);
    return json({ ok: true });
  } catch {
    return json({
      error: "Apple sign-in could not be completed. Try signing in again.",
    }, 422);
  }
});

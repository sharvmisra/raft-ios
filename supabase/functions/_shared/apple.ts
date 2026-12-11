import { env, rpc } from "./api.ts";
const encode = (x: Uint8Array) => btoa(String.fromCharCode(...x));
const decode = (x: string) => Uint8Array.from(atob(x), (a) => a.charCodeAt(0));
async function aes() {
  const material = decode(env("APPLE_TOKEN_ENCRYPTION_KEY"));
  if (material.length !== 32) throw new Error("Invalid token encryption key");
  return await crypto.subtle.importKey(
    "raw",
    material,
    { name: "AES-GCM" },
    false,
    ["encrypt", "decrypt"],
  );
}
export async function storeAppleGrant(
  actor: string,
  subject: string,
  code: string,
) {
  const response = await fetch("https://appleid.apple.com/auth/token", {
    method: "POST",
    body: new URLSearchParams({
      client_id: env("APPLE_CLIENT_ID"),
      client_secret: env("APPLE_CLIENT_SECRET"),
      grant_type: "authorization_code",
      code,
    }),
  });
  if (!response.ok) {
    throw new Error(
      "Apple sign-in could not be completed. Try signing in again.",
    );
  }
  const grant = await response.json();
  const encoded = grant.id_token.split(".")[1].replaceAll("-", "+").replaceAll(
    "_",
    "/",
  );
  if (JSON.parse(atob(encoded)).sub !== subject || !grant.refresh_token) {
    throw new Error("Apple account mismatch");
  }
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const cipher = await crypto.subtle.encrypt(
    { name: "AES-GCM", iv, additionalData: new TextEncoder().encode(actor) },
    await aes(),
    new TextEncoder().encode(grant.refresh_token),
  );
  await rpc("raft_apple_grant", {
    actor,
    ciphertext: encode(iv) + "." + encode(new Uint8Array(cipher)),
  });
}
export async function revokeAppleGrant(actor: string) {
  const value = await rpc("raft_apple_grant", { actor, ciphertext: null });
  if (!value) return;
  const [iv, cipher] = value.split(".").map(decode);
  const secret = await crypto.subtle.decrypt(
    { name: "AES-GCM", iv, additionalData: new TextEncoder().encode(actor) },
    await aes(),
    cipher,
  );
  const res = await fetch("https://appleid.apple.com/auth/revoke", {
    method: "POST",
    body: new URLSearchParams({
      client_id: env("APPLE_CLIENT_ID"),
      client_secret: env("APPLE_CLIENT_SECRET"),
      token: new TextDecoder().decode(secret),
      token_type_hint: "refresh_token",
    }),
  });
  if (!res.ok) throw new Error("Apple token revocation pending");
}

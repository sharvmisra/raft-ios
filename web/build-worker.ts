// Package only the public invitation routes and the illustration for the web host.
const required = (name: string) => {
  const value = Deno.env.get(name);
  if (!value) throw new Error("Missing " + name);
  return value;
};
const settings = {
  SUPABASE_URL: required("SUPABASE_URL"),
  APPLE_TEAM_ID: required("APPLE_TEAM_ID"),
  APPLE_CLIENT_ID: required("APPLE_CLIENT_ID"),
  APP_STORE_URL: Deno.env.get("APP_STORE_URL") ?? "",
  PRIVACY_CONTACT: Deno.env.get("PRIVACY_CONTACT") ?? "",
};
if (new URL(settings.SUPABASE_URL).protocol !== "https:") {
  throw new Error("An HTTPS backend is required");
}
const output = Deno.args[0];
if (!output) throw new Error("Supply the output directory for the Worker");
const image = await Deno.readFile(
  new URL("../Shared/Stills/otter-1-happy.png", import.meta.url),
);
const imageParts: string[] = [];
for (let i = 0; i < image.length; i += 8192) {
  imageParts.push(String.fromCharCode(...image.subarray(i, i + 8192)));
}
const scratch = await Deno.makeTempDir({ prefix: "raft-worker-" });
try {
  const main = scratch + "/entry.ts";
  const source = new URL("./invitation.ts", import.meta.url).href;
  await Deno.writeTextFile(
    main,
    [
      "import {handleInvitation} from " + JSON.stringify(source) + ";",
      "const config = " + JSON.stringify(settings) + ";",
      "const base64 = " + JSON.stringify(btoa(imageParts.join(""))) + ";",
      "const readPup = async () => Uint8Array.from(atob(base64), c => c.charCodeAt(0));",
      'export default {fetch(request) {return handleInvitation(request, k => config[k] ?? "", readPup);}};',
    ].join("\n"),
  );
  await Deno.mkdir(output, { recursive: true });
  const result = await new Deno.Command(Deno.execPath(), {
    args: [
      "bundle",
      "--platform=browser",
      "--format=esm",
      "--output",
      output + "/index.js",
      main,
    ],
  }).spawn().status;
  if (!result.success) throw new Error("Worker build failed");
} finally {
  await Deno.remove(scratch, { recursive: true });
}

import { handleInvitation } from "./invitation.ts";

const get = (name: string) => Deno.env.get(name) ?? "";
const pup = () => Deno.readFile("Shared/Stills/otter-1-happy.png");
Deno.serve(
  { port: Number(get("PORT") || 8080) },
  (request) => handleInvitation(request, get, pup),
);

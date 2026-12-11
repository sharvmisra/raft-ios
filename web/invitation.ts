const clean = (v: string) =>
  v.replace(
    /[&<>"']/g,
    (c) => ({
      "&": "&amp;",
      "<": "&lt;",
      ">": "&gt;",
      '"': "&quot;",
      "'": "&#39;",
    }[c]!),
  );
const valid = (value: string) => /^[0-9a-f]{32}$/.test(value);
function page(
  title: string,
  inside: string,
  headers: Record<string, string> = {},
) {
  return new Response(
    '<!doctype html><html lang="en"><meta name="viewport" content="width=device-width,initial-scale=1"><meta charset="utf-8"><title>' +
      clean(title) +
      " · Raft</title><style>body{margin:0;background:#d1e8da;color:#183c3c;font:18px/1.5 ui-rounded,system-ui,sans-serif}main{max-width:34rem;margin:8vh auto;padding:32px}h1{font-size:2.5rem;line-height:1.08}a{color:#184f48}a.button{display:inline-block;margin:6px 0;padding:12px 20px;border-radius:30px;background:#ffad8e;color:#183c3c;text-decoration:none;font-weight:700}code{overflow-wrap:anywhere}img{width:150px;height:144px;object-fit:contain}</style><main>" +
      inside + "</main></html>",
    {
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "no-store",
        "Referrer-Policy": "no-referrer",
        "X-Content-Type-Options": "nosniff",
        ...headers,
      },
    },
  );
}
export async function handleInvitation(
  req: Request,
  get: (name: string) => string,
  pup: () => Promise<Uint8Array<ArrayBuffer>>,
): Promise<Response> {
  const u = new URL(req.url);
  if (u.pathname === "/.well-known/apple-app-site-association") {
    return Response.json({
      applinks: {
        details: [{
          appIDs: [get("APPLE_TEAM_ID") + "." + get("APPLE_CLIENT_ID")],
          components: [{ "/": "/join/*" }],
        }],
      },
    });
  }
  if (u.pathname === "/privacy") {
    return page(
      "Privacy",
      "<h1>Your cove is private.</h1><p>Raft stores your profile, workout photos, check-in times, captions, reactions, pair membership and subscription status to run your cove. Your partner can see your shared photos and progress. Reporting a photo makes it available for moderation.</p><p>Photo location metadata is removed before upload. If notifications are enabled, Raft uses a device token to deliver them. Product analytics measure app events without your workout photos or captions.</p><p>Delete a photo from its menu, end a pair in Settings, or choose Delete my account. Ending a pair keeps only your own photos accessible. Account deletion removes your data within 30 days. Subscriptions are managed through Apple.</p>" +
        (get("PRIVACY_CONTACT")
          ? "<p>Contact " + clean(get("PRIVACY_CONTACT")) + "</p>"
          : ""),
    );
  }
  if (u.pathname === "/resume") {
    const token = (req.headers.get("cookie") ?? "").match(
      /(?:^|;\s*)raft_invite=([a-f0-9]{32})(?:;|$)/,
    )?.[1];
    if (token) {
      return new Response(null, {
        status: 302,
        headers: {
          Location: "raft://join/" + token,
          "Cache-Control": "no-store",
        },
      });
    }
    return page(
      "Find your invitation",
      "<h1>Open your invitation link.</h1><p>Return to the message your partner sent and tap their link again, or paste its code in Raft.</p>",
    );
  }
  const code = u.pathname.match(/^\/join\/([a-f0-9]{32})\/?$/)?.[1];
  if (code && valid(code)) {
    const response = await fetch(
      get("SUPABASE_URL") + "/functions/v1/invite-preview",
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ code }),
      },
    );
    if (!response.ok) {
      return page(
        "Invitation unavailable",
        "<h1>This invitation has ended.</h1><p>Ask your partner for a fresh link.</p>",
      );
    }
    const { pet, name } = await response.json();
    const store = get("APP_STORE_URL");
    return page(
      "Grab a paw",
      '<img src="/pup.png" alt="A sea otter holding its stone"><h1>' +
        clean(name) + " wants to raise " + clean(pet) +
        ' with you.</h1><p>Pick a weekly workout goal and share one cove.</p><a class="button" href="raft://join/' +
        code + '">Open Raft</a>' + (store
          ? '<p><a href="' + clean(store) + '">Get Raft for iPhone</a></p>'
          : "") +
        "<p>After installing, choose “I have an invitation” and recover it from Safari, or paste this code.</p><code>" +
        code + "</code>",
      {
        "Set-Cookie": "raft_invite=" + code +
          "; Max-Age=604800; Path=/; Secure; HttpOnly; SameSite=Lax",
      },
    );
  }
  if (u.pathname === "/pup.png") {
    return new Response(
      await pup(),
      {
        headers: {
          "Content-Type": "image/png",
          "Cache-Control": "public, max-age=86400",
        },
      },
    );
  }
  return page(
    "Raft",
    '<h1>Raft</h1><p>Hold on to each other.</p><a href="/privacy">Privacy</a>',
  );
}

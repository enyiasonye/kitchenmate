// Temporary HEB sign-in capture (#43): the in-app sheet (#53) replaces it.
// Opens HEB's sign-in page, watches the clipboard for the redirect URL and hands the
// code to the heb-keepalive function at once. Tokens never reach this Mac.
//
//   HEB_KEEPALIVE_URL=... CRON_SECRET=... deno run -A --config supabase/functions/heb-keepalive/deno.json scripts/heb-connect.ts
import {
  buildAuthUrl,
  createOAuthContext,
} from "../supabase/functions/_shared/heb/auth.ts";

const endpoint = Deno.env.get("HEB_KEEPALIVE_URL");
const secret = Deno.env.get("CRON_SECRET");
if (!endpoint || !secret) {
  console.error("Set HEB_KEEPALIVE_URL and CRON_SECRET.");
  Deno.exit(1);
}

const context = createOAuthContext();
const authUrl = buildAuthUrl(context);
const redirect = `${authUrl.searchParams.get("redirect_uri")}?`;

async function clipboard(): Promise<string> {
  const { stdout } = await new Deno.Command("pbpaste").output();
  return new TextDecoder().decode(stdout);
}

/** The code from any text holding this sign-in's redirect URL, such as a copied header. */
function codeIn(text: string): string | null {
  const start = text.lastIndexOf(redirect);
  if (start < 0) return null;
  const query = text.slice(start + redirect.length).split(/[\s'"]/)[0];
  const params = new URLSearchParams(query);
  return params.get("state") === context.state ? params.get("code") : null;
}

console.log(
  `Before signing in, open Chrome's DevTools > Network and tick "Preserve log".
After signing in, filter by status-code:302, open the last request and copy the
whole Location response header (it starts with ${redirect}code=).
Be quick: the code expires in seconds.
`,
);
await new Deno.Command("open", { args: [authUrl.href] }).output();

const deadline = Date.now() + 5 * 60_000;
let code: string | null = null;
while (!(code = codeIn(await clipboard()))) {
  if (Date.now() > deadline) {
    console.error("Gave up waiting for the redirect URL.");
    Deno.exit(1);
  }
  await new Promise((resolve) => setTimeout(resolve, 500));
}

const response = await fetch(endpoint, {
  method: "POST",
  headers: { "content-type": "application/json", "x-cron-secret": secret },
  body: JSON.stringify({ code, codeVerifier: context.codeVerifier }),
});
console.log(response.status, await response.text());
Deno.exit(response.ok ? 0 : 1);

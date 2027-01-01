// Keeps the HEB token chain alive and measures how long it lasts (ADR 5).
// Called by pg_cron, and once by scripts/heb-connect.ts to hand over the sign-in code.
// Deployed with verify_jwt off: the cron secret is the only way in.
import { createClient } from "@supabase/supabase-js";
import { heb } from "../_shared/heb/auth.ts";
import { connect, type Deps, tick } from "./keepalive.ts";

const env = (name: string) => {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`${name} is not set`);
  return value;
};

const STORE = "heb";

function deps(): Deps {
  const db = createClient(
    env("SUPABASE_URL"),
    env("SUPABASE_SERVICE_ROLE_KEY"),
  );
  const rpc = async (name: string, args: Record<string, unknown>) => {
    const { data, error } = await db.rpc(name, args);
    if (error) throw new Error(`${name} failed: ${error.code}`);
    return data;
  };
  const fixed = Number(Deno.env.get("HEB_KEEPALIVE_HOURS"));
  return {
    key: env("HEB_TOKEN_KEY"),
    fixedHours: fixed > 0 ? fixed : undefined,
    now: () => new Date(),
    store: {
      claim: async () => {
        const [row] = await rpc("claim_store_refresh", { p_store_id: STORE });
        return row
          ? {
            id: row.id,
            lockId: row.refresh_lock_id,
            credential: row.credential,
            step: row.refresh_step,
          }
          : null;
      },
      finish: (claim, outcome) =>
        rpc("finish_store_refresh", {
          p_id: claim.id,
          p_lock_id: claim.lockId,
          p_ok: outcome.ok,
          p_credential: outcome.ok ? outcome.credential : null,
          p_expires_at: outcome.ok ? outcome.expiresAt : null,
          p_next_refresh_at: "nextRefreshAt" in outcome
            ? outcome.nextRefreshAt
            : null,
          p_step: outcome.ok ? outcome.step : null,
          p_error: outcome.ok ? null : outcome.error,
          p_dead: !outcome.ok && outcome.dead,
        }),
      saveConnection: async (credential, expiresAt, nextRefreshAt) => {
        await rpc("save_store_connection", {
          p_store_id: STORE,
          p_credential: credential,
          p_expires_at: expiresAt,
          p_next_refresh_at: nextRefreshAt,
        });
      },
    },
    heb,
  };
}

async function isAuthorized(req: Request): Promise<boolean> {
  const digest = async (s: string) =>
    new Uint8Array(
      await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)),
    );
  const [given, wanted] = await Promise.all([
    digest(req.headers.get("x-cron-secret") ?? ""),
    digest(env("CRON_SECRET")),
  ]);
  return given.every((byte, i) => byte === wanted[i]);
}

Deno.serve(async (req) => {
  if (req.method !== "POST" || !await isAuthorized(req)) {
    return new Response("forbidden", { status: 403 });
  }
  try {
    const body = await req.json().catch(() => ({}));
    if (body.code && body.codeVerifier) {
      await connect(deps(), body.code, body.codeVerifier);
      return Response.json({ status: "connected" });
    }
    const status = await tick(deps());
    console.log(`heb-keepalive: ${status}`);
    return Response.json({ status });
  } catch (error) {
    // Other errors can carry HEB account details, so only the kind is logged.
    const safe = error instanceof Error ? error.name : "Error";
    console.error(`heb-keepalive: ${safe}`);
    return Response.json({ error: safe }, { status: 500 });
  }
});

// The single refresher of the Store's token chain, and the lifetime measurement.
import { decrypt, encrypt } from "./crypto.ts";

/** Hours a refresh token is left unused, growing with each success. */
const GAP_LADDER_HOURS = [12, 18, 24, 36, 48, 72, 96, 168, 240, 336];
const RETRY_HOURS = 1;

export type Tokens = {
  accessToken: string;
  refreshToken?: string;
  idToken?: string;
  expiresIn?: number;
};

export type Claim = {
  id: string;
  lockId: string;
  credential: string;
  step: number;
};

export type Outcome =
  | {
    ok: true;
    credential: string;
    expiresAt: Date | null;
    nextRefreshAt: Date;
    step: number;
  }
  | { ok: false; dead: true; error: string }
  | { ok: false; dead: false; error: string; nextRefreshAt: Date };

export type Deps = {
  key: string;
  /** Set once the lifetime is known, to stop widening the gap. */
  fixedHours?: number;
  now: () => Date;
  store: {
    /** Leases the credential if it is due, so no one else can refresh it. */
    claim: () => Promise<Claim | null>;
    finish: (claim: Claim, outcome: Outcome) => Promise<boolean>;
    saveConnection: (
      credential: string,
      expiresAt: Date | null,
      nextRefreshAt: Date,
    ) => Promise<void>;
  };
  heb: {
    refresh: (refreshToken: string) => Promise<Tokens>;
    exchange: (code: string, codeVerifier: string) => Promise<Tokens>;
    register: (tokens: Tokens) => Promise<void>;
  };
};

const hoursFrom = (date: Date, hours: number) =>
  new Date(date.getTime() + hours * 3_600_000);

const gapHours = (deps: Deps, step: number) =>
  deps.fixedHours ??
    GAP_LADDER_HOURS[Math.min(step, GAP_LADDER_HOURS.length - 1)];

const expiry = (deps: Deps, tokens: Tokens) =>
  tokens.expiresIn
    ? new Date(deps.now().getTime() + tokens.expiresIn * 1000)
    : null;

const seal = (deps: Deps, tokens: Tokens) =>
  encrypt(JSON.stringify(tokens), deps.key);

/** A short code for the log. Error bodies from HEB are never kept. */
function errorKind(error: unknown): string {
  const message = error instanceof Error ? error.message : "";
  if (message.includes("invalid_grant")) return "invalid_grant";
  const status = message.match(/request failed: (\d{3})/)?.[1];
  return status ? `status ${status}` : "error";
}

export async function connect(
  deps: Deps,
  code: string,
  codeVerifier: string,
): Promise<void> {
  const tokens = await deps.heb.exchange(code, codeVerifier);
  if (!tokens.refreshToken) throw new Error("no refresh token issued");
  await deps.store.saveConnection(
    await seal(deps, tokens),
    expiry(deps, tokens),
    hoursFrom(deps.now(), gapHours(deps, 0)),
  );
  // Only after the save, so that a slow or failed registration never loses the sign-in.
  await deps.heb.register(tokens).catch(() => {});
}

export async function tick(
  deps: Deps,
): Promise<"not_due" | "refreshed" | "dead" | "failed" | "lost_lock"> {
  const claim = await deps.store.claim();
  if (!claim) return "not_due";

  let outcome: Outcome;
  try {
    const old: Tokens = JSON.parse(await decrypt(claim.credential, deps.key));
    const fresh = await deps.heb.refresh(old.refreshToken!);
    const step = claim.step + 1;
    outcome = {
      ok: true,
      credential: await seal(deps, {
        ...fresh,
        refreshToken: fresh.refreshToken ?? old.refreshToken,
      }),
      expiresAt: expiry(deps, fresh),
      nextRefreshAt: hoursFrom(deps.now(), gapHours(deps, step)),
      step,
    };
  } catch (error) {
    const kind = errorKind(error);
    outcome = kind === "invalid_grant"
      ? { ok: false, dead: true, error: kind }
      : {
        ok: false,
        dead: false,
        error: kind,
        nextRefreshAt: hoursFrom(deps.now(), RETRY_HOURS),
      };
  }

  // The old token is already spent after a success, so losing the save breaks the chain.
  if (!await retrying(() => deps.store.finish(claim, outcome))) {
    return "lost_lock";
  }
  if (outcome.ok) return "refreshed";
  return outcome.dead ? "dead" : "failed";
}

async function retrying<T>(work: () => Promise<T>, attempts = 5): Promise<T> {
  for (let attempt = 1;; attempt++) {
    try {
      return await work();
    } catch (error) {
      if (attempt >= attempts) throw error;
      await new Promise((resolve) =>
        setTimeout(resolve, 500 * 2 ** (attempt - 1))
      );
    }
  }
}

import { assert, assertEquals, assertRejects } from "@std/assert";
import { decrypt, encrypt } from "./crypto.ts";
import {
  type Claim,
  connect,
  type Deps,
  type Outcome,
  tick,
  type Tokens,
} from "./keepalive.ts";

const HOUR = 3_600_000;
const NOW = new Date("2027-01-01T00:00:00Z");
const KEY = btoa("0123456789abcdef0123456789abcdef");

const tokens = (n: number): Tokens => ({
  accessToken: `access-${n}`,
  refreshToken: `refresh-${n}`,
  expiresIn: 1800,
});

async function fake(
  options: {
    refresh?: (token: string) => Promise<Tokens>;
    step?: number;
    fixedHours?: number;
    saveFailures?: number;
    notDue?: boolean;
  } = {},
) {
  const finished: Outcome[] = [];
  const saved: { credential: string; nextRefreshAt: Date }[] = [];
  const used: string[] = [];
  let saveFailures = options.saveFailures ?? 0;
  const claim: Claim = {
    id: "c1",
    lockId: "l1",
    step: options.step ?? 0,
    credential: await encrypt(JSON.stringify(tokens(1)), KEY),
  };
  const deps: Deps = {
    key: KEY,
    fixedHours: options.fixedHours,
    now: () => NOW,
    store: {
      claim: () => Promise.resolve(options.notDue ? null : claim),
      finish: (_claim, outcome) => {
        if (saveFailures-- > 0) return Promise.reject(new Error("db down"));
        finished.push(outcome);
        return Promise.resolve(true);
      },
      saveConnection: (credential, _expiresAt, nextRefreshAt) => {
        saved.push({ credential, nextRefreshAt });
        return Promise.resolve();
      },
    },
    heb: {
      refresh: (token) => {
        used.push(token);
        return (options.refresh ?? (() => Promise.resolve(tokens(2))))(token);
      },
      exchange: () => Promise.resolve(tokens(1)),
      register: () => Promise.reject(new Error("registration down")),
    },
  };
  return { deps, finished, saved, used };
}

const open = async (credential: string) =>
  JSON.parse(await decrypt(credential, KEY));

Deno.test("a sealed credential hides the token and opens with the same key", async () => {
  const sealed = await encrypt("refresh-secret", KEY);
  assert(!sealed.includes("refresh-secret"));
  assertEquals(await decrypt(sealed, KEY), "refresh-secret");
  await assertRejects(() =>
    decrypt(sealed, btoa("ffffffffffffffffffffffffffffffff"))
  );
});

Deno.test("nothing is refreshed when nothing is due", async () => {
  const { deps, used } = await fake({ notDue: true });
  assertEquals(await tick(deps), "not_due");
  assertEquals(used, []);
});

Deno.test("a refresh saves the new token encrypted and widens the gap", async () => {
  const { deps, finished, used } = await fake();
  assertEquals(await tick(deps), "refreshed");
  assertEquals(used, ["refresh-1"]);
  const [outcome] = finished;
  assert(outcome.ok);
  assertEquals((await open(outcome.credential)).refreshToken, "refresh-2");
  assertEquals(outcome.step, 1);
  assertEquals(outcome.nextRefreshAt, new Date(NOW.getTime() + 18 * HOUR));
  assertEquals(outcome.expiresAt, new Date(NOW.getTime() + HOUR / 2));
});

Deno.test("the gap stops growing at the top of the ladder", async () => {
  const { deps, finished } = await fake({ step: 50 });
  await tick(deps);
  const [outcome] = finished;
  assert(outcome.ok);
  assertEquals(outcome.nextRefreshAt, new Date(NOW.getTime() + 336 * HOUR));
});

Deno.test("a fixed interval replaces the ladder once the lifetime is known", async () => {
  const { deps, finished } = await fake({ fixedHours: 6, step: 3 });
  await tick(deps);
  const [outcome] = finished;
  assert(outcome.ok);
  assertEquals(outcome.nextRefreshAt, new Date(NOW.getTime() + 6 * HOUR));
});

Deno.test("a response without a new refresh token keeps the old one", async () => {
  const { deps, finished } = await fake({
    refresh: () => Promise.resolve({ accessToken: "a", expiresIn: 1800 }),
  });
  await tick(deps);
  const [outcome] = finished;
  assert(outcome.ok);
  assertEquals((await open(outcome.credential)).refreshToken, "refresh-1");
});

Deno.test("a rejected refresh token ends the chain without logging the response", async () => {
  const { deps, finished } = await fake({
    refresh: () =>
      Promise.reject(
        new Error(
          'HEB OAuth request failed: 400 Bad Request - {"error":"invalid_grant","hint":"refresh-1"}',
        ),
      ),
  });
  assertEquals(await tick(deps), "dead");
  assertEquals(finished, [{ ok: false, dead: true, error: "invalid_grant" }]);
});

Deno.test("any other failure is retried in an hour", async () => {
  const { deps, finished } = await fake({
    refresh: () =>
      Promise.reject(
        new Error("HEB OAuth request failed: 503 Unavailable - refresh-1"),
      ),
  });
  assertEquals(await tick(deps), "failed");
  assertEquals(finished, [{
    ok: false,
    dead: false,
    error: "status 503",
    nextRefreshAt: new Date(NOW.getTime() + HOUR),
  }]);
});

Deno.test("saving a rotated token is retried", async () => {
  const { deps, finished, used } = await fake({ saveFailures: 2 });
  assertEquals(await tick(deps), "refreshed");
  assertEquals(finished.length, 1);
  assertEquals(used.length, 1);
});

Deno.test("connecting stores the exchanged tokens encrypted, due in 12 hours", async () => {
  const { deps, saved } = await fake();
  await connect(deps, "code", "verifier");
  assertEquals((await open(saved[0].credential)).refreshToken, "refresh-1");
  assertEquals(saved[0].nextRefreshAt, new Date(NOW.getTime() + 12 * HOUR));
});

# Homelab backend, MCP for a family agent, and Cookidoo recipes

Research for a possible change of direction. Nothing is decided here. The ideas under consideration:

1. Replace Supabase ([ADR 2](../adr/0002-backend-supabase-free-gemini-free.md)) with a lightweight backend on the owner's homelab that has, or can have, an MCP server.
2. Put recipe import on hold. Ship an MVP whose main job is Reminders → Grocery List → HEB cart.
3. Expose the data through MCP to Hermes Agent on the homelab, as a family assistant.
4. Add Cookidoo (Thermomix) recipes as a recipe class with no steps (title, link, Ingredients), for planning and for Add to groceries.

All sources were retrieved **2026-12-11** unless marked otherwise. Claims are tagged as in [backend-hosting.md](backend-hosting.md):

- **[V]** verified on the linked primary source on the retrieval date.
- **[I]** inference or judgement by the researcher.
- **[U]** not verified from a primary source; treat it as an open question.

Some web pages were read through an automated fetch tool that summarises pages. GitHub facts (stars, release dates, archive status) come from the GitHub API. The Cookidoo page in §E was downloaded and parsed directly.

The owner's homelab plan and family second-brain plan are not in this repo. They are summarised only as far as the findings need, and without network details, because this repo is public.

## Bottom line

- **PocketBase is the lightest option but fits the current design worst.** It has no native Sign in with Apple ID-token flow, only web OAuth2 code exchange. Its JavaScript hooks are not Node, so the TypeScript HEB SDK can't run inside it. It has no official Swift SDK and no queue. It is pre-1.0, and in October 2026 it moved off GitHub to a self-hosted git host.
- **Self-hosted Supabase changes the least code:** the same Apple ID-token sign-in, RLS, pg_cron, pgmq, Deno functions and Swift SDK. But Supabase documents a minimum of 4 GB RAM for it. That is half of the 8 GB Docker VM in the homelab plan, which it would share with 3–4 coding agents and Hermes. It also has no built-in backups.
- **Appwrite now has native Apple sign-in, transactions, APNs push and an official MCP server with gated writes.** It is the heaviest option, though: 19 running containers, at least 4 GB RAM plus 2 GB swap. Its releases have run 2.0 through 2.8 in three months, with breaking changes.
- **Every off-the-shelf MCP server for these backends runs with admin rights.** That means PocketBase superuser, Supabase `supabase_admin` when self-hosted, an Appwrite API key, or Convex admin. None of them respect the app's per-user rules. A "small read endpoint or MCP" (the second-brain plan's wording) is best built as fixed, purpose-built tools, or as a generic server with a read-only, least-privilege role.
- **Hermes Agent consumes MCP over stdio or Streamable HTTP**, configured under `mcp_servers:` in `~/.hermes/config.yaml`, with `headers`, OAuth or mTLS for auth. It can allow-list tools per server and mark a server `trust: untrusted`, so that every call needs approval. The default is `trust: full`, which means no prompts.
- **The phone is the hard part, not the agent.** Hermes can reach a backend on the same Docker network without any open ports. The iPhone app, its Share extension and the morning background App Intent ([#58](https://github.com/enyiasonye/kitchenmate/issues/58)) all need to reach the backend from off the LAN. That means one of two things:
  - **Tailscale on every family iPhone.** A system VPN that connects on demand. Whether it reliably carries background URLSession and App Intent traffic is untested.
  - **A Cloudflare Tunnel.** Outbound-only and plain HTTPS to the app, with a public hostname protected by Access service tokens. The homelab plan already reserves this route for "a backend that must be public".
- **Keeping hosted Supabase is still an option.** Supabase's hosted MCP has a `read_only` mode scoped to one project. A homelab-side MCP could also call Supabase with a restricted role. Either way the phone never has to reach the homelab.
- **Cookidoo recipe pages are readable without signing in, and they carry schema.org `Recipe` JSON-LD:** name, image, times, yield, category, 17 `recipeIngredient` strings, nutrition, rating. **There is no `recipeInstructions`**, and the HTML shows no steps to anonymous visitors. Ingredients with preparation notes are in the HTML. So a step-less Cookidoo recipe is exactly what an anonymous fetch yields.
- **Cookidoo's US Terms of Use name as unauthorised "downloading Content by other technical means than those provided on Cookidoo® for that very purpose"** (§1.3.6). A backend page fetch, and certainly the private mobile API used by `cookidoo-api`, sit uneasily with ADR 4's "sanctioned sources only". This is flagged here, not resolved.
- **For HEB, the homelab mostly helps or is neutral.** A residential IP is the same class as the owner's own HEB app traffic, and the spike already showed the mobile path works from both the Mac and Supabase. One new concern: HEB refresh tokens give full account access, including saved payment. The homelab plan itself keeps write-capable tokens off the Docker VM that runs Hermes, because a crafted message could steer Hermes.

---

## A. Self-hosted backend options

### What the current plan actually uses from Supabase

From [ADR 2](../adr/0002-backend-supabase-free-gemini-free.md), [ADR 4](../adr/0004-import-pipeline-sanctioned-sources.md), [ADR 5](../adr/0005-heb-unofficial-mobile-path-cart.md), [ADR 6](../adr/0006-local-first-own-sync.md), [ADR 7](../adr/0007-store-adapter-contract.md), [PRD §2](../prd/v1.md) and the open issues:

| Supabase feature | Used for | Issues | Needed by a Reminders → HEB MVP? **[I]** |
|---|---|---|---|
| Postgres + RLS (`owner_id = auth.uid()`) | every table | [#39](https://github.com/enyiasonye/kitchenmate/issues/39) | Yes |
| Auth, Sign in with Apple via native ID token | the only sign-in | [#40](https://github.com/enyiasonye/kitchenmate/issues/40) | Yes |
| `rpc()` Postgres functions | atomic writes (Add to groceries, Send, Item merge) | [#41](https://github.com/enyiasonye/kitchenmate/issues/41), [#55](https://github.com/enyiasonye/kitchenmate/issues/55) | Yes (Send, merge) |
| Realtime | status tables while foregrounded | [#41](https://github.com/enyiasonye/kitchenmate/issues/41) | Nice to have |
| Edge Functions (TypeScript/Deno) | HEB adapter (TS SDK), APNs, Claude, Reminders intake | [#42](https://github.com/enyiasonye/kitchenmate/issues/42), [#52](https://github.com/enyiasonye/kitchenmate/issues/52)–[#55](https://github.com/enyiasonye/kitchenmate/issues/55), [#58](https://github.com/enyiasonye/kitchenmate/issues/58) | Yes |
| pg_cron | HEB keep-alive, health check, watchdog, Weekly Picks, soft-delete purge, import sweep | [#39](https://github.com/enyiasonye/kitchenmate/issues/39), [#43](https://github.com/enyiasonye/kitchenmate/issues/43), [#57](https://github.com/enyiasonye/kitchenmate/issues/57), [#59](https://github.com/enyiasonye/kitchenmate/issues/59) | Yes (keep-alive, watchdog) |
| Queues (pgmq) | import pipeline steps | [#46](https://github.com/enyiasonye/kitchenmate/issues/46) | **No** |
| Storage | share-extension uploads, Covers, Source scans | [#46](https://github.com/enyiasonye/kitchenmate/issues/46), [#47](https://github.com/enyiasonye/kitchenmate/issues/47), [#60](https://github.com/enyiasonye/kitchenmate/issues/60) | **No** (a Cookidoo image URL can be kept as a link) |

**[I]** Putting recipe import on hold removes the Queues and Storage requirements. What any replacement must still provide: Apple ID-token sign-in, per-owner access rules, atomic multi-row writes, scheduled jobs, outbound HTTP/2 to APNs, and somewhere for the TypeScript HEB adapter (`heb-sdk-unofficial`, pinned per ADR 5) to run.

### Comparison

| | PocketBase | Appwrite (self-hosted) | Supabase (self-hosted) | Convex (self-hosted) | Postgres + PostgREST |
|---|---|---|---|---|---|
| Shape | One Go binary on SQLite; no official Docker image | Docker Compose, 19 running containers by default | Docker Compose, 11 services | Backend + dashboard containers; SQLite by default | 2 processes |
| Documented minimum | None documented | 2 CPU, 4 GB RAM, 2 GB swap | 4 GB RAM, 2 cores, 40 GB SSD (8 GB+ recommended) | None found **[U]** | None |
| Native Sign in with Apple (ID token) | **No** (web OAuth2 code flow only) | **Yes**, `createIdTokenSession` | **Yes**, `signInWithIdToken` | Custom OIDC/JWT; Apple **[U]** | Verifies JWTs only; needs your own issuer |
| Access rules | Per-collection API rules (also filter records) | Row-level permissions | Postgres RLS | Your own code in functions | Postgres RLS + roles |
| Atomic multi-row writes | `/api/batch` (opt-in) or `runInTransaction` in hooks | Transactions API | Postgres functions via `rpc()` | Mutations are transactions | Postgres functions |
| Realtime | SSE, filtered by API rules | WebSocket, permission-filtered | WebSocket | WebSocket reactive queries | None |
| Cron / jobs / queue | `cronAdd` in-process; no queue | Functions on cron, delayed and async executions | pg_cron, pgmq, Deno Edge Runtime | Crons, scheduler, Workpool component | pg_cron / pgmq if installed; no functions |
| Server code | JS (goja, not Node) or Go | Functions: Deno, Node, Bun, Swift, Go, … | Deno (TypeScript) | TypeScript | None |
| Runs the TS HEB SDK as-is? | **No** (JSVM is not Node) **[I]** | Yes, Node/Deno function **[I]** | Yes, unchanged | Yes, in an action **[I]**, not tested | Needs a sidecar |
| APNs | Not built in | Built-in Messaging supports APNs | Edge Function (current plan) | Action with `fetch` | Sidecar |
| Built-in backups | **Yes**, ZIP of `pb_data`, local or S3 | No; pg_dump + volumes | No; managed backups/PITR are hosted-only | `npx convex export` | No |
| Swift SDK | Community only | Official | Official | Official (0.9.0) | supabase-swift's `PostgREST` module |
| Licence | MIT | BSD-3-Clause | Apache-2.0 | FSL-1.1-Apache-2.0 | MIT |
| Release cadence / stability | Pre-1.0, "backward compatibility is not guaranteed" | 2.0 → 2.8 in Sep–Dec 2026, breaking changes | ~Monthly stable snapshots, `update.sh` merge | Several builds a day | Stable, v16.8 |
| Official MCP | No (maintainer declined) | Yes | Yes, limited when self-hosted | Yes (CLI) | Reference server archived; community servers |

Sources for each cell are in the sections below. Nhost/Hasura was not researched in depth for this table. It adds a GraphQL layer, and Nhost's MCP is covered in §B. **[I]** It offers no clear advantage over self-hosted Supabase for a Swift client. Convex was included because it has an official Swift client and built-in scheduling. Postgres + PostgREST was included as the lowest-churn base for the existing SQL design.

### PocketBase

- **Project status.**
  - **[V]** The GitHub repo is archived. Its README says "The repo has moved to https://ganigeorgiev.com/pocketbase/pocketbase" ([GitHub](https://github.com/pocketbase/pocketbase); `archived: true` via the GitHub API).
  - **[V]** The last GitHub releases are v0.40.6 and v0.22.57, both on 2026-10-23. v0.40.6 is described as "most likely the last release here on GitHub" ([release](https://github.com/pocketbase/pocketbase/releases/tag/v0.40.6)).
  - **[V]** pocketbase.io shows v0.43.1 ([pocketbase.io](https://pocketbase.io/)). Its release date is **[U]**.
  - **[V]** The maintainer's discussion of the move says Go imports change to `ganigeorgiev.com/pocketbase/*` ([discussion #7841](https://github.com/pocketbase/pocketbase/discussions/7841)).
  - **[U]** The new host serves a JavaScript-only page, so it could not be read here.
- **[V]** Compatibility: "PocketBase is still under active development and therefore full backward compatibility is not guaranteed before reaching v1.0.0" ([README](https://github.com/pocketbase/pocketbase)).
- **[V]** Deploy "by just uploading the executable". The docs suggest `GOMEMLIMIT` on small machines. There is no official Docker image ([going to production](https://pocketbase.io/docs/going-to-production/)).
- **Auth.**
  - **[V]** OAuth2 is "all in one" or "manual code exchange". For Apple, the redirect handler must accept `POST` to receive name and email.
  - **[V]** The docs do not mention ID tokens at all ([authentication](https://pocketbase.io/docs/authentication/)).
  - **[V]** In 2023 the maintainer said the native iOS flow "is not supported in PocketBase" ([discussion #2863](https://github.com/pocketbase/pocketbase/discussions/2863)).
  - **[I]** A custom route could verify Apple's ID token and mint a PocketBase token. This is not a documented pattern.
- **[V]** There are no API keys. Superuser "impersonate" tokens are "for internal server-to-server communication" and "not renewable" ([authentication](https://pocketbase.io/docs/authentication/)).
- **[V]** Access rules: list, view, create, update and delete rules per collection. "API Rules act also as records filter" ([API rules](https://pocketbase.io/docs/api-rules-and-filters/)).
- **[V]** Realtime uses SSE and is gated by the collection's list/view rule ([realtime](https://pocketbase.io/docs/api-realtime/)).
- **[V]** Files go to local `pb_data/storage` or S3 ([files](https://pocketbase.io/docs/files-handling/)).
- **[V]** Jobs: `cronAdd(id, expr, handler)` runs inside the `serve` process ([jobs](https://pocketbase.io/docs/js-jobs-scheduling/)). No queue is documented.
- **JS hooks.**
  - **[V]** The JS engine "is not a Node.js or browser environment". Modules that need `fetch`, `fs` or `window` may not work. Only CommonJS can be loaded. There is "No concurrent execution inside a single handler (aka. no `setTimeout`/`setInterval`)" ([JS overview](https://pocketbase.io/docs/js-overview/)).
  - **[V]** Outbound HTTP is `$http.send`, which is blocking with a 120 s default timeout ([sending requests](https://pocketbase.io/docs/js-sending-http-requests/)).
  - **[I]** So `heb-sdk-unofficial` (npm, uses `fetch`) and an APNs HTTP/2 + ES256 sender would need Go code, PocketBase used as a Go framework, or a separate Node/Deno sidecar.
  - **[U]** Whether `$http.send` negotiates HTTP/2 to APNs.
- **[V]** Atomic writes:
  - `POST /api/batch` runs "in a single read&write transaction" and must be enabled first ([records API](https://pocketbase.io/docs/api-records/)).
  - `$app.runInTransaction` is available in hooks ([JS database](https://pocketbase.io/docs/js-database/)).
- **[V]** Built-in backups (ZIP of `pb_data`, local or S3) ([going to production](https://pocketbase.io/docs/going-to-production/)).
- **Swift SDK.**
  - **[V]** The official SDKs are JS and Dart only ([how to use](https://pocketbase.io/docs/how-to-use/)).
  - **[V]** Community options:
    - [drewalth/pocketbase-swift-sdk](https://github.com/drewalth/pocketbase-swift-sdk): v1.3.1, 2026-11-20.
    - [briannadoubt/PocketBase](https://github.com/briannadoubt/PocketBase): 0.5.0, 2026-01-20.
- **Fit with ADR 6.**
  - **[V]** Autodate `created`/`updated` fields exist and can be filtered ([collections](https://pocketbase.io/docs/collections/)).
  - **[I]** `deleted_at` would be an ordinary field.
  - **[I]** All SQL, RLS, pg_cron and pgmq work would be rewritten for SQLite and API rules.

### Appwrite (self-hosted)

- **[V]** Latest is 2.8.0 (2026-12-08); the 1.9.x line is still patched. The 2.x series shipped between 2026-09-04 and 2026-12-08. 2.8 adds containers, moves to MongoDB 8.3, and changes passwordless and MFA behaviour ([releases](https://github.com/appwrite/appwrite/releases), [2.8.0](https://github.com/appwrite/appwrite/releases/tag/2.8.0)).
- **[V]** Minimum 2 CPU, 4 GB RAM, 2 GB swap. The default compose file has 21 services, 19 of them running, including Postgres, Redis and ClickHouse ([installation](https://appwrite.io/docs/advanced/self-hosting/installation)).
- **[V]** Upgrades step through each minor version with `upgrade`, then `migrate` ([updates](https://appwrite.io/docs/advanced/self-hosting/production/updates)).
- **[V]** Native sign-in: `account.createIdTokenSession(provider: .apple, idToken:, nonce:)`, with the nonce required ([native sign-in](https://appwrite.io/docs/products/auth/native-sign-in)). The minimum server version is **[U]**.
- **[V]** Realtime uses WebSockets and is permission-filtered ([realtime](https://appwrite.io/docs/apis/realtime)).
- **[V]** Storage devices: local, S3 and others ([storage config](https://appwrite.io/docs/advanced/self-hosting/configuration/storage)).
- **[V]** Functions run on Deno, Node, Bun, Swift, Go and more ([runtimes](https://appwrite.io/docs/products/functions/runtimes)). Triggers include HTTP, events, cron, delayed and async executions ([execute](https://appwrite.io/docs/products/functions/execute)).
- **[V]** Transactions: `createTransaction` → `createOperations` → commit ([transactions](https://appwrite.io/docs/products/databases/transactions)). Self-hosted operation limits are **[U]**.
- **[V]** No built-in self-hosted backups; use pg_dump and volume copies ([backups](https://appwrite.io/docs/advanced/self-hosting/production/backups)).
- **[V]** The official Swift SDK is at 22.0.0 (2026-12-07), with frequent major versions ([sdk-for-apple](https://github.com/appwrite/sdk-for-apple/releases)).
- **[V]** `Query.updatedAfter()` is available for delta pulls ([queries](https://appwrite.io/docs/products/databases/queries)).

### Supabase (self-hosted)

- **[V]** Minimum 4 GB RAM, 2 cores, 40 GB SSD; 8 GB+ recommended. Unused services can be removed ([Docker guide](https://supabase.com/docs/guides/self-hosting/docker)).
- **[V]** The compose file has studio, gateway, auth, postgrest, realtime, storage, imgproxy, meta, edge-runtime, postgres and supavisor ([docker-compose.yml](https://github.com/supabase/supabase/blob/master/docker/docker-compose.yml)).
- **[V]** Compared with hosted, self-hosted has one project only and lacks branching, managed backups/PITR, advanced metrics and the Management API ([self-hosting](https://supabase.com/docs/guides/self-hosting)).
- **[V]** Upgrades use `update.sh`. The latest self-hosted release is v0.8.6 (2026-11-30) ([changelog](https://github.com/supabase/supabase/blob/master/docker/CHANGELOG.md)).
- **[V]** The Apple ID-token grant is the same auth code as hosted ([token_oidc.go](https://github.com/supabase/auth/blob/master/internal/api/token_oidc.go)). The Apple environment variables are not pre-wired in the compose file.
- **[V]** The Postgres image ships pg_cron, pgmq and pg_net ([supabase/postgres extensions](https://github.com/supabase/postgres/tree/develop/nix/ext)).
- **[V]** Edge Functions are served from `volumes/functions/<name>/index.ts` ([Docker guide](https://supabase.com/docs/guides/self-hosting/docker)).
- **[V]** The supabase-swift README advises upgrading self-hosted services alongside the SDK ([supabase-swift](https://github.com/supabase/supabase-swift)).
- **[I]** The code, migrations and Swift types planned in #39–#42 would carry over almost unchanged. The cost moves from Supabase's free tier to homelab RAM and owner-run backups.

### Convex (self-hosted)

- **[V]** "Supports all the free-tier features of the cloud-hosted product". It uses SQLite by default, or Postgres/MySQL, with S3 optional ([self-hosted README](https://github.com/get-convex/convex-backend/blob/main/self-hosted/README.md)).
- **[V]** Releases are rolling `precompiled-*` builds ([releases](https://github.com/get-convex/convex-backend/releases)).
- **[V]** Auth is custom OIDC or custom JWT, and the JWT needs `kid`, `alg` and `typ` headers ([custom JWT](https://docs.convex.dev/auth/advanced/custom-jwt)). Whether Apple ID tokens validate directly is **[U]**.
- **[V]** The official Swift client is 0.9.0 (2026-11-30) ([convex-swift](https://github.com/get-convex/convex-swift/releases), [docs](https://docs.convex.dev/client/swift)).
- **[V]** Scheduled functions, crons and Workpool ([scheduling](https://docs.convex.dev/scheduling)). Actions can call `fetch` ([actions](https://docs.convex.dev/functions/actions)).
- **[V]** Licence is FSL-1.1-Apache-2.0 ([LICENSE](https://github.com/get-convex/convex-backend/blob/main/LICENSE.md)).
- **[I]** Convex is its own reactive sync engine. That overlaps, and would largely replace, ADR 6's SwiftData mirror and outbox.

### Postgres + PostgREST

- **[V]** PostgREST "serves a fully RESTful API from any existing PostgreSQL database". v16.8 (2026-12-10), MIT ([repo](https://github.com/PostgREST/postgrest), [releases](https://github.com/PostgREST/postgrest/releases)).
- **[V]** It only verifies JWTs (secret or JWKS, `aud`, role claim) ([auth](https://docs.postgrest.org/en/stable/references/auth.html)). An Apple sign-in token issuer, realtime, storage, functions and backups all have to be added separately.

### Fit with the homelab plan

- **[I]** The owner's homelab plan gives the Docker VM 8 GB, shared with Hermes and 3–4 coding agents, and names RAM as the limit.
- **[I]** At the documented minimums, self-hosted Supabase (4 GB) or Appwrite (4 GB + swap) would take about half of that VM. PocketBase, PostgREST and Convex document no minimum.
- **[I]** The homelab plan's existing pattern (one compose folder per app, Postgres inside the app's own compose, Caddy on a shared proxy network, Proxmox VM backups) fits any of these options. PocketBase's built-in S3 backup is the only one that adds app-level backups beyond the weekly VM snapshot.

---

## B. MCP servers and how far an agent's access can be scoped

### Per backend

| Backend | Server | Status | Transport | Auth | Read-only / scoping |
|---|---|---|---|---|---|
| PocketBase | None official | Maintainer: "I have no plans to work on this" ([#7118](https://github.com/pocketbase/pocketbase/issues/7118)) | — | — | — |
| PocketBase | [mrwyndham/pocketbase-mcp](https://github.com/mrwyndham/pocketbase-mcp) (community, MIT) | Last push 2026-10-20 | stdio | Superuser email + password | None; CRUD, schema changes, backups |
| PocketBase | [mabeldata/pocketbase-mcp](https://github.com/mabeldata/pocketbase-mcp) (community) | Last push 2026-09-10 | stdio | Superuser token | None; `run_sql` "with superuser privileges", off unless enabled |
| Appwrite | [appwrite/mcp](https://github.com/appwrite/mcp) (official, MIT) | v2.17.1, 2026-12-11 | stdio (self-hosted); HTTP + OAuth (cloud) | Project API key ([self-hosted](https://github.com/appwrite/mcp/blob/main/docs/self-hosted.md)) | Key **scopes** only. Reads via `appwrite_call_tool`; writes via `appwrite_call_write_tool` with `confirm_write=true` and a `reason` that goes to the audit log ([tool surface](https://github.com/appwrite/mcp/blob/main/docs/tool-surface.md)) |
| Supabase (hosted) | [supabase-community/supabase-mcp](https://github.com/supabase-community/supabase-mcp) (official, Apache-2.0) | v0.21.0, 2026-11-26 | Streamable HTTP, OAuth | Supabase account | `read_only=true` runs SQL "as a read-only Postgres user"; `project_ref` and `features=` narrow scope ([docs](https://supabase.com/docs/guides/getting-started/mcp)) |
| Supabase (self-hosted) | Studio's `/api/mcp` | "a limited subset of tools and no OAuth 2.1" (README above) | Streamable HTTP | **No credential check**; denied at the gateway by default; "Do not allow connections … from the Internet" ([enable MCP](https://supabase.com/docs/guides/self-hosting/enable-mcp)) | `read_only` uses `supabase_read_only_user`; writes run as `supabase_admin` ([constants.ts](https://github.com/supabase/supabase/blob/master/apps/studio/lib/api/self-hosted/constants.ts)) |
| Convex | `npx convex mcp start` (official) | In CLI | stdio ([mcp.ts](https://github.com/get-convex/convex-backend/blob/main/npm-packages/convex/src/cli/mcp.ts)) | Deploy key or `CONVEX_SELF_HOSTED_URL` | `runOneoffQuery` is read-only; `run` uses admin auth ([run.ts](https://github.com/get-convex/convex-backend/blob/main/npm-packages/convex/src/cli/lib/mcp/tools/run.ts)); `--disable-tools` ([docs](https://docs.convex.dev/ai/convex-mcp-server)) |
| Nhost | `nhost mcp start` (official, in CLI) | [nhost/nhost](https://github.com/nhost/nhost/tree/main/cli) | stdio **[U]** | Role + optional user id; admin secret for metadata | `allow_queries` / `allow_mutations` per operation name ([config](https://github.com/nhost/nhost/blob/main/docs/src/content/docs/platform/cli/mcp/configuration.mdx)) |
| Postgres | Reference server | **Archived** ([servers](https://github.com/modelcontextprotocol/servers), [archived source](https://github.com/modelcontextprotocol/servers-archived/tree/main/src/postgres)) | stdio | Connection string | Ran in a READ ONLY transaction |
| Postgres | [crystaldba/postgres-mcp](https://github.com/crystaldba/postgres-mcp) (MIT) | Commits to 2026-11-30; last release v0.3.0 (2025-05) | stdio, SSE, Streamable HTTP (HTTP has "no authentication") | Connection string | `--access-mode=restricted` = read-only transactions; README advises a "least-privilege database role" |
| Postgres | [googleapis/mcp-toolbox](https://github.com/googleapis/mcp-toolbox) (Apache-2.0) | v1.20.0, 2026-12-11 | stdio and HTTP | Connection config | Prebuilt `execute_sql`, or **fixed parameterised SQL tools** in `tools.yaml`, grouped into toolsets |

### Safety of agent access to the family database

- **What the MCP spec says.**
  - **[V]** There "SHOULD always be a human in the loop with the ability to deny tool invocations". Clients "MUST consider tool annotations to be untrusted unless they come from trusted servers" ([tools](https://modelcontextprotocol.io/specification/latest/server/tools)).
  - **[V]** The security best practices cover least-privilege scopes and forbid token passthrough ([security best practices](https://modelcontextprotocol.io/specification/latest/basic/security_best_practices)).
- **[V]** In Postgres, superusers, `BYPASSRLS` roles and table owners (unless `FORCE ROW LEVEL SECURITY` is set) bypass RLS ([Postgres docs](https://www.postgresql.org/docs/current/ddl-rowsecurity.html)). So none of the admin-level servers above is constrained by the app's RLS.
- **[V]** In PocketBase, "Superusers can access and modify anything (collection API rules are ignored)" ([authentication](https://pocketbase.io/docs/authentication/)). Both community servers log in as superuser.
- **[U]** Whether either PocketBase server can run as a normal auth record so that API rules apply.
- **[I]** Ways to scope access, tightest first:
  1. **Purpose-built tools.** A small MCP exposing `get_weekly_plan`, `get_recipe`, `get_grocery_list` and similar. Or MCP Toolbox `tools.yaml` with fixed SQL, or Nhost per-operation allow-lists with a non-admin role. The agent can run only the queries you wrote.
  2. **A generic SQL server under a dedicated low-privilege role:** not the owner, no `BYPASSRLS`, only the GRANTs it needs, and restricted mode for reads.
  3. **Read-only flags:** Supabase `read_only`, postgres-mcp `restricted`, Convex with `run` disabled.
  4. **Admin servers.** PocketBase community servers, Appwrite key scopes, Convex `run`, self-hosted Supabase writes as `supabase_admin`.
- **[I]** For "a small read endpoint or MCP on the app's backend: recipes, this week's meal picks, prep steps" (the second-brain plan), level 1 or 2 maps directly.
- **[I] Writes are a domain question, not just a permissions one.** Several invariants live in the app's write paths, not in the tables:
  - Add to groceries only adds and never sends.
  - Send is an explicit owner action.
  - Entries max-merge.
  - ADR 6's delta sync depends on `updated_at` being bumped on every write.

  An agent writing rows directly could bypass these. **[I]** Write tools that call the same server-side functions the app uses (for example an "Add to groceries" rpc) keep them intact.
- **[I]** KitchenMate is single-owner (CONTEXT.md, [PRD §2.1](../prd/v1.md)). A family assistant means a second person acts on the data through the agent. The app's auth model doesn't cover that today.

---

## C. Hermes Agent

- **Identity.**
  - **[V]** It is [NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent): about 270k stars, latest v1.0.2 (2026-12-11).
  - **[V]** The LICENSE text is MIT ("Copyright (c) 2025 Nous Research"); GitHub's API reports `NOASSERTION`.
  - **[V]** The owner's plans confirm it is this agent, running in Docker on the homelab.
  - **[V]** Other GitHub repos named "hermes agent" are add-ons or guides for this project.
- **[V]** It is self-hosted, with a TUI, CLI and desktop app, and a Dockerfile and docker-compose in the repo. `hermes gateway` connects Telegram, Discord, Slack, WhatsApp, Signal, SMS, Email, Home Assistant, Matrix and others. The gateway also runs cron jobs ([messaging](https://github.com/NousResearch/hermes-agent/blob/main/apps/docs/content/en/user-guide/messaging/index.md)).
- **[V]** Who can talk to it is controlled by allowlists (for example `TELEGRAM_ALLOWED_USERS`, `GATEWAY_ALLOWED_USERS`) and pairing codes ([security](https://github.com/NousResearch/hermes-agent/blob/main/apps/docs/content/en/user-guide/security.md)).
- **How it consumes MCP servers.** Sources: [MCP feature](https://github.com/NousResearch/hermes-agent/blob/main/apps/docs/content/en/user-guide/features/mcp.md), [MCP config reference](https://github.com/NousResearch/hermes-agent/blob/main/apps/docs/content/en/reference/mcp-config-reference.md).
  - **[V]** Config lives in `~/.hermes/config.yaml` under `mcp_servers:`. Secrets go in `~/.hermes/.env` and are referenced as `${VAR}` or `${env:VAR}`. `hermes mcp add` writes entries for you.
  - **[V]** Transports:
    - stdio (`command`, `args`, `env`).
    - Streamable HTTP (`url`, `headers`).
    - `transport: sse` selects legacy SSE.
  - **[V]** Auth options: static `headers`, `auth: oauth` (OAuth 2.1 + PKCE, tokens cached in `~/.hermes/mcp-tokens/`), or mTLS via `client_cert`.
  - **[V]** If a `${VAR}` in `url` or `headers` is unset, the connection fails closed.
  - **[V]** Per-server `tools.include` / `tools.exclude` take exact names or globs, and `include` wins if both are set. Tools register as `mcp_<server>_<tool>`.
  - **[V]** `trust: untrusted` makes every call need approval: Allow Once, Session or Always. Always is stored as `mcp:<server>/<tool>`.
    - The `readOnlyHint` annotation from an untrusted server is ignored.
    - The default is `trust: full`.
    - YOLO mode or `approvals.mode: off` skips the prompts.
    - A `spend_limit` still asks, and is refused where nobody can answer (cron).
  - **[V]** A stdio subprocess receives a filtered environment: basics plus that server's `env`.
- **[V]** Built-in cron through a `cronjob_manage` tool, delivered to any chat platform ([cron](https://github.com/NousResearch/hermes-agent/blob/main/apps/docs/content/en/user-guide/features/cron.md)). Persistent `MEMORY.md` / `USER.md` ([memory](https://github.com/NousResearch/hermes-agent/blob/main/apps/docs/content/en/user-guide/features/memory.md)).
- **Wiring options.**
  - **[I]** An HTTP MCP server on the same Docker network as Hermes needs no published port, so it is consistent with the plan's no-open-ports rule.
  - **[I]** A stdio server would have to run inside the Hermes container, which needs its runtime (Node/Python) in that image.
- **Example entry, shape only** **[I]**. The server name, URL and tool names are hypothetical:

  ```yaml
  mcp_servers:
    kitchenmate:
      url: "http://kitchenmate-mcp:8080/mcp"   # same Docker network, no published port
      headers:
        Authorization: "Bearer ${KITCHENMATE_MCP_TOKEN}"
      trust: untrusted                         # every call prompts
      tools:
        include: [get_weekly_plan, get_recipe, get_grocery_list]
  ```

---

## D. Reaching a homelab backend from the iPhone

Constraints from the owner's plans:
- **No open ports:** outbound connections only, and Tailscale for admin.
- **The Docker VM is reachable only over Tailscale**, so every device that uses its apps needs Tailscale on.
- **A Cloudflare Tunnel with Access** is the sanctioned route "for any backend that must be public".

KitchenMate needs three things to reach the backend from off the LAN:
- the app, including Realtime while it's in the foreground;
- the Share extension's background URLSession upload ([ADR 4](../adr/0004-import-pipeline-sanctioned-sources.md) flow, [#47](https://github.com/enyiasonye/kitchenmate/issues/47));
- the morning App Intent run by a Shortcuts automation ([#58](https://github.com/enyiasonye/kitchenmate/issues/58)).

### Tailscale only

- **[V]** Personal (free) plan: up to 6 users, unlimited user devices, non-commercial use only ([pricing](https://tailscale.com/pricing)).
- **[V]** On iOS, Tailscale is a VPN configuration.
  - It sets a broad On Demand policy itself "to ensure that the VPN remains active in the event of a system restart, auto-update, crash".
  - Only one VPN app can have On Demand at a time.
  - Always-on is MDM-only.

  Source: [iOS VPN On Demand](https://tailscale.com/docs/features/client/ios-vpn-on-demand).
- **[V]** An `NEOnDemandRuleConnect` rule starts the VPN "whenever an application running on the system opens a network connection" ([Apple](https://developer.apple.com/documentation/networkextension/neondemandruleconnect)). Only one packet-tunnel VPN can be enabled at a time ([Apple](https://developer.apple.com/documentation/networkextension/netunnelprovidermanager)).
  - **[U]** Apple does not explicitly say that `nsurlsessiond` (background uploads), app extensions, or a background App Intent trigger On Demand or route through the tunnel. **This needs a device test**, especially for the 7 AM intent.
- **[V]** Embedding Tailscale in the app is possible with [libtailscale](https://github.com/tailscale/libtailscale) and its Swift `TailscaleKit`, which routes URLSession through a loopback proxy. Its LocalAPI is "functional, but experimental" ([swift/](https://github.com/tailscale/libtailscale/tree/main/swift)).
  - **[I]** An in-process proxy would not cover a background URLSession, which runs in a separate system process ([Apple](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/background(withidentifier:))).
- **[V]** `tailscale cert` issues real Let's Encrypt certificates for `*.ts.net` (90-day lifetime; names appear in public CT logs) ([HTTPS](https://tailscale.com/kb/1153/enabling-https)). These satisfy ATS without exceptions.
  - **[I]** The homelab plan's `tls internal` Caddy certificates would not satisfy ATS: ATS can't be loosened to accept them, only tightened ([ATS](https://developer.apple.com/documentation/security/preventing-insecure-network-connections)).
- **[V]** **Serve** is tailnet-only ([Serve](https://tailscale.com/kb/1312/serve)).
- **[V]** **Funnel** is public internet (visitors don't need Tailscale) and in beta. It allows ports 443, 8443 and 10000 only, on the tailnet's `ts.net` domain, with unpublished bandwidth limits ([Funnel](https://tailscale.com/kb/1223/funnel)).
  - **[I]** Funnel removes the "every iPhone runs Tailscale" requirement, but it publishes the backend just as a tunnel would, without Cloudflare Access's service-token gate.

### Cloudflare Tunnel

- **[V]** `cloudflared` makes outbound-only connections, so no inbound ports are needed ([Tunnel](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/)). It is available on all plans ([Tunnel](https://developers.cloudflare.com/tunnel/)). Publishing requires a domain on Cloudflare ([get started](https://developers.cloudflare.com/tunnel/get-started/)).
- **[V]** Free Universal SSL covers the apex and first-level subdomains only ([Universal SSL](https://developers.cloudflare.com/ssl/edge-certificates/universal-ssl/)).
- **[V]** WebSockets are fully supported ([FAQ](https://developers.cloudflare.com/cloudflare-one/faq/cloudflare-tunnels-faq/)). SSE streams only with `Content-Type: text/event-stream`; anything else is buffered ([troubleshooting](https://developers.cloudflare.com/cloudflare-one/troubleshooting/tunnel/)).
- **[V]** Limits:
  - Request body: 100 MB on Free ([limits](https://developers.cloudflare.com/workers/platform/limits/)).
  - Proxy response timeout: 125 s, adjustable only on Enterprise ([connection limits](https://developers.cloudflare.com/fundamentals/reference/connection-limits/)).
  - **[I]** Both are fine for 5 MB photos and short API calls. Long HEB Sends or imports must stay asynchronous, which the current design already does.
- **[V]** Access service tokens: the client sends `CF-Access-Client-Id` and `CF-Access-Client-Secret` headers under a "Service Auth" policy. The default duration is 8760 h ([service tokens](https://developers.cloudflare.com/cloudflare-one/identity/service-tokens/)).
  - **[I]** A native app and its extensions can add these headers to any request, background sessions included.
  - **[I]** The secret ships inside the app binary, so it is a gate, not identity. The backend's own Apple sign-in still authenticates the user.
- **[V]** Access mTLS is not on the Free plan ([mTLS](https://developers.cloudflare.com/cloudflare-one/identity/devices/access-integrations/mutual-tls-authentication/)).
- **[V]** CDN terms: non-Enterprise users must use paid services "to serve video and other large files via the CDN" ([service-specific terms](https://www.cloudflare.com/service-specific-terms-application-services/)).
  - **[I]** A JSON API with occasional photos is unlikely to be affected.

### Reverse proxy + TLS on the home connection

- **[V]** Caddy's HTTP and TLS-ALPN challenges need ports 80 and 443 reachable. The DNS challenge needs no open ports, but needs a provider plugin ([automatic HTTPS](https://caddyserver.com/docs/automatic-https)).
- **[I]** A DNS-01 certificate does not make the server reachable. Inbound reachability still needs port forwarding, which conflicts with the no-open-ports rule.

### Other iOS facts

- **[V]** A Share extension starts a background `URLSession` upload with `sharedContainerIdentifier` set, then can exit "without affecting the outcome". The containing app is woken via `handleEventsForBackgroundURLSession` ([extension guide](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ExtensionScenarios.html), [sharedContainerIdentifier](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/sharedcontaineridentifier)).
- **[V]** Transfers started in the background are discretionary ([isDiscretionary](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/isdiscretionary)).
- **[V]** App Intents can run "entirely in the background" via `supportedModes` ([supportedModes](https://developer.apple.com/documentation/appintents/appintent/supportedmodes)).
- **[V]** APNs is an outbound HTTP/2 POST to `api.push.apple.com:443` (or port 2197) ([APNs](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns)). **[I]** It works from a homelab with no inbound access.
- **[I]** Off-LAN failure modes differ:
  - **Tailscale:** silent if the VPN isn't up when the intent fires.
  - **Cloudflare:** fails only if the tunnel or homelab is down.
  - **Both:** the homelab itself is now a single point of failure, with power, ISP and reboots. The watchdog push in [#59](https://github.com/enyiasonye/kitchenmate/issues/59) would need to be sent from somewhere that can notice the homelab is down.

---

## E. Cookidoo recipes

### What an anonymous visitor gets from the example URL

The page fetched was <https://cookidoo.thermomix.com/recipes/recipe/en-US/r914766>, downloaded with a Safari user agent and no cookies. It returned HTTP 200, 91 KB.

- **[V]** The page has two `application/ld+json` blocks. The first is a schema.org `Recipe` with:
  - `name`, `image` (assets.tmecosys.com), `totalTime` `PT40M`, `cookTime` `PT40M`, `prepTime` `PT10M`
  - `recipeYield` "4 portions", `recipeCategory` ["Pasta and rice dishes"]
  - **17 `recipeIngredient` strings** (for example "2 tbsp hemp seeds", "14 oz cherry tomatoes", "7 oz dried whole wheat pasta")
  - `nutrition`, `inLanguage` "en-US", `author` (Vorwerk), and a reference to `aggregateRating`

  The second block is an `AggregateRating` (4.5 from 17).
- **[V] There is no `recipeInstructions`** in the JSON-LD.
- **[V]** The visible HTML shows the ingredient list with **preparation notes the JSON-LD omits** (for example "cut into halves", "leaves only, plus an extra 2 sprigs to garnish", "salt-free (see Tip)"), plus difficulty, nutrition and device compatibility (TM7/TM6/TM5).
  - **No steps and no Tip text appear.** Instead the page says "Like what you see? This recipe and more than 100 000 others are waiting for you! Register for our 30-day free trial".
- **[V]** Quirks for a parser:
  - The JSON-LD ingredient strings contain HTML entities inside the JSON ("2 &frac12; oz brown onion"), so they need unescaping.
  - `cookTime` equals `totalTime`.
  - Units are US (oz, tbsp, sprigs) on the en-US page.
- **[V]** Page meta: `og:title`, `og:image`, `og:url`, and `robots: noarchive`.
- **[V]** `robots.txt` disallows only `/oauth2` and allows everything else ([robots.txt](https://cookidoo.thermomix.com/robots.txt)).
- **[U]** Whether a signed-in free account or a paid subscription sees the steps on the web. Home Assistant's docs describe free accounts as "Limited recipe access with full shopping list features" ([HA Cookidoo](https://www.home-assistant.io/integrations/cookidoo)).
- **[I]** The share text in the brief ("Check out this delicious recipe I found on Cookidoo®: <title> <url>") carries the title and URL. The title alone gives a recipe with no Ingredients. Fetching the URL adds Ingredients, image, times and yield. The share's UTI(s) from the Cookidoo app are **[U]** until a payload test like [#21](https://github.com/enyiasonye/kitchenmate/issues/21).

### Terms of Use (US)

Source: [Cookidoo US Terms of Use](https://cookidoo.thermomix.com/consent/web/documents/en-US/latest/tos), the page linked from the recipe page's footer for signed-out visitors. The document is headed "Mar 05, 2024". It is provided by Vorwerk, LLC and governed by California law (§6.3.1).

- **[V]** §1.3.6: unauthorised use includes "downloading Content by other technical means than those provided on Cookidoo® for that very purpose."
- **[V]** §1.3.2: "The User may only download and use the Content and the App on devices designated for such download."
- **[V]** §1.3.4: the user may reproduce Content only "to the extent that this is necessary for the contractual use".
- **[V]** §1.3.5: Content may be used "for own non-commercial purposes". §6.3.11 says it is "solely provided for personal and household use".
- **[V]** §1.1.9: do not "work around any technical limitations", or use it in a way that could "overburden or impair the infrastructure".
- **[V]** §4.2.5 / §4.2.10: Vorwerk may ban users from features or the Service.
- **[V]** The terms do not mention scraping, robots, APIs or reverse engineering by name.
- **[I]** Fetching a public recipe page server-side, even at personal volume, is arguably "other technical means". Using the private mobile API is more clearly so. The earlier [Cookidoo export research](https://github.com/enyiasonye/kitchenmate/blob/research/cookidoo-export/docs/research/cookidoo-export.md) reached the same reading from the UK terms.

### Unofficial clients

- **`cookidoo-api` (Python, miaucl).**
  - **[V]** Status: MIT, 196 stars, v0.19.0 (2026-10-14), last push 2026-11-25 ([GitHub](https://github.com/miaucl/cookidoo-api)).
  - **[V]** Auth is OAuth2 code + PKCE against `ciam.prod.cookidoo.vorwerk-digital.com`, using the Android app's client id `mobile-android` and redirect `com.vorwerk.cookidoo://code-grant`. It also has a browser-based `begin_login` / `complete_login` ([const.py](https://github.com/miaucl/cookidoo-api/blob/master/cookidoo_api/const.py), [cookidoo.py](https://github.com/miaucl/cookidoo-api/blob/master/cookidoo_api/cookidoo.py)).
  - **[V]** Methods (cookidoo.py):
    - `get_recipe_details`: ingredients by group, difficulty, notes, categories, collections, utensils, serving size, active and total time. **No steps** for platform recipes.
    - `search_recipes`.
    - Custom ("created") recipes, which do have steps (CRUD).
    - The shopping list: recipes, ingredient items, additional items, ownership edits, clear.
    - Managed and custom collections.
    - **The "My Week" calendar**: `get_recipes_in_calendar_week`, `add_recipes_to_calendar`, `remove_recipe_from_calendar`.
    - Subscription and devices.
  - **[V]** Paths are resolved through `.well-known` discovery (`well_known.py`, `MOBILE_HOME_PATH = ".well-known/mobile-home"`).
  - **[I]** The planning-relevant data a Cookidoo recipe class needs is reachable: My Week, collections and ingredients. This is all private-API use.
- **Home Assistant Cookidoo integration.**
  - **[V]** It provides a shopping-list to-do (check-off only), an additional-purchases to-do (full CRUD), a clear button, a **meal-plan calendar**, and subscription sensors.
  - **[V]** Email/password plus localisation, cloud polling every 90 s, Silver quality, since HA 2025.1 ([HA docs](https://www.home-assistant.io/integrations/cookidoo)).
- **`cookidoo-mcp`.**
  - **[V]** Apache-2.0, 1.2.0 (2026-07-29), stdio. Credentials come from `COOKIDOO_EMAIL` / `COOKIDOO_PASSWORD`. Covers recipes, shopping lists and meal planning, with `dry_run` on writes ([PyPI](https://pypi.org/project/cookidoo-mcp/), [repo](https://github.com/vitaliemiron/cookidoo-mcp)).
  - **[I]** Hermes could use this directly, outside KitchenMate. Same ToS exposure.

### Against ADR 4 and the domain model (flagged, not resolved)

- **[I]** ADR 4 allows sanctioned sources only, and rejected unofficial routes as "against platform terms". Its generic website path ("backend fetches the page with browser-like headers") would mechanically handle Cookidoo pages, because they carry JSON-LD. But Cookidoo's §1.3.6 is more specific than most recipe sites' terms. Whether the website path counts as sanctioned for Cookidoo is the open conflict.
- **[I]** Only these Cookidoo routes are clearly permitted:
  - the share text itself (title + URL);
  - the shopping-list share already planned in [#63](https://github.com/enyiasonye/kitchenmate/issues/63);
  - the owner opening the page in Safari and sharing it. ADR 4's Safari DOM path means the device, not the backend, captures the page.
- **[I]** ADR 4's completeness check expects "ingredients and steps". A Cookidoo page will always fail it.
- **[I]** The current terms describe Cookidoo recipes as nothing more than a link:
  - A **Bookmark** is "a recipe whose import found no recipe in the captured content".
  - **Weekly Picks** draw only **Saved** recipes.
  - **Automatic picks** off is described as the pause for "weeks cooking from Cookidoo on the Thermomix" ([PRD §4.8](../prd/v1.md)).

  A step-less but Ingredient-complete Cookidoo recipe that Weekly Picks can draw has no term in CONTEXT.md yet.

---

## F. HEB if the backend moves home

- **[V]** The HEB spike confirmed the mobile path works from the Mac and from a Supabase Edge Function ([ADR 5](../adr/0005-heb-unofficial-mobile-path-cart.md)). The earlier research found the claim that datacenter IPs are scored more harshly unreliable ([heb-integration-options.md §5](heb-integration-options.md)).
  - **[I]** A residential IP removes the cloud-IP question rather than adding risk.
  - **[U]** No primary source on H-E-B IP reputation either way.
- **[I]** ADR 5 and ADR 7 assume Edge Functions and a TypeScript `StoreAdapter`. They port directly to self-hosted Supabase, Appwrite (Node/Deno functions) or Convex actions. On PocketBase they need a Node/Deno sidecar or a Go port (see §A).
- **[I]** Token storage: "encrypted, backend-only, unreadable under RLS" carries over, but on PocketBase it becomes "superuser-only collection".
  - **[V]** The HEB research notes a refresh token "grants full access to the account, including saved payment methods" ([heb-integration-options.md](heb-integration-options.md)).
  - **[I]** The homelab plan keeps write-capable tokens in a separate small container because Hermes on the Docker VM "could be steered by a crafted" message. HEB tokens in a backend on that same VM sit against that rule, and so does an admin-level MCP.
- **[V]** `heb-sdk-unofficial` ships its own MCP server, and [dkaygithub/heb-mcp](https://github.com/dkaygithub/heb-mcp) runs one in Docker ([heb-integration-options.md](heb-integration-options.md)).
  - **[I]** Giving Hermes HEB tools directly would add agent-driven HEB traffic. ADR 5 limits traffic to "owner-driven actions, plus a periodic token refresh and a daily health check".

---

## How this fits the owner's homelab and second-brain plans

- **[I]** The second-brain plan wants "a small read endpoint or MCP on the app's backend: recipes, this week's meal picks, prep steps", read on demand in a later phase. Every connector is read-only "unless a later phase gives a reason to write". That matches level 1–2 scoping in §B, and doesn't need the backend itself to move.
- **[I]** "Prep steps" assumes recipes have steps. Cookidoo recipes fetched anonymously won't (§E).
- **[I]** The second-brain plan's Sunday agenda includes "pick 3–4 dinners, a prep day, and an H-E-B order day". That overlaps KitchenMate's Weekly Picks / Weekly Plan. Which system owns the plan is open.
- **[I]** The second-brain plan notes "Apple Reminders can't be read from a server". That matches KitchenMate's design, where the on-device App Intent reads Reminders ([#58](https://github.com/enyiasonye/kitchenmate/issues/58), [reminders-access.md](reminders-access.md)). So the Reminders → HEB MVP needs the phone to reach the backend wherever the backend lives.
- **[I]** The homelab plan's rules point at Cloudflare Tunnel + Access for a phone-facing backend:
  - no open ports;
  - the Docker VM reachable only over Tailscale;
  - never publish Hermes;
  - Cloudflare Tunnel only for backends "that must be public".

  The alternative is Tailscale on every family iPhone, with the background-traffic question in §D.
- **[I]** RAM budget: the homelab plan names RAM as the constraint, with an 8 GB Docker VM. Lighter options fit easily (PocketBase, PostgREST). Supabase or Appwrite at documented minimums need the planned 32 GB upgrade or a smaller service set.

---

## Open questions / unverified

1. Do Tailscale On Demand rules bring the tunnel up for a background App Intent and for `nsurlsessiond` uploads from a Share extension? Needs a device test.
2. Does a signed-in free Cookidoo account, or only a paid one, see recipe steps on the web? What does the recipe Share from the Cookidoo iOS app hand over (UTIs, text, URL)?
3. Does Cookidoo's §1.3.6 make a backend fetch of a public recipe page "unauthorised"? This is a judgement call, not a fact.
4. PocketBase's new host and release process after leaving GitHub: are releases, changelogs and Go module paths stable? The v0.43.1 release date is unknown.
5. Can PocketBase accept a native Apple ID token through a custom route, and can its JS `$http.send` reach APNs over HTTP/2 with ES256 signing? Both untested.
6. Real memory use of self-hosted Supabase or Appwrite with unused services removed, rather than documented minimums.
7. Whether any PocketBase MCP server can run as a non-superuser auth record.
8. Whether Nhost's MCP works against a self-hosted Hasura outside Nhost, and its transport.
9. Whether Convex validates Apple ID tokens as custom OIDC (the `typ` header requirement).
10. Tailscale Funnel bandwidth limits (unpublished).
11. If hosted Supabase is kept, does traffic from a homelab MCP count as activity against Free-plan pausing? Undocumented, as noted in [backend-hosting.md](backend-hosting.md).
12. H-E-B treatment of residential vs datacenter IPs: no primary source.

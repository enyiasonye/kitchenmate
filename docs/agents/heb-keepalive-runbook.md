# HEB keep-alive runbook

`heb-keepalive` refreshes the HEB token chain and measures how long a refresh token survives unused (#43). pg_cron ticks every 30 minutes; the function refreshes only when `next_refresh_at` has passed. The gap starts at 12 h and grows on each success: 18, 24, 36, 48, 72, 96, 168, 240, 336 h (about 6 weeks in all if nothing fails).

## Deploy (once)

1. Apply the migration: `supabase db push`.
2. Make two secrets and keep them in a password manager: `openssl rand -base64 32` for `HEB_TOKEN_KEY`, and another for `CRON_SECRET`.
3. `supabase secrets set HEB_TOKEN_KEY=... CRON_SECRET=...`
4. `supabase functions deploy heb-keepalive`
5. In the SQL editor, give the cron tick the URL and secret:
   ```sql
   select vault.create_secret('https://<project-ref>.supabase.co/functions/v1/heb-keepalive', 'heb_keepalive_url');
   select vault.create_secret('<CRON_SECRET>', 'cron_secret');
   ```

## Connect

From the repo root on the Mac:

```sh
HEB_KEEPALIVE_URL=https://<project-ref>.supabase.co/functions/v1/heb-keepalive CRON_SECRET=... \
  deno run -A --config supabase/functions/heb-keepalive/deno.json scripts/heb-connect.ts
```

In the sign-in tab, open DevTools → Network and tick **Preserve log** before signing in. Afterwards, filter by `status-code:302` (or `303`), open the last request and copy the whole **Location** response header. The console's "Failed to launch" line cuts the link off, so it can't be used.

Connecting again starts a new chain at a 12 h gap. If the household count isn't exactly one, connecting fails.

## Read the findings

```sql
select attempted_at, ok, error, idle_gap, chain_age from public.store_refresh_log order by attempted_at;
```

- The longest `idle_gap` with `ok` is a lower bound on the lifetime. The `idle_gap` of an `invalid_grant` row is an upper bound.
- `invalid_grant` ends the chain; no more attempts are made until you connect again. A large `chain_age` with a short gap points to an absolute chain lifetime instead.
- `unfinished` means an attempt died before saving, so an `invalid_grant` after it says nothing about the lifetime.
- `status …` and `error` rows are retried hourly. An `invalid_grant` right after one may mean HEB rotated the token but the reply was lost, not that the token aged out.

Post the findings on #43. Then set the keep-alive interval: `supabase secrets set HEB_KEEPALIVE_HOURS=<hours>`. It applies from the next refresh; to apply it now, run `update public.store_credentials set next_refresh_at = now();`.

Self-hosted (ADR 8), set the same secrets as environment variables of the functions container.

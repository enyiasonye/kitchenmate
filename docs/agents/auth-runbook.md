# Auth runbook

Sign in with Apple only, via Supabase's native ID-token flow ([PRD §2.1](../prd/v1.md)).

## One-time setup

1. Supabase dashboard → Authentication → Providers → Apple: enable, add `com.roehaus.kitchenmate` to **Client IDs** (native flow needs no secret key).
2. Put the project URL and **publishable** key in `Config/Supabase.xcconfig` (never the service-role key), then `xcodegen`.
3. Sign in once on the Owner's iPhone, then **disable sign-ups**: Authentication → Sign In / Providers → turn off "Allow new users to sign up". Existing sign-ins keep working.

## Recovery

- **Locked out / "Sign in again" loops**: sign in with Apple again; the same Apple ID maps to the same user.
- **Different Apple ID, or Owner row lost**: temporarily re-enable sign-ups in the dashboard, sign in, then in the SQL editor insert the new user into `household_members` with role `owner` for the Household, and disable sign-ups again. Alternatively edit the user under Authentication → Users.
- **Revoke sessions**: Authentication → Users → the user → sign out / delete.

## Session sharing

The session lives in the Keychain under `$(AppIdentifierPrefix)com.roehaus.kitchenmate.shared`, readable by the app, the share extension and the App Intent. Only the app refreshes (`ProcessRole.app`); other processes use `ProcessRole.reader` and `SharedSessionReader`, and on `.expired` save to the outbox and ask the Owner to open the app.

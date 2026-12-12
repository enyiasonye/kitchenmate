# 9. The Assistant reaches KitchenMate through our own MCP server, as a Household member that never Sends

Date: 2026-12-11
Status: Accepted

## Context

The family second brain runs Hermes Agent on the homelab and should answer questions about recipes, plans and the Grocery List for anyone in the family, and later make some changes. Hermes acts on whatever text reaches it, so anything it is allowed to do, a crafted message could make it do.

[Homelab backend, MCP for a family agent, and Cookidoo recipes](../research/homelab-backend-and-cookidoo.md) found that every off-the-shelf MCP server for these backends runs with admin rights and ignores per-owner access rules. Writes that bypass the app's server functions would also skip rules like "Add to groceries never sends" and the `updated_at` that sync relies on ([ADR 6](0006-local-first-own-sync.md)).

## Decision

- **Data belongs to the Household**, not to a person. The Household has members with a role: the **Owner** (signs in to the app) and the **Assistant**.
- **We build a KitchenMate MCP server** with a short fixed list of tools. It runs in Docker next to Hermes on the homelab with no published port, and signs in to Supabase as the Assistant member. RLS applies to it like any member.
- **First version is read-only:** Grocery List status, the cart as KitchenMate last saw it, the Weekly Plan and recipe lookup.
- **Later writes go only through the same server functions the app uses:** add a Grocery List entry, accept or swap Weekly Picks, set a week's Cookidoo mix. Entries the Assistant adds are marked as such.
- **Never:** Send, Done shopping, HEB sign-in or Reconnect, deletes. Those functions check for the Owner role.
- **No HEB tokens on the homelab.** HEB is only reached from Supabase.

## Rejected

- **The hosted Supabase MCP server or a community Postgres MCP:** admin rights or raw SQL; can't express "never Send".
- **A read-only database role over views:** simple for reads, but a second permission system once writes arrive.
- **Acting with the Owner's token:** can't be scoped; could Send.
- **The service-role key:** bypasses RLS entirely.

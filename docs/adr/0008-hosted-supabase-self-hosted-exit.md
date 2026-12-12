# 8. Stay on hosted Supabase; self-hosted Supabase is the planned exit

Date: 2026-12-11
Status: Accepted (amends [ADR 2](0002-backend-supabase-free-gemini-free.md): hosting)

## Context

The owner now runs a homelab (Proxmox, a Docker VM shared with Hermes Agent and 3–4 coding agents, Tailscale for admin, no open ports). Moving KitchenMate's backend there was considered, mainly for **cost**. KitchenMate uses the second of the org's two free Supabase projects, and if another project needs that slot, the only hosted option is Supabase Pro at $25/month.

[Homelab backend, MCP for a family agent, and Cookidoo recipes](../research/homelab-backend-and-cookidoo.md) compared PocketBase, Appwrite, self-hosted Supabase, Convex and Postgres + PostgREST. It found that:
- The phone app, Share extension and 7 AM App Intent must reach the backend off the LAN. That means Tailscale on every phone (unproven for background traffic) or a Cloudflare Tunnel.
- HEB tokens give full account access. A backend on the same VM as Hermes would break the homelab's rule of keeping write-capable tokens away from the agent.

## Decision

- **Keep hosted Supabase Free** (ADR 2) for now.
- **Exit: self-hosted Supabase on the homelab**, when the free slot is needed elsewhere. It is the same Postgres, Auth, RLS, pg_cron, pgmq, Edge Functions and Swift SDK, so the move is a database dump plus config, not a rewrite.
- **Portability rule:** use only Supabase features that also exist self-hosted. Hosted-only services such as branching, the hosted MCP server, log drains and dashboard-only settings stay out of the build and the runbook.
- The family assistant reaches KitchenMate through our own MCP server on the homelab ([ADR 9](0009-assistant-access-via-own-mcp.md)), which calls hosted Supabase. The phone never has to reach the homelab.

## Consequences

- The move needs about 4 GB of RAM for the Supabase stack (likely the planned 32 GB upgrade), a way for phones to reach the backend off the LAN (Cloudflare Tunnel + Access, or Tailscale), backups the owner runs, and somewhere for HEB tokens other than the Hermes VM. Each is decided at move time.
- Nothing about the move changes the app's contract: same schema, RLS and functions.

## Rejected

- **PocketBase:** no native Sign in with Apple ID-token flow; its JavaScript hooks can't run the TypeScript HEB SDK; no official Swift SDK or queue; pre-1.0 with no compatibility guarantee. Would rewrite ADRs 2, 4, 5 and 6.
- **Appwrite:** native Apple sign-in and an official MCP server, but heavier than self-hosted Supabase (19 containers, at least 4 GB RAM) with frequent breaking releases. Would also rewrite ADRs 2, 4, 5 and 6.
- **Moving to the homelab now:** solves no current problem; adds the off-LAN access and token-placement problems above.

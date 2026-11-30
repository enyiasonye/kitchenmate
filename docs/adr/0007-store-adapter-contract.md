# 7. Store adapter contract

Date: 2026-11-29
Status: Accepted
Ticket: [Second Store adapter contract](https://github.com/enyiasonye/kitchenmate/issues/34)

## Context

V1 has one Store (HEB, [ADR 5](0005-heb-unofficial-mobile-path-cart.md)), but Product mappings are per Store and the Synced List is bound to a Store. A second Store should plug in without changing the Grocery List, Send, Item mappings or notifications. The owner mostly orders delivery and does not need aisle locations, because the Store's own app shows them in store.

## Decision

**A thin interface, one implementation.** The Edge Functions define a TypeScript `StoreAdapter` interface, and HEB is its only implementation. There is no registry or plugin loading. Data carries `store_id` wherever it is per Store.

**Required core.**
- Sign-in: a web sign-in sheet that ends in an authorization code, exchanged on the backend. The stored credential is an opaque blob plus `expires_at`, refreshed under the per-Store lock, so a Store that uses cookies or API keys still fits. The app only sees three states: connected, needs Reconnect, or unavailable (Manual mode).
- Product search and product detail.
- Cart read.
- `ensureInCart(product, targetCount)`. The adapter hides whether the Store sets or adds quantities (HEB reads the cart, then sets). Send only passes target counts.
- Health check.

**Optional capabilities** are flags the Grocery List reads. It never checks which Store it is talking to. In V1 there is one flag: **default store**, meaning the store the account fulfils from (pickup or delivery). A Store without it skips the store-change notice.

**No aisle.** Aisle location is removed from V1 entirely: not in the contract, not in the Product snapshot, and lists are not sorted by aisle. Lists sort by section, then by Item name. This replaces the aisle parts of ADR 5 and [Grocery list and store mirror](https://github.com/enyiasonye/kitchenmate/issues/29).

**Product identity.** A Product is `{store_id, external_id}` plus a snapshot (name, size, image, link) that the adapter refreshes. Item mappings and Manual mode read only the snapshot.

**Standard failures.** Every adapter call returns one of:
- `auth_expired`: leads to Reconnect
- `unavailable` (breakage): leads to Manual mode
- `product_unavailable`: flagged for this run
- `product_gone`: discontinued, so the Product is unmapped
- `transient` (including rate limiting): retried with backoff

## Consequences

- A second Store means one new adapter, plus a store choice on the Synced List and in Settings. Nothing else changes.
- Stores that can't fit the sign-in shape or `ensureInCart` need this contract amended.
- Losing aisle sort is a deliberate V1 simplification. Adding it later is a new optional capability.

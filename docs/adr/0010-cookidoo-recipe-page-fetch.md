# 10. Cookidoo recipes: fetch the public recipe page, accepting the Terms of Use risk

Date: 2026-12-11
Status: Accepted (exception to [ADR 4](0004-import-pipeline-sanctioned-sources.md))

## Context

The Household cooks many meals from Cookidoo on a Thermomix and wants those recipes in KitchenMate's Weekly Picks and Add to groceries. Sharing a recipe from the Cookidoo app gives only its title and link (`https://cookidoo.thermomix.com/recipes/recipe/en-US/r914766`).

[Homelab backend, MCP for a family agent, and Cookidoo recipes](../research/homelab-backend-and-cookidoo.md) fetched that page signed out. It returns schema.org `Recipe` JSON-LD with title, image, times, yield and ingredients in US units, but no steps. Cookidoo's US Terms of Use (§1.3.6) call "downloading Content by other technical means than those provided on Cookidoo® for that very purpose" unauthorised. ADR 4 allows sanctioned sources only.

Cookidoo's `apple-app-site-association` lists the US app (`62XAY3557Y.com.vorwerk.cookidoo.us`) for `/recipes/recipe/*`, so the recipe URL opens the recipe in the Cookidoo app.

## Decision

- **A Cookidoo recipe is a Recipe with ingredients and no steps**, Saved as soon as it is added, without review.
- **Its ingredients come from one signed-out fetch of the public recipe page's JSON-LD**, made only when the Owner adds the recipe. No sign-in, no private API, no polling, no bulk fetching, no steps.
- The Ingredient parser reads the JSON-LD ingredient strings. This path uses no Claude call and no import Queue.
- **Fallback:** if the fetch fails or is blocked, the recipe keeps its title, link and photo if any, and Add to groceries tells the Owner to share Cookidoo's own shopping list instead (the sanctioned path).
- The recipe's source link is the Cookidoo URL, which opens the recipe in the Cookidoo app when it is installed.
- ADR 4's completeness check (ingredients and steps) does not apply to Cookidoo recipes.

## Consequences

- The fetch may break without notice or be blocked; the fallback keeps Cookidoo recipes usable for planning.
- No Cookidoo account is involved, so the Owner's subscription is not at risk from this path.

## Rejected

- **Sanctioned only (title and link, ingredients via Cookidoo's shopping list each week):** two apps every week, and KitchenMate can't build a grocery list from a plan.
- **Owner pastes or screenshots ingredients:** sanctioned, but manual for every recipe.
- **The private Cookidoo API (`cookidoo-api`):** needs the Owner's account credentials and puts the subscription at risk.

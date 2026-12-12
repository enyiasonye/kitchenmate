# KitchenMate

A recipe and grocery manager for one Household that plans the week's cooking and turns it into an HEB grocery order.

## Language

### People

**Household**:
The family whose recipes, plans and groceries KitchenMate keeps. Everything KitchenMate stores belongs to one Household, not to a person. One Household in V1.
_Avoid_: Family, account, team

**Owner**:
The Household member who signs in to the KitchenMate app, and the only one who can Send, finish a shop, or connect the Store account. Other people in the family reach KitchenMate only through the Assistant.
_Avoid_: User, admin

**Assistant**:
A Household member that is the family's AI agent, outside KitchenMate. It answers questions about recipes, plans and the Grocery List for anyone in the family. It may later add entries to the Grocery List or change Weekly Picks, but it never Sends, never finishes a shop, and never touches the Store account.
_Avoid_: Bot, agent, Hermes

### Recipes

**Ingredient**:
One line of a recipe's ingredient list. Keeps the line's original text exactly as imported, alongside the parts read from it: quantity, unit, name, and note. Its name may resolve to an Item; an Ingredient is the recipe's wording, not the thing bought.
_Avoid_: Ingredient line, component

**Imported**:
A recipe's state after an import produced it and before the owner has reviewed it. Not in the library's main view and never drawn into Weekly Picks.
_Avoid_: Draft (reserved for Weekly Picks), pending

**Saved**:
A recipe's state once the owner has reviewed and accepted it, or as soon as a Cookidoo recipe is added. Only Saved recipes can be drawn into Weekly Picks.
_Avoid_: Published, final

**Bookmark**:
A recipe whose import found no recipe in the captured content. Keeps what was captured (source, title, photo, raw text) and can be retried with more input, or written by AI on the owner's request, to become Imported.
_Avoid_: Failed import, stub

**AI-written**:
A lasting mark on a recipe whose content AI composed rather than extracted from its source. Set only when the owner asks AI to write a Bookmark.
_Avoid_: Generated, synthetic

**Cookidoo recipe**:
A Saved recipe whose source is a Cookidoo (Thermomix) recipe page. Has ingredients but never steps; the owner cooks it in the Cookidoo app, which its source link opens. Skips review and is Saved as soon as it is added, even if only its title and link could be read.
_Avoid_: Thermomix recipe, external recipe, link recipe

**Cover**:
The image shown for a recipe: either a photo (the source's image or one the owner uploads) or a Placeholder. Every recipe has exactly one Cover.
_Avoid_: Main photo, thumbnail, hero image

**Placeholder**:
One of a small fixed set of generic Covers for a kind of meal (Generic, Breakfast, Soup, Salad, Pasta, Meat, Seafood, Dessert), chosen automatically for a recipe without a photo until the owner picks another or uploads one.
_Avoid_: Default image, stock photo

**Source scan**:
A photo the owner shared as the source of a recipe (a cookbook page, a screenshot). Kept as captured content for extraction, never used as the Cover.
_Avoid_: Cover, recipe photo

### Planning

**Weekly Picks**:
The set of recipes KitchenMate proposes for the coming week; a draft the owner can swap or reject before accepting.
_Avoid_: Suggestions, recommendations

**Weekly Plan**:
The recipes the owner has accepted for a given week, each with its chosen servings. A recipe's last chosen servings is its default the next time it is planned. Accepting a plan does not by itself put anything on the grocery list.
_Avoid_: Meal plan, menu

**Cookidoo mix**:
How many of a round's Weekly Picks are Cookidoo recipes: none, some (a number), or all. Has a default and can be changed for a single week. When too few Cookidoo recipes are eligible, the rest are drawn from other recipes.
_Avoid_: Thermomix ratio, Cookidoo filter

**Favorite**:
A recipe the owner has marked as preferred; twice as likely to be drawn into Weekly Picks.
_Avoid_: Starred, liked

**Snooze**:
A temporary or open-ended hold that keeps a recipe out of automatic Weekly Picks while leaving it in the library and available to add by hand. Independent of Favorite.
_Avoid_: Hide, block, dismiss

**Swap**:
Replacing one of the Weekly Picks with a fresh random draw. A swapped-out recipe is excluded only for that round.
_Avoid_: Reject, skip

### Groceries

**Item**:
A store-agnostic thing the owner buys, which recipe ingredients and reminders resolve to. Has many Aliases and at most one Product per Store. Drawn as coarsely as possible: things the owner always buys the same Product for are one Item ("Milk"); things bought as different Products are separate Items ("Eggo Waffles", "Kodiak Waffles").
_Avoid_: Food, ingredient, grocery

**Alias**:
A phrase that names an Item (e.g. "waffles", "thick and fluffy", "eggo waffles"). Each Alias names exactly one Item.
_Avoid_: Synonym, keyword

**Product**:
A specific listing in a Store's catalog, chosen as what to buy for an Item at that Store.
_Avoid_: SKU, listing

**Store**:
A grocery retailer whose account KitchenMate places Products into. HEB is the only Store in V1.
_Avoid_: Retailer, vendor

**Synced List**:
A Reminders list, bound to one Store, whose reminders KitchenMate takes onto the grocery list and then marks completed. One Synced List in V1 (bound to HEB).
_Avoid_: Inbox, source list

**Sync Summary**:
What one sync run took from the Synced List: entries added, merged into existing entries, and left unresolved.
_Avoid_: Sync report, log

**Manual mode**:
The grocery list's state while KitchenMate can't place Products into the Store's account. The owner adds each entry's Product in the Store's own app and ticks it off; entries already sent with Send go to the Store automatically once it is reachable again.
_Avoid_: Offline mode, fallback mode

**Usually have**:
A flag on an Item the owner normally keeps stocked (salt, oil, spices). Such Items start unticked in the grocery review sheet, in their own collapsed section; dragging a row into or out of that section sets or clears the flag.
_Avoid_: Pantry staple, always-have

**Add to groceries**:
The deliberate step that turns a Weekly Plan, one recipe, or a shopping list shared from Cookidoo into Grocery List entries, through a review sheet of combined Items. It only adds to the Grocery List; it never sends anything to the Store.
_Avoid_: Build list, generate list

**Grocery List**:
KitchenMate's own list of what to buy, one entry per Item (or per unresolved text). It is fed by Add to groceries (including Cookidoo shopping lists) and the Synced List, and it is the only thing that places Products into the Store's account.
_Avoid_: Shopping list, cart

**Entry**:
One line on the Grocery List: an Item (or unresolved text), a buy count, the recipes, reminders and Cookidoo shares that fed it, whether the Assistant added it, an optional one-time Product, and whether it has been sent to the Store and ticked off.
_Avoid_: List item, line item

**Send**:
The owner's explicit action that places every pending entry's Product into the Store's account, adding only what was not already sent. Editing a sent entry makes it pending again.
_Avoid_: Sync, push, checkout

**Done shopping**:
The owner's action that clears ticked and sent entries from the Grocery List once a shop is finished. It never changes the Store's account.
_Avoid_: Clear list, reset

# Getting the Cookidoo shopping list into KitchenMate

Research date: 2026-11-30. Context: US Cookidoo account, Thermomix TM7, KitchenMate (SwiftUI, iOS 27) with Supabase Edge Functions (TypeScript).

## Summary

Vorwerk publishes no API for the shopping list, and has no partner export to other list apps. There are two usable routes:

1. **The share action in the Cookidoo app.** It is official, but its payload is undocumented.
2. **The private API used by the mobile app.** It gives structured data, but it is reverse-engineered, and the Terms of Use say not to download content this way.

## Routes

### 1. iOS share sheet from the Cookidoo app (official)
- The three-dot menu on the shopping list offers **print, share, purchase and erase (clear)**. Vorwerk's support page says sharing works through WhatsApp, email and iMessage ([Vorwerk: How to handle the Cookidoo App](https://support.vorwerk.com/hc/en-us/articles/360018569759-How-to-handle-the-Cookidoo-App)).
- Because it shares through messaging apps, the payload is **probably plain text**, or text plus a link. **This is unverified.** No primary source documents the UTI, the formatting, or whether the shared text follows the current grouping (by aisle or by recipe). A device test is needed.
- KitchenMate side: a Share Extension that accepts `public.plain-text` (and `public.url` as a fallback), then parses the lines. A low-tech alternative is the clipboard: Share > Copy, then paste into KitchenMate.

### 2. Print / email / web
- The list is on the Cookidoo website as well as in the app ([Thermomix US support](https://service.thermomix.com/hc/en-us/articles/360057056534-How-can-I-create-a-shopping-list-in-the-Cookidoo-recipe-portal)). The page says the list can be viewed "in different forms", meaning grouped by aisle/category or by recipe (Vorwerk app article above).
- Print gives a paper or PDF route. Its only use for KitchenMate would be OCR, so it is not worth pursuing.
- Vorwerk support says "creating, managing and exporting shopping lists" is unchanged ([new Cookidoo features](https://cookidoo.thermomix.com/foundation/en-US/articles/new-cookidoo-features)). No structured export file format (CSV/JSON) is documented anywhere.

### 3. Official API / partners
- There is **no public developer API**.
- In the US, the official integration is **ingredient ordering** (online grocery checkout from the list), and it is US-only ([Online Ingredient Ordering](https://cookidoo.thermomix.com/foundation/en-US/articles/online-ingredient-ordering), [Thermomix help: recipe shopping](https://service.thermomix.com/hc/en-us/articles/360051262573-What-is-recipe-shopping-Can-I-order-my-ingredients-online)). It sends the list to a retailer, not to a list app.
- I found no Cookidoo connector for Bring!, Alexa, Google or Paprika. A German secondary source says there is no direct Bring–Cookidoo interface and that you use share/export instead ([antwort.net](https://www.antwort.net/a/technologie/wie-kann-ich-die-bring-app-mit-cookidoo-verbinden.html)).
- **Paprika:** nothing found for Cookidoo specifically. Users who "share to Paprika" are most likely sharing a **recipe URL** to Paprika's web-clipper/browser, or pasting the shared list text. Paprika accepting the shopping-list share would depend on the shared payload; see device test Q1.
- EU only: Vorwerk publishes EU Data Act "Service Notices" for Cookidoo ([example, IE](https://www.vorwerk-group.com/content/dam/vorwerk-group/global/de/eu-data-act/ie/Service_Notice_Cookidoo_Ireland_ENGLISH_1.1.pdf)). These do not apply to a US account.

### 4. Unofficial clients
- **`cookidoo-api` (Python, miaucl)** ([GitHub](https://github.com/miaucl/cookidoo-api), [PyPI](https://pypi.org/project/cookidoo-api/)):
  - Built by intercepting traffic from the Android app. Actively maintained: v0.19.0 was released 2026-10-14.
  - Auth: OAuth2 authorization code + PKCE against Vorwerk CIAM, using the mobile app's public client ID. It scrapes the login HTML for `requestId` and posts the credentials. It also supports a browser-based `begin_login`/`complete_login`. Bearer tokens with refresh; the default lifetime is 12 h.
  - Shopping-list methods (endpoint keys are resolved through `.well-known/home`):
    - `get_shopping_list_recipes`, `get_ingredient_items` and `get_additional_items` (`pantry:home`)
    - add/remove recipe ingredients
    - edit ownership (checked)
    - add/edit/remove additional items
    - clear the list
  - Source: [cookidoo.py](https://github.com/miaucl/cookidoo-api/blob/master/cookidoo_api/cookidoo.py).
  - The README says it is not affiliated with Vorwerk and "may violate Cookidoo's Terms of Service".
- **Home Assistant Cookidoo integration** ([docs](https://www.home-assistant.io/integrations/cookidoo)) is built on that library:
  - Silver quality scale, cloud polling every 90 s, email/password sign-in plus country and language.
  - The recipe-ingredient list is effectively **read + check-off only**. "Additional purchases" support full CRUD.
  - It notes that Cookidoo cannot share shopping lists between accounts.
- Others: cookidump (recipe scraper, [github](https://github.com/gitnewcomer/cookidump_new)), `cookidoo-mcp` on PyPI, and a self-hosted Apple Watch shopping-list app (watchdoo) that uses `cookidoo-api`. Together they show the approach works in practice, and they also show how fragile it is.
- I found no maintained npm/TypeScript client. KitchenMate would port the endpoints itself (Deno Edge Function), or run Python somewhere else.
- **Breakage risk:**
  - Login relies on scraping CIAM HTML and on a mobile client ID, either of which Vorwerk can change at any time.
  - Endpoints are discovered from `.well-known/home`, which gives some resilience.
  - Storing the user's Vorwerk password, or a refresh token, in Supabase is a security liability.

### 5. Terms of Use
- Cookidoo's terms ([UK terms of use](https://cookidoo.co.uk/commerce/en/terms-of-use); the US equivalent is on cookidoo.thermomix.com and was not reviewed line by line):
  - They restrict "unauthorized use", which includes *downloading Content by other technical means than those provided on Cookidoo for that very purpose*.
  - They forbid overburdening the infrastructure.
  - Content is for personal, non-commercial use.
  - Vorwerk may restrict access or disable the account.
- Personal, low-volume polling is low practical risk but probably a breach of the letter of the terms. The share sheet is clearly permitted.

## Shape of shopping-list lines (from the private API, via cookidoo-api [helpers.py](https://github.com/miaucl/cookidoo-api/blob/master/cookidoo_api/helpers.py))

- **Ingredient item fields:**
  - `id`
  - `ingredientNotation`: the name, localized to the account language (en-US for this account)
  - `isOwned`: checked off
  - `quantity`: either `{value}` or `{from,to}`, so ranges such as "1 - 2"
  - `unitNotation`: e.g. "g", "tbsp"; can be absent for count items
  - `preparation`: e.g. "chopped"
- Items aggregate across recipes. The recipes on the list come from a separate call (`get_shopping_list_recipes`). Per-item recipe or aisle-category fields are **not mapped** by the library, so the category grouping shown in the app may exist in the raw JSON. This is unverified.
- **Additional items** are free text: `id`, `name`, `isOwned` only.
- **Implications for alias matching:**
  - Names are recipe-style ("onion", "unsalted butter, cut in pieces"). Strip `preparation`.
  - Expect metric units (Thermomix recipes weigh in grams) even on US accounts. Expect ranges.
  - Shared text probably renders lines like "200 g onions" (unverified).

## Ranked approaches

1. **Share Extension / paste parser (plain text).** Official and ToS-safe, with no credentials.
   - Risk: the text format is undocumented and may change.
   - Risk: grouping headers have to be parsed out.
   - Risk: it is a manual action each time.
2. **Private API through an Edge Function** (port `cookidoo-api`'s pantry endpoints to TS), using OAuth PKCE in an in-app browser to obtain the refresh token, so KitchenMate never stores the password.
   - Gives structured data (quantity, unit, preparation, owned), can sync check-offs back, and can be automated.
   - Risk: ToS breach.
   - Risk: login/endpoint breakage.
   - Risk: token security.
   - Risk: no TS library exists.
3. **Self-hosted Python sidecar using `cookidoo-api`** (or Home Assistant as a bridge), pushing to Supabase. Same data and the same ToS risk, but someone else maintains the parsing. Adds infrastructure that Supabase alone does not provide.
4. **Print to PDF + OCR.** Not recommended.
5. **Partner / Alexa / Bring / Paprika bridges.** None exist for the shopping list. Not viable.

## Open questions (need a device test, Cookidoo iOS app, US account)

1. Share from the shopping list: which UTIs are offered (text, URL, file)? Does KitchenMate's extension, or Paprika, appear in the sheet?
2. The exact text layout: headers by aisle or by recipe? Quantity/unit order? Are checked items included? Are "additional items" included?
3. Does the shared text follow the current view (aisle vs recipe)?
4. Is the share a deep link (`cookidoo.thermomix.com/...`) instead of text? If it is, is the page public or login-gated?
5. Does the web list offer copy, or anything beyond print?
6. Raw `pantry:home` JSON: is there per-item category or recipe info (capture it once with `cookidoo-api`)?
7. Units on a US account: metric, imperial, or both?

## Device test result (2026-12-01, Cookidoo iOS app, US account)

Captured with the Share sheet payload logger from the shopping list's Share action. Raw export deleted (personal data).

- **Payload:** `public.plain-text` only. No URL, no file, no structured data.
- **Layout:** all-caps category headers (e.g. `MEAT`, `SPICES & SEASONINGS`, `OTHERS`), each followed by a blank line and indented item lines. Grouping is by category, not by recipe; recipe names never appear.
- **Lines:** `<quantity> <unit> <name>[, <preparation>]`. US units (`oz`, `tbsp`, `tsp`, `can`, `sprigs`, `cloves`, `large`); ranges as `16 - 17.5 oz …`; some lines have no quantity (`grated Parmesan cheese`). Cookidoo combines amounts across recipes only when the unit matches (`0.5 oz olive oil` and `1 tbsp olive oil` stay separate).
- **Checked items are excluded** (a ticked `2 oz carrots` was absent).
- **Additional items** follow a final `ADDITIONAL ITEMS` header, name only (`Uncrustables`).
- A list with one recipe and one with three share in the same format.

**Answer to open questions 1–4 and 7:** text, by category, checked items excluded, additional items included, no link, US customary units. Route 1 (share extension / paste parsing) is confirmed workable; the unofficial API is not needed.

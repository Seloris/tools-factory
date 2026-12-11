# Vendor scan

Pages: `stockpile` · Components: `stockpile`

## Spec delta
- stockpile ~ FR-05 — « The Deals, Goods, Flip and History tabs switch the window's content; … Flip shows its own, History its summary line (FR-122) in their place. » → « The Deals, Goods, Flip, History and Vendor tabs switch the window's content; the window opens on the tab last opened, saved account-wide (Deals the first time); Deals and Goods show the same four cards, Flip shows its own, History its summary line (FR-122) and Vendor its totals (FR-134) in their place. »
- stockpile + FR-129 — On the Vendor tab, at an open auction house and outside any other scan, « Scan for vendor profit » reads every item listed at the house the character stands at, recorded as that house's last scan as FR-63's scan is, then searches the listings by others of each item whose lowest buyout is under its vendor sell price (the price a merchant pays); the button reads « Scanning… N% », then « Reading listings n/m », disabled, and away from an auction house « Open an auction house », disabled; a scan stopped by the auction house closing, not answering or another search lists nothing new and a chat line says so.
- stockpile + FR-130 — One line per auction whose buyout each is under the item's vendor sell price by at least the minimum profit each (FR-131), and one per commodity adding up its units listed that much under it, its buyout each their average: item, quantity, buyout each, vendor each, profit each (vendor each less buyout each, no auction house cut since a merchant buys it) and total profit, ordered by total profit, biggest first; an item with no vendor sell price is never listed; pointing at a line shows the item's own tooltip; the mouse wheel scrolls the lines.
- stockpile + FR-131 — The minimum profit each, 1 copper by default, typed as the confirmation's price (FR-102), is saved account-wide as soon as it reads; the lines follow at once, and a box left with what does not read shows the saved minimum again.
- stockpile + FR-132 — Each line's « Buy » buys it, one click each as the game requires: an auction at its buyout at once; a commodity's first click asks the game the price of that quantity now, the line then reading « Confirm N at {price each} », and a second click buys it, unless the price quoted, checked again each time the game quotes it anew, is above the line's listed price or no longer under the vendor sell price by the minimum, the purchase then dropped; with less gold than its price, a chat line says so and the line stays; Buy is disabled with the auction house closed, during a scan and while another purchase waits for the game's answer.
- stockpile + FR-133 — « Buy all (N) », above the lines, N counting them, buys the first line as its Buy does, one click per auction or per confirmation, then the next line, until none is left.
- stockpile + FR-134 — A bought line leaves the list with a chat line « Stockpile: bought N {item} for P profit at a vendor. »; a line already gone (bought by someone else, fewer listed, price changed, the game refusing, the auction house closed before the game answered) leaves the list with a short note above it, « {item}: gone, skipped. »; above the lines, « Spent S · expected profit P » sums the purchases since the last vendor scan.
- stockpile + FR-135 — What the Vendor tab buys is remembered for each character, item by item, up to the quantity bought; with a merchant window open, « Sell bought items (N) » sells to it from the bags those items, never more than was bought, and forgets what is sold; opening a merchant with such items in the bags writes « Stockpile: N items bought for vendor: sell them from the Vendor tab. »; with no merchant open the button is disabled and says to open one.
- stockpile + FR-136 — Before a vendor scan the Vendor tab says to scan an auction house for items listed under their vendor price; after one with no line, that nothing is listed under its vendor price at that house; it works without TradeSkillMaster.
- stockpile + FR-137 — The Vendor footer says Scan finds the auctions listed under their vendor sell price, Buy and Buy all buy one auction or one confirmation per click, and Sell bought items sells them at a merchant.
- stockpile - Non-goal: « Buying automatically: Buy only searches the item. »
- stockpile + Non-goal: « Buying without a click: Deals' Buy only searches the item, and the Vendor tab buys one auction or one confirmation per click. »

## Business decisions
- Where → a fifth tab, Vendor, beside History; Goods, Deals and Flip untouched (other sessions work there).
- Profit → vendor sell price less buyout each, no 5% cut; minimum 1c each, account-wide (a merchant takes it all).
- Buying → one click per auction, two per commodity (quote, then confirm): the auction house API asks a hardware click each.
- The vendor scan's browse is the house's scan (FR-63) too → one scan serves Flip and Vendor, no second scan of the house.
- Selling → one button at a merchant, only what this tab bought, per character, so the player's own stock of the same item is never sold beyond it.

## Technical defaults
- Scan → `Scan.start` then `Scan.depth` on the candidates (own listings left out), no second scan code; gear searched by its browse item key rather than the base key, and a non-commodity's depth keeps each auction's id, so Buy can place its bid at once.
- Vendor price → `C_Item.GetItemInfo` sellPrice; an item not cached is requested and waited for a few seconds after the browse, then skipped (shortcut: scan again picks it up).
- Purchases → `StartCommoditiesPurchase` / `COMMODITY_PRICE_UPDATED` / `ConfirmCommoditiesPurchase` (`CancelCommoditiesPurchase` when the quote no longer pays), `PlaceBid` for an auction, their success and failure events; each checked present on the Forever client first.
- Flip's purchase hooks ignore a buy the Vendor tab makes, so it never counts for a flip's Buy step.
- Code → the pure part (lines, order, totals, the bought ledger) in `Core.lua`, the tab in a new ui file loaded after `Shopping.lua`, reusing `ns.ui`'s row, money, tooltip and confirmation helpers; `UI.lua` only gains the tab; `.toc` and the component `CLAUDE.md` Structure list the file.
- Saved → the minimum and the bought ledger (per character) in `StockpileDB`; the lines and the session's totals are not saved (scan again after a reload).
- Selling → `C_Container.UseContainerItem` from the button's click, never in combat.

### Decided during build
- Purchase API on the Forever client → checked against `NaowhForever_Market/Purchase.lua` (interface 16001 only): `StartCommoditiesPurchase(itemID, quantity)`, `COMMODITY_PRICE_UPDATED(unit, total)` or `COMMODITY_PRICE_UNAVAILABLE`, `ConfirmCommoditiesPurchase`, `COMMODITY_PURCHASE_SUCCEEDED` / `_FAILED`; `PlaceBid(auctionID, buyout)`, `AUCTION_HOUSE_PURCHASE_COMPLETED(auctionID)` / `AUCTION_HOUSE_SHOW_ERROR`; never `CancelCommoditiesPurchase` after a confirm (Stockpile only hooked these calls before, so `Vendor.lua` is their one caller).
- Flip's hooks ignoring a Vendor buy → `ns.vendorBuying` set around the call; a Vendor commodity confirm keeps its place in Shopping's answer queue as `false` (the game answers in order).
- Commodity line (review) → one per item, its paying levels added up (the game sells the cheapest units first, and those that pay are the cheapest); its quote is refused above the listed total, or when it no longer pays, and checked again on each new quote while open.
- No answer from the game (review) → an auction counts as gone after 10 s (its answer tells its id; shortcut: an auction confirmed later is not in the bought ledger); a commodity has no timeout, its answers telling no item, so a late one never lands on the next purchase; the auction house closing while a purchase waits marks it gone; `AUCTION_HOUSE_SHOW_ERROR` ends only an auction's purchase.
- Not enough gold for a Buy → a chat line, the line stays (not « gone »).
- Sell bought items → a bag slot bigger than what is left to sell stays (a slot sells whole), so never more than bought; the count on the button and in the merchant's chat line is what a sale picks (review); a sale counts when asked.
- A vendor scan that stops keeps the previous lines; the totals and the gone notes reset when a vendor scan finishes; the last 3 gone notes show.
- Vendor tab → the rightmost tab, History left of it.
- `Scan.start`'s `onDone` also gets the browse rows; `Scan.depth` takes a browse item key in place of an id and keeps an item's auctions on demand; `UI.lua`'s scan takes an `after` callback, so the vendor scan is the house's scan (FR-63) with no second scan code.

## Stages
1. stockpile — `feat(vendor-scan): stockpile — Vendor tab: scan for auctions under vendor price, buy them, sell them to a merchant`

## Tests
- stockpile: core tests: lines from a scan's depth and sell prices (no sell price skipped, under the minimum skipped, equal to vendor skipped, one line per level or auction, order by total profit), totals after buys and gone lines, the bought ledger (add, sell capped at bought, forget, per character); `build` syntax check; manual in-game check (scan, Buy auction, Buy commodity two clicks, quote no longer paying, Buy all, a gone line, Sell bought items at a merchant).

## Progress
- [x] Stage 1 — stockpile
- [x] Review
- [-] Browser test: not run (no browser)
- [x] Spec merged

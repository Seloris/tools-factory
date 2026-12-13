# My consumables: a stock of consumables, bought only at a low price

Pages: `stockpile` · Components: `stockpile`

## Spec delta
- stockpile + FR-150 — On Deals only, a fourth sub-tab « My consumables (N) », N counting its lines to buy (FR-154), shows in place of the columns, the next batch bar and « Almost there » one line per consumable the person keeps a stock of for their own use; it is a list of its own, saved account-wide and shared by every character: an item tracked there gets no sell price and no signal, and the Goods tab, the cards, the Deals badge, the auction house chat line (FR-61), the price resets and Copy to TSM ignore it; the same item can also be tracked on Goods, each list with its own target and prices.
- stockpile + FR-151 — On My consumables, shift-clicking an item link or dropping an item on the window adds it to the list, without a target; right-clicking a line opens a menu with the item's name and « Stop tracking », which removes it from this list alone; a chat line confirms each.
- stockpile + FR-152 — A consumable's limit, the most to pay each, is its max price when one is set, else the average market price (FR-149's) less a percentage, 15% by default, typed once for the whole list above the lines (a whole number from 0 to 99); the max price is typed on the line as the confirmation's price is (FR-102), an emptied box going back to the percentage; both are saved as soon as they read, the lines following at once, and a box left with what does not read shows what is saved; without an average nor a max price there is no limit.
- stockpile + FR-153 — Each consumable has a target stock, a whole number from 1 typed on its line and saved as soon as it reads, an emptied box removing it; what is missing is the target less what is held on every character (FR-17, mail, auctions and purchases not counted yet included), never under 0.
- stockpile + FR-154 — A line shows the item, held over target with a meter, price now (FR-18), the average market price, the limit, the max price, how many to buy and what they cost, then « Buy », only when some is missing and the item's lowest buyout, not its market value alone, is at or under the limit; else a word in its place: « Set a target », « Set a max price » (no limit), « Stock full », « Not listed » (none by others, or only auctions holding more than is missing), or « Too dear », the first that applies in this order; the lines to buy come first, then the too dear and the not listed, then those to set, then the full ones; pointing at a line shows the item's tooltip as a Goods line's does (FR-81), clicking it searches the item as a Flip line's click does (FR-71), and the mouse wheel scrolls the lines.
- stockpile + FR-155 — « Buy », at any open auction house, buys from the list and never above the limit: a first click reads the item's listings by others at that house, the line then showing their lowest price and counting only the units at or under the limit, at most what is missing (an auction holding more than is missing left out); then one click buys the cheapest such auction, or for a commodity one asks the game the price of that quantity, the line reading « Confirm N at {price each} », and the next buys it, unless the price quoted, checked again at that click, is above those units' listed cost or the limit, or more than is still missing would be bought, the purchase then dropped; it is disabled with the auction house closed, during a scan or the Vendor tab's reading, and while another purchase waits for the game's answer; the gold, the unanswered quotes and a line that has just taken another's place are treated as on the Vendor tab (FR-132, FR-138).
- stockpile + FR-156 — A purchase from My consumables counts as held at once (FR-145), never for a flip nor among what « Sell bought items » sells (FR-135), and writes « Stockpile: bought N {item} at {price each}. »; a purchase that fails, or a reading that finds nothing at or under the limit, says so above the lines; what was read replaces price now on the line until the auction house closes, is scanned again or Check prices is clicked, goes back into that house's scan as a live search does (FR-104), and after a commodity's purchase is read again before the next.
- stockpile + FR-157 — With no consumable, the sub-tab says to shift-click an item link or drag an item in, then to type its target stock, and that it is offered only at a low price; its footer says what the limit is, that Buy reads the listings first and never pays above it, and to right-click a line to stop tracking it; Check prices there is enabled as soon as the list holds an item.
- stockpile ~ FR-34 — « Shift-clicking an item link, or dropping an item on the window, while it is open tracks the item; … » → « Shift-clicking an item link, or dropping an item on the window, while it is open tracks the item on Goods, or on My consumables while that sub-tab shows (FR-151); … »
- stockpile ~ FR-36 — « With nothing tracked, the Deals and Goods tabs show « Nothing tracked yet » … » → « With nothing tracked on Goods, the Goods tab and the Deals sub-tabs other than My consumables (FR-150), whose row stays on Deals, show « Nothing tracked yet » … »
- stockpile ~ FR-37 — « … there are no deals, the editor … » → « … there are no deals, My consumables keeps its names, targets and max prices and offers nothing to buy, the editor … »
- stockpile ~ FR-144 — « … an item the person stopped tracking (FR-34) since the flip started, at any step, is not tracked again by that flip, even after Back then Next; … » → « … an item the person stopped tracking (FR-34) since the flip started, at any step, is not tracked again by that flip, even after Back then Next, nor is an item of My consumables (FR-150) not on Goods, so that a stock kept for use is never offered for sale by itself; … »
- stockpile ~ FR-145 — « … from the game's auction window, a flip or the Vendor tab, counts as held … » → « … from the game's auction window, a flip, the Vendor tab or My consumables, counts as held … »
- stockpile ~ FR-148 — « … the choice, All the first time, is one for both tabs, saved account-wide; … » → « … the choice, All the first time, is one for both tabs, saved account-wide; Deals' My consumables (FR-150) is remembered apart and leaves the Goods choice as it was; … »
- stockpile - Non-goal: « Buying without a click: Deals' Buy only searches the item, and the Vendor tab buys one auction or one confirmation per click. »
- stockpile + Non-goal: « Buying without a click: a buy deal's Buy only searches the item, and the Vendor tab and My consumables buy one auction or one confirmation per click. »

## Business decisions
- Default percentage → 15% under the average market price, one setting for the whole list (the same 85% Suggest from TSM already calls a good buy price).
- What Buy does → a real purchase with the limit enforced, through the Vendor tab's purchase flow; a buy deal's Buy only opens a search in the game's window, where nothing stops a purchase above the limit, so it is not reused here.
- Item on Goods and in My consumables → allowed, two independent lines over one stock count, the units listed for sale or in the mail included; only its Goods line can offer to sell it, and a flip no longer puts a consumable on Goods by itself.
- No average market price → never offered until a max price is typed, rather than guessed from another price.
- Cards, badge and the auction house chat line → the trading goods alone, as today; the sub-tab's own count says how many consumables are cheap enough now.

### Decided during build
- Several words fit a line → the first of FR-154's order: no target, no limit, full, not listed, too dear (what the person must set shows first).
- Only auctions holding more than is missing → « Not listed », their price still shown (nothing there can be bought).
- Target lowered, stock arrived or item removed between the quote and the confirm → the purchase is dropped, as for a lowered limit (never more than is missing).

## Technical defaults
- Saved → `StockpileDB.consumables`, the percentage and its own item list, with defaults filled at load for existing users; never a flag on `StockpileDB.items`, which feeds Goods, the sell signals, the resets, Copy to TSM and the flips.
- Counts and price now → the per-item reading of Goods' rows, extracted once and used by both lists; no second read of TradeSkillMaster or of the scans.
- Limit → rounded down to the copper; a price equal to it is bought; a max price of 0 does not read.
- A bare number in the max price box is copper, as in the Vendor tab's minimum, the closest inline box: a slip buys nothing rather than too dear.
- Purchase → `Vendor.lua`'s own flow serves both lists, one purchase at a time between them: the line carries which price still pays and what its end does (Vendor: ledger, totals, profit line; consumable: neither), so quote timeouts, late answers and the click guard exist once; the game's purchase hooks see it as a Vendor purchase (held, never the flip's), and a flip's background depth read waits for it as for the Vendor tab's.
- Where the offer comes from → price now, the faction house's, even standing at Blackwater; the first click reads the open house, which then decides.
- Own file → `Consumables.lua`, loaded after `Vendor.lua`, with the sub-tab's table and inline boxes on `ns.ui`'s table helpers; `UI.lua` is at the edge of Lua 5.1's locals and upvalues (technical debt), so it only gains the sub-tab button, the routing of an added item and the render gate, no new main chunk local.
- Sub-tab saved apart from `db.kind` → Goods indexes its lists by `db.kind`, a fourth value would break it.
- Deals row → the next batch bar moves right of the fourth sub-tab; at the default width it still fits its button.
- Typing boxes lose focus before the lines scroll, change order or the sub-tab changes, as the batch box does, so a value never lands on another item; the order does not change while a box is being typed in.
- Not built, not asked: a percentage per item, a Buy all, a read of every consumable at once.

### Decided during build
- The consumables' reading state and their flow → in `Vendor.lua` beside the Vendor tab's, which `Consumables.lua` calls (one purchase at a time, one set of timeouts).
- An auction's price each → its buyout over its quantity, not rounded down (half a copper above the limit is above it).
- Units counted per commodity → the 20 cheapest price levels a search keeps (limit: fewer units offered at worst, the next reading takes the rest).
- What was read → kept in memory by item, marked unread after a commodity's purchase or failure.
- The Vendor tab's Buy all → never confirms a consumable's open quote, it lets it go.
- Tests of the flow → `tests/consumables_test.lua`, `vendor_test.lua` unchanged.
- An open quote the limit, the target or the stock no longer wants → let go as soon as the lines are drawn again, what was read kept, so that it never holds the flip's background read.
- The sub-tab shown → `StockpileDB.consumables.shown`; a sub-tab clicked on Goods leaves it as it is.
- The percentage → in the sub-tabs' row, where the next batch bar shows for the deals; the notes on a line of their own above the table, which holds two lines less under the TradeSkillMaster banner.
- A line's tooltip → Goods' own, its row built by the same function (`ns.itemRow`), market indicator included.
- The next batch bar's sentence → cut at the bar's end when too long, now that the bar is narrower.

## Stages
One component, two stages, each leaving the addon working.
1. stockpile, core and purchase flow — `feat(my-consumables): stockpile core — consumables' limit, missing stock and lines, Vendor purchase flow opened to them` (FR-144, the pure logic, the saved defaults, the shared purchase flow; the Vendor tab unchanged on screen)
2. stockpile, Deals sub-tab — `feat(my-consumables): stockpile Deals — My consumables sub-tab: track, set a target and a max price, buy under the limit` (everything seen, the `.toc`, the strings, the component `CLAUDE.md`)

## Tests
- stage 1, core tests: limit (percentage, 0%, max price over it whether higher or lower, max cleared, region average alone, no average, neither); missing (under, at and over the target, no target, purchase not counted yet, bought on an alt); line state for each word, at the limit exactly, 1 copper above, market value alone never offered, no TradeSkillMaster; order; units counted from listings (only those at or under the limit, capped at what is missing, an auction too big left out, none left); saved defaults on an empty and on an existing save, Goods items untouched; a flip's received consumable not added to Goods, still updated when already there.
- stage 1, vendor tests on the game stub: the existing ones stay green unchanged; for a consumable: read, quote, confirm; a quote above the limit or the listed cost never confirmed; the limit lowered between quote and confirm; an auction bought at its buyout; a refusal, no answer, the house closed midway; nothing in the Vendor ledger nor totals; a Vendor purchase waiting blocks it and the reverse; read again after a commodity.
- stage 2: no unit test of the window (it needs the game); `build`, core and vendor tests green.
- browser: none, the window lives in the game. The person's check at the end: the sub-tab with nothing on Goods, adding by shift-click and by drag, both boxes, a commodity and an auction bought, the stock rising at once, the next batch bar at the default size, Goods' own sub-tab unchanged.

## Progress
- [x] Stage 1 — stockpile, core and purchase flow
- [x] Stage 2 — stockpile, Deals sub-tab
- [x] Review
- [-] Browser test: not run (no browser)
- [x] Spec merged

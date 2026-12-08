# Stockpile window

Route: `/stockpile` (slash command of the SeloStockpile addon)

The player who trades auction house goods comes here to know, item by item, when to buy low and when to sell high, across all their characters, priced by TradeSkillMaster, and which goods to buy at the neutral Blackwater auction house to resell at home. Reference mockups: [2026-12-08-trading-assistant.html](../mockups/2026-12-08-trading-assistant.html), [2026-12-08-flip-tab.html](../mockups/2026-12-08-flip-tab.html).

## Window and title

- **FR-01** — `/stockpile` opens the window, and closes it when it is open; the close button and Escape close it, and the window can be dragged.
- **FR-02** — The title shows « Stockpile », then « Buy low, sell high ».
- **FR-05** — The Deals, Goods and Flip tabs switch the window's content; Deals is shown first; Deals and Goods show the same four cards, Flip shows its own.
- **FR-95** — Opening the auction house opens the window, when it is closed and FR-96's box is ticked, on the tab last used this session, beside the default auction house window on its right, scaled down (to 60% at least) so that it fits there without covering it, and back to its normal size once closed; closing the auction house closes the window again only when it opened this way and was not closed in between, a window opened by hand staying open.
- **FR-96** — The title bar holds a box « Open with the auction house », ticked by default, saved account-wide.
- **FR-38** — The game's addon list shows the addon as « Selo: Stockpile », nested under the collapsible « Selo » line (it loads only while Selo is enabled), and it keeps the stockpile saved under its former name, Stockpile.

## Prices and signals

- **FR-39** — Each tracked item has a Buy under price, a Sell over price and a Target stock; an item without both prices has the signal « Set prices » and is never a deal.
- **FR-40** — Sell signal: when price now is at or over Sell over and some of the item is held and not posted, the signal is « Sell N », N being everything held but what is already posted on the auction house.
- **FR-41** — Buy signal: when price now is at or under Buy under and held is under the target, the signal is « Buy N », N being the target minus held, whatever gold the character carries.
- **FR-42** — Otherwise the signal is « Wait »; an item with no price now has no signal (« — »).
- **FR-17** — Held sums the item on every character's bags, bank, mail and auctions, and the warband bank.
- **FR-18** — Price now is TradeSkillMaster's minimum buyout, else its market value; Paid each is TradeSkillMaster's smart average buy price; a missing value shows « — ».
- **FR-43** — The price gauge shows the buy zone in green on its left, the sell zone in gold on its right, and price now as a white tick, Buy under sitting at 30% of its width and Sell over at 72%.

## Summary cards

- **FR-44** — Buy now shows the number of buy deals and what buying them all costs at price now, and the gold the current character carries, as information only.
- **FR-45** — Sell now shows the number of sell deals and what selling them all at price now brings after the 5% auction house cut.
- **FR-46** — Profit waiting shows the gain of the sell deals (after the cut, against what was paid) plus the gain of the buy deals (bought at price now, sold later at Sell over after the cut), and each of the two below it.
- **FR-47** — Stock shows what everything held is worth at price now after the cut, its profit in percent of what was paid, what was paid, and the number of goods tracked.
- **FR-62** — With no deal, Buy now and Sell now show « 0 deals » and say no price is under the buy prices, or over the sell prices, and Profit waiting shows « — », nothing to do at today's prices; with nothing tracked they say to track goods and Stock shows 0 and « 0 goods ».

## Deals tab

- **FR-48** — The Deals tab's badge counts the buy and sell deals, and is hidden when there are none.
- **FR-49** — The Buy now column holds one card per buy deal: the item, « Buy N », the gauge, price now against Buy under and its gap in percent, the stock against the target with a meter, what N costs, a « Buy N » button, and the gain of selling N at Sell over after the cut.
- **FR-50** — The Sell now column holds one card per sell deal: the item, « Sell N », the gauge, price now against Sell over and its gap in percent, « Listed n / batch » (n, the character's own auctions of the item still listed, « — » until read at an auction house) and « Left in bags », the count in the bank and the paid each, a « Post N » button, N the batch due (FR-100), with the batch size beside it (FR-79) (« Listed », disabled, when a batch is still listed; « In the bank » when none are in the bags but some in the bank, else « Not in your bags »; at an auction house, disabled until the character's auctions are read), and the gain after the cut against what was paid, « on N » when the bags hold fewer than N.
- **FR-79** — Beside a sell deal's Post button, for an item posted as a quantity (a commodity; any other item posts one per click), a box holds the item's batch size (FR-99); a whole number from 1 can be typed and is saved for the item at once, Post N following it; an emptied box gives the item back the default batch (FR-99); what does not read is ignored, and leaving the box shows the saved batch.
- **FR-99** — Each item sells in batches: its batch size is the one typed for it (FR-79), else about one day of sales, TradeSkillMaster's region sold per day rounded, at least 20 (20 without sales data) and at most the count held.
- **FR-100** — Only one batch of an item is listed at a time, so that a big stock does not flood the auction house: a batch is due when the character's own auctions of the item still listed (sold ones left out) are fewer than a batch, and it is the batch less what is listed, capped by the bags; the rest stays in the bags for later; the character's auctions are read when the auction house opens and again after each post or cancel, and a post counts as listed at once, until a read a few seconds later shows it or not; the auctions of the player's other characters do not count.
- **FR-97** — On the Deals tab, at the auction house of the character's faction, a bar above the columns gives the next action: a big « Post next batch: N x {item} at {price} » button for the first sell deal with a batch due, in the Sell now column's order, posting it at the price Post uses (FR-29), the bar then moving to the next item due; with no batch due, it says « N {item} still listed: wait. Come back in about H h. », for the first sell deal with goods in the bags, H the hours the listed take to sell at the day's pace (1 to 24, « later » without sales data); with no sell deal holding goods in the bags, that nothing is to post now; « Reading your auctions… » until they are read; elsewhere the bar is hidden.
- **FR-51** — Deals are ordered by gain, biggest first; an empty Buy now column says nothing is cheap enough today and to check again after the next auction house visit, an empty Sell now column says nothing is worth selling yet, hold.
- **FR-52** — Under the columns, « Almost there » names the three Wait items nearest a signal, each with how far price now is above its buy price (while under target) or under its sell price (while some is held and not posted); it is hidden when none can come.
- **FR-53** — The Deals footer says Buy searches the item on the auction house and Post lists one batch from the bags at price now, its size typed beside it, and to point at a card for the detail.

## Goods tab

- **FR-54** — One line per tracked item: icon, name in its quality colour, held over target with a meter, Buy under, Price now, Sell over, the gauge (« no prices set » without prices), the signal, Paid each, and Profit if sold; a bar marks a Buy line in green, a Sell line in gold and a Set prices line in orange.
- **FR-55** — Goods lines are ordered Sell, then Buy, biggest gain first, then Wait, nearest a signal first, then Set prices, then the items with no price.
- **FR-20** — Profit if sold is held × price now after the 5% cut, minus held × paid each, green when positive and red when negative.
- **FR-23** — Pointing at a Goods line or a deal card shows the item's tooltip with the count in the bags, in the bank and on all characters.
- **FR-81** — The tooltip of a Goods line, a deal card or a flip line also shows TradeSkillMaster's figures, each left out when this TradeSkillMaster lacks it: market value, min buyout, historical price, region market average, region sale average, region sale rate and region sold per day; then, for the faction house and Blackwater, the age of the house's last scan and its four cheapest prices with their quantities (its lowest buyout and quantity listed when the price depth was not read), when that scan lists the item.
- **FR-24** — The mouse wheel scrolls the Goods lines, the deal cards, or the flip lines, when they do not all fit.
- **FR-33** — The Goods footer hints to click a line to set its buy price, sell price and target, to shift-click an item link or drag an item in to track it, to right-click a line to stop tracking it and to point at a line for the detail.

## Price editor

- **FR-56** — Clicking a Goods line opens the item's price editor over the window: TradeSkillMaster's market value, region average and lowest price on the auction house, the gauge with the market value as a dashed mark, then Buy under, Sell over and Target stock, each price with its percent of market value and the target with the count held on all characters.
- **FR-57** — The editor opens on the item's saved prices, else on the TradeSkillMaster suggestion; on its saved target, else on the count held.
- **FR-58** — Suggest from TSM sets Buy under to 85% and Sell over to 120% of TradeSkillMaster's market value, else of its region average; it is disabled when TradeSkillMaster has neither.
- **FR-59** — Prices are typed as gold, silver and copper (`1g 49s`, `58s`) or as a number of gold (`1.49`); a box under the fields shows the gain of one round trip after the 5% cut, each and in percent, and on the whole target.
- **FR-60** — Save, and Enter, keep the prices and the target only when Buy under is under Sell over, Sell over after the 5% cut pays more than Buy under, and the target is a whole number; else Save is disabled and the box says what to fix; Cancel, the close button and Escape close the editor unchanged.

## Actions

- **FR-28** — A sell deal's Post posts the batch due its button shows (FR-100), the rest staying in the bags; with none in the bags a chat message says to fetch it from the bank first.
- **FR-29** — Items are posted at price now rounded down to whole silver, for 24 hours; a non-commodity item posts one per click; the auction house must be open, and a price known, else a chat message says so.
- **FR-30** — A buy deal's Buy searches the item on the open default auction house window; with TradeSkillMaster's auction window open, a chat message asks to switch to the default one.
- **FR-31** — Check prices re-reads the counts and prices from TradeSkillMaster, without an auction house scan.
- **FR-61** — Opening the auction house, when there are deals, writes one chat line: « Stockpile: N to buy, M to sell. », N and M counting the buy and sell deals.

## Tracking

- **FR-34** — Shift-clicking an item link, or dropping an item on the window, while it is open tracks the item; right-clicking a Goods line stops tracking it; a chat line confirms each.
- **FR-35** — The tracked items, their prices, targets and batch sizes are saved account-wide, shared by every character; an item tracked before prices existed keeps its target and shows « Set prices ».
- **FR-76** — On the Deals and Goods tabs, Copy to TSM (disabled with nothing tracked) opens a box over the window holding a TradeSkillMaster group import string for one group, « Selo Stockpile », with every tracked item, already selected so Ctrl+C copies it, and a hint: in TSM, Groups, Import, paste, and to refresh it, delete the old Selo Stockpile group first, as TSM always imports a new group; typing does not change the string, and Escape, Enter or the close button close the box.
- **FR-36** — With nothing tracked, the Deals and Goods tabs show « Nothing tracked yet » and three steps: track an item, set its prices with Suggest from TSM or by hand, come back for the signals; Check prices is disabled and the footer hints how to track an item.

## Flip tab

- **FR-63** — On the Flip tab, at an open auction house, the button reads « Scan Horde » (or « Scan Alliance », the character's faction), or « Scan Blackwater » when the auctioneer is not of the character's faction; the scan reads every item listed there and records its lowest buyout and the quantity listed, with the house and the time, then the price depth (every buyout price listed with its quantity) of the tracked items listed there and, at Blackwater, of up to 150 likely flips, the biggest first: items cheaper after the cut than the capped average sale price and the faction house's lowest buyout when it is scanned, whatever the rules, so that a rule changed later needs no new scan; while it runs the button reads « Scanning… N% », disabled, and away from an auction house « Open an auction house », disabled.
- **FR-64** — Scans are saved account-wide for each realm, the last one of each house, so that one character scans its faction's house and another the Blackwater one; only a whole scan replaces the house's last one: a scan stopped by the auction house closing, not answering or another search keeps it, and a chat line says so; a finished scan writes « Stockpile: {house} auction house scanned, N items. »; the same holds for a rescan (FR-80), whose stop by its Stop button keeps the last scan too, and which writes « rescanned » once finished.
- **FR-80** — Beside the scan button, Rescan searches again, a hundred at a time, the items of the last scan of the auction house the character stands at, and records for each the same lowest buyout and quantity listed, with the house and the time, then reads the price depth as a whole scan does (FR-63); an item no longer listed drops out of the scan; while it searches the items the scan button reads « Rescan n/total », n counting the items searched, then the depth percent, disabled, and Rescan reads « Stop » and stops it; Rescan is disabled away from an auction house, during a full scan, and when that house has no scan yet, its tooltip then saying to click Scan first; the full scan stays as it is.
- **FR-65** — The first card is the character's faction auction house and the second the Blackwater one, each with the age of its last scan (« scanned 25 min ago », « scanned 2 h 10 min ago »), its item count and time; « never scanned » when there is none (« Booty Bay, neutral » under Blackwater's); from 2 hours the age is orange and says prices may have moved; during a scan its card shows the percent of the house's previous item count with a bar and « N of M items », or the count alone with no previous scan, then « price depth: N of M items » while the price depth is read.
- **FR-66** — An item is a flip when its Blackwater lowest buyout is under its target sell price: the lowest buyout at the character's faction house, capped at 20% above TradeSkillMaster's average sale price (region sale average, else market value), so that an overpriced listing at home is never a target.
- **FR-67** — A flip also passes the rules, so that an item that will not sell is never suggested: at least the minimum sold per day (TradeSkillMaster's region sold per day), and after the 5% cut at least the minimum profit each, in percent of its Blackwater price, and the minimum gold on its line; an item without TradeSkillMaster's sales data is never a flip.
- **FR-68** — The Rules card holds the minimum sold per day (1 by default), profit each (10%) and gold a line (1g); each is saved account-wide as soon as what is typed reads, the flips follow at once, and a box left with what does not read shows the saved rule again.
- **FR-69** — How many to buy is the sum of the Blackwater listings, cheapest first, priced up to the highest price that still makes the minimum profit each after the cut against the target sell price, capped at three days of sales, so that a lone cheap listing never stands for the dearer ones behind it; the cost and the profit are summed over those listings, the profit each and its percent are their average, and an item whose price depth was not read (a scan made before price depths) counts one at its lowest buyout, marked « no depth », its tooltip saying to scan Blackwater again; otherwise it is marked « 3 days » when the sales cap it, else « one price » when a single price is worth buying, else « all worth it ».
- **FR-70** — One line per flip, the biggest line profit first: item, Blackwater lowest price × how many to buy, target sell price (« cap » when the cap applies), average sale price, sold per day, profit each after the cut and its percent, how many to buy, and the line's profit.
- **FR-71** — Clicking a flip line searches the item at the open auction house, except during a scan; pointing at it shows the calculation: the Blackwater lowest buyout with the quantity listed, the highest price worth buying when it is above, the faction lowest buyout with its quantity, the cap when it applies, the target after the cut, the profit each, what buying the quantity costs, and « Only N at {price} is worth buying. » when a single price is worth buying.
- **FR-72** — The Flips card shows the number of flips, what buying them all costs and the profit expected after the cut, and the Flip tab's badge counts them, hidden when there are none; once both houses are scanned, the line under the table repeats the count, the cost and the expected profit, and counts the items left out: selling under the minimum a day, profit too low, and, when there is no flip, not cheaper at Blackwater.
- **FR-73** — Until both houses are scanned, the Flip tab says which one to scan (or both) in three steps, the done ones marked « (done) », and the Flips card says to scan both first; with both scanned and no flip, it says no item is cheap enough at Blackwater, to scan it again later or loosen the rules, and the Flips card shows « 0 flips ».
- **FR-74** — The Flip footer says to tick a line to add it to the shopping list and to click it to search the item, to buy at Blackwater and post at the faction's auction house, and that scans are shared by all characters; before both houses are scanned it only says what a scan records.
- **FR-75** — Without TradeSkillMaster, the Flip tab lists no flips and its Flips card shows « — », no prices without TSM; the house cards and the scan still work.
- **FR-82** — Each flip line has a checkbox, ticked while its item is on the shopping list: ticking it adds the item with the quantity the line says to buy and its Blackwater price as the most to pay each, and opens the shopping list; unticking it removes the item only while none of it is bought, else the box stays ticked.
- **FR-83** — Left of Rescan, the Flip footer's « Shopping list (N) » button, N counting the list's lines, opens the shopping list, or closes it when it is open.

## Shopping list

- **FR-84** — The shopping list is a window of its own, opened by a ticked flip, by « Shopping list (N) » and by `/stockpile list`, which closes it when it is open; the close button and Escape close it, it can be dragged and opens where it was left; the list, its quantities and the alt's name are saved account-wide, shared by every character.
- **FR-85** — One line per item: icon, name, bought over the quantity to buy, and the most to pay each; the quantity to buy is typed in the line, a whole number from 1, else the line keeps its quantity; the lines still to buy come first, in the order they were added, then the bought ones under a « Bought » separator (shown when both kinds are listed); the mouse wheel scrolls the lines when they do not all fit.
- **FR-86** — At an auction house, each purchase of a listed item, in the game's auction window or TradeSkillMaster's, adds its quantity to the line's bought count and writes « Stockpile: bought N {item}, B of Q. » (« — done. » once B reaches Q); a line is bought once its bought count reaches its quantity to buy, and buying more still counts (« 8 / 6 »); a bought line is ticked, greyed and struck through, its bought count green, and a line partly bought shows its count in orange.
- **FR-87** — The top card says what is left: with nothing bought, « N items to buy on M lines » and up to what the list costs at the max prices; with some bought, « Left: » and each line's quantity still to buy, the gold spent and up to what is left costs at the max prices; with everything bought, « All bought: N items on M lines » and the gold spent; a bar fills with the share bought.
- **FR-88** — The person never ticks a line by hand: right-clicking a line offers « Mark as bought », which raises its bought count to its quantity to buy, and « Remove from list ».
- **FR-89** — Clear bought removes the bought lines and Clear all every line, each disabled when there is none; a bought line stays until Clear bought, even once mailed, and a line stays when a new scan no longer lists its flip.
- **FR-90** — Copy to TSM (disabled on an empty list) opens a box over the list holding a TradeSkillMaster group import string for one group, « Selo Shopping », with every item of the list, bought or not, already selected so Ctrl+C copies it, and a hint: in TSM, Groups, Import, paste, and to refresh it, delete the old Selo Shopping group first; typing does not change the string, and Escape, Enter or the close button close the box, a click beside the box keeping it selected.
- **FR-91** — The alt's name is typed once in the list; at an open mailbox, « Send to {alt} » attaches from the bags what is bought on the list and not yet sent to the alt, never more, at most 12 attachments a mail, sends the mail, and writes « Stockpile: sent to {alt}: N {item}, … »; only a mail that left counts as sent; with more than 12 attachments to send it reads « Send to {alt} (1 of N) », one click per mail.
- **FR-92** — Send is disabled away from a mailbox and while a mail is being sent; with no alt it reads « Set your alt first » and the note says to type the name of the character who sells at home, same faction and same realm; once everything bought is sent it reads « All sent »; with bought items owed but none in the bags it reads « Take them from your mail first »; otherwise the note says it sends what was bought, 12 items a mail, one click per mail, same faction and same realm only.
- **FR-93** — An empty list says « Your shopping list is empty » and to tick flips on the Flip tab to add them, with how many to buy and the most to pay each.

## Item categories

- **FR-77** — The Goods lines, each Deals column and the flip lines are grouped by category, in this order: Plants (herbs), Elixirs (consumables: potions, elixirs, flasks…), Misc (everything else: essences, dyes, elemental, reagents…), Equipment (armor and weapons); the category comes from the game's item class, an item whose info is not loaded yet is in Misc until it loads; inside a category the items keep the order FR-51, FR-55 and FR-70 give, or the profit order FR-94 sets.
- **FR-78** — Each category has a header row, its name and its item count, above its items; clicking it folds or unfolds the category, its header staying; the fold state is saved account-wide, for each list on its own; a category with no item has no header.
- **FR-94** — The profit header of each list is clickable: Profit if sold on Goods, Profit on Flip, and « Gain » at the right of each Deals column's title; a first click orders the list by it, biggest first, a second smallest first, a third back to the list's own order; an arrow beside the header points down or up while the order applies; items without a value (no paid each, no gain) come last; the order applies inside each category and is saved account-wide, for each list on its own.

## Without TradeSkillMaster

- **FR-37** — When TradeSkillMaster is not loaded, a red banner says Stockpile needs it and to enable it then /reload; on Deals and Goods the cards show « — » and say no prices without TSM, the Goods lines keep their names, prices and targets with « — » for held, price now, gauge, signal, paid and profit, there are no deals, the editor still opens with its suggestion disabled, and the button reads « TSM needed », disabled.

## Non-goals

- Scanning the auction house for Deals and Goods: their prices are TradeSkillMaster's.
- Buying automatically: Buy only searches the item.
- A history of realized profits.
- Setting the prices of every item at once.

Retired: FR-03, FR-04, FR-06, FR-07, FR-08, FR-09, FR-10, FR-11, FR-12, FR-13, FR-14, FR-15, FR-16, FR-19, FR-21, FR-22, FR-25, FR-26, FR-27, FR-32, Q-01, Q-02

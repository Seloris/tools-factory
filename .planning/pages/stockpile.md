# Stockpile window

Route: `/stockpile` (slash command of the SeloStockpile addon)

The player who trades auction house goods comes here to know, item by item, when to buy low and when to sell high, across all their characters, priced by TradeSkillMaster. Reference mockup: [2026-12-08-trading-assistant.html](../mockups/2026-12-08-trading-assistant.html).

## Window and title

- **FR-01** — `/stockpile` opens the window, and closes it when it is open; the close button and Escape close it, and the window can be dragged.
- **FR-02** — The title shows « Stockpile », then « Buy low, sell high ».
- **FR-05** — The Deals and Goods tabs switch the content under the cards; Deals is shown first; the cards are the same on both tabs.
- **FR-38** — The game's addon list shows the addon as « SeloStockpile », and it keeps the stockpile saved under its former name, Stockpile.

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
- **FR-50** — The Sell now column holds one card per sell deal: the item, « Sell N », the gauge, price now against Sell over and its gap in percent, the count in the bags, in the bank and the paid each, a « Post N » button capped by the bags (« In the bank » when none are in the bags but some in the bank, else « Not in your bags »), and the gain after the cut against what was paid, « on N » when the bags hold fewer than N.
- **FR-51** — Deals are ordered by gain, biggest first; an empty Buy now column says nothing is cheap enough today and to check again after the next auction house visit, an empty Sell now column says nothing is worth selling yet, hold.
- **FR-52** — Under the columns, « Almost there » names the three Wait items nearest a signal, each with how far price now is above its buy price (while under target) or under its sell price (while some is held and not posted); it is hidden when none can come.
- **FR-53** — The Deals footer says Buy searches the item on the auction house and Post sells what is in the bags at price now, and to point at a card for the detail.

## Goods tab

- **FR-54** — One line per tracked item: icon, name in its quality colour, held over target with a meter, Buy under, Price now, Sell over, the gauge (« no prices set » without prices), the signal, Paid each, and Profit if sold; a bar marks a Buy line in green, a Sell line in gold and a Set prices line in orange.
- **FR-55** — Goods lines are ordered Sell, then Buy, biggest gain first, then Wait, nearest a signal first, then Set prices, then the items with no price.
- **FR-20** — Profit if sold is held × price now after the 5% cut, minus held × paid each, green when positive and red when negative.
- **FR-23** — Pointing at a Goods line or a deal card shows the item's tooltip with the count in the bags, in the bank and on all characters.
- **FR-24** — The mouse wheel scrolls the Goods lines, or the deal cards, when they do not all fit.
- **FR-33** — The Goods footer hints to click a line to set its buy price, sell price and target, to shift-click an item link or drag an item in to track it, to right-click a line to stop tracking it and to point at a line for the detail.

## Price editor

- **FR-56** — Clicking a Goods line opens the item's price editor over the window: TradeSkillMaster's market value, region average and lowest price on the auction house, the gauge with the market value as a dashed mark, then Buy under, Sell over and Target stock, each price with its percent of market value and the target with the count held on all characters.
- **FR-57** — The editor opens on the item's saved prices, else on the TradeSkillMaster suggestion; on its saved target, else on the count held.
- **FR-58** — Suggest from TSM sets Buy under to 85% and Sell over to 120% of TradeSkillMaster's market value, else of its region average; it is disabled when TradeSkillMaster has neither.
- **FR-59** — Prices are typed as gold, silver and copper (`1g 49s`, `58s`) or as a number of gold (`1.49`); a box under the fields shows the gain of one round trip after the 5% cut, each and in percent, and on the whole target.
- **FR-60** — Save, and Enter, keep the prices and the target only when Buy under is under Sell over, Sell over after the 5% cut pays more than Buy under, and the target is a whole number; else Save is disabled and the box says what to fix; Cancel, the close button and Escape close the editor unchanged.

## Actions

- **FR-28** — A sell deal's Post posts the number its button shows; with none in the bags a chat message says to fetch it from the bank first.
- **FR-29** — Items are posted at price now rounded down to whole silver, for 24 hours; a non-commodity item posts one per click; the auction house must be open, and a price known, else a chat message says so.
- **FR-30** — A buy deal's Buy searches the item on the open default auction house window; with TradeSkillMaster's auction window open, a chat message asks to switch to the default one.
- **FR-31** — Check prices re-reads the counts and prices from TradeSkillMaster, without an auction house scan.
- **FR-61** — Opening the auction house, when there are deals, writes one chat line: « Stockpile: N to buy, M to sell. », N and M counting the buy and sell deals.

## Tracking

- **FR-34** — Shift-clicking an item link, or dropping an item on the window, while it is open tracks the item; right-clicking a Goods line stops tracking it; a chat line confirms each.
- **FR-35** — The tracked items, their prices and targets are saved account-wide, shared by every character; an item tracked before prices existed keeps its target and shows « Set prices ».
- **FR-36** — With nothing tracked, the window shows « Nothing tracked yet » and three steps: track an item, set its prices with Suggest from TSM or by hand, come back for the signals; Check prices is disabled and the footer hints how to track an item.

## Without TradeSkillMaster

- **FR-37** — When TradeSkillMaster is not loaded, a red banner says Stockpile needs it and to enable it then /reload; the cards show « — » and say no prices without TSM, the Goods lines keep their names, prices and targets with « — » for held, price now, gauge, signal, paid and profit, there are no deals, the editor still opens with its suggestion disabled, and the button reads « TSM needed », disabled.

## Non-goals

- Scanning the auction house: prices are TradeSkillMaster's.
- Buying automatically: Buy only searches the item.
- A history of realized profits.
- Setting the prices of every item at once.

Retired: FR-03, FR-04, FR-06, FR-07, FR-08, FR-09, FR-10, FR-11, FR-12, FR-13, FR-14, FR-15, FR-16, FR-19, FR-21, FR-22, FR-25, FR-26, FR-27, FR-32, Q-01, Q-02

# Stockpile window

Route: `/stockpile` (slash command of the SeloStockpile addon)

The player who buys auction house goods ahead of an event comes here to see what the stockpile holds on all their characters, what it is worth today, and when and how much to sell or buy. Reference screenshot: [stockpile-window-reference.png](../blueprints/assets/stockpile-window-reference.png).

## Window and title

- **FR-01** — `/stockpile` opens the window, and closes it when it is open; the close button and Escape close it, and the window can be dragged.
- **FR-02** — The title shows « Stockpile », then the stockpile's name and its date range, from the first selling day to the end date (`Raid opening, 7-16 Dec 2026`).
- **FR-03** — Clicking the name opens one input holding the name and four dates `YYYY-MM-DD`: the first, second and third selling days and the end date; Enter saves them only when the name is not empty and the four dates are valid and in order, else a chat message says the expected form; Escape cancels.
- **FR-04** — A new stockpile is named « New stockpile », its selling days 7, 10 and 14 days ahead and its end date 16 days ahead.
- **FR-05** — The Buy and Sell tabs switch the table; Sell is shown first; the cards and the plan line are the same on both tabs.
- **FR-38** — The game's addon list shows the addon as « SeloStockpile », and it keeps the stockpile saved under its former name, Stockpile.

## Summary cards

- **FR-06** — Invested shows the sum of held × paid each over the tracked items, and the number of kinds of goods tracked.
- **FR-07** — « Sells for, at today's prices » shows held × price now summed, and below it what reaches the player after the 5% auction house cut.
- **FR-08** — « Profit if sold now » shows the after-cut worth minus what was paid, in gold and percent of what was paid, green when positive and red when negative.
- **FR-09** — Next step follows the plan's phase: before the first selling day, « Buy » when an item is under its target, else « Hold »; from the first selling day, « Sell » when a line has a sale due, else « Hold »; « Add goods » when nothing is tracked.
- **FR-10** — Under Next step, the next milestone and the days left to it: the first, second or third selling day, then « all out by » the end date, then « end date passed ».

## Selling plan

- **FR-11** — The plan line reads: a third from the first selling day, two thirds from the second, the rest from the third, all out by the end date; Early: up 50% sells a third; Stop: down 15% and still falling sells all.
- **FR-12** — An item's sale due is its share by the plan of the most it has held since tracked (a third, two thirds, all), minus what was already sold or is posted on the auction house, so a tranche sold or posted is never asked again.
- **FR-13** — Early rule: when price now is at least 1.5 × paid each, at least a third is due, before the first selling day too.
- **FR-14** — Stop rule: when price now is at most 0.85 × paid each and below the previous day's snapshot, all of it is due, before the first selling day too.
- **FR-15** — One price snapshot per item and day is taken at the first computation of the day; the previous day's snapshot is the latest one of an earlier day.

## Sell table

- **FR-16** — One line per tracked item: icon, name in its quality colour, Held, Paid each, Price now, Today, Break-even, Worth now, Profit, %, What to do; an orange bar marks a line with a sale due.
- **FR-17** — Held sums the item on every character's bags, bank, mail and auctions, and the warband bank.
- **FR-18** — Price now is TradeSkillMaster's minimum buyout, else its market value; Paid each is TradeSkillMaster's smart average buy price; a missing value shows « — ».
- **FR-19** — Today shows the change of price now against the previous day's snapshot, green when up and red when down, « — » without a snapshot.
- **FR-20** — Break-even is paid each / 0.95; Worth now is held × price now after the 5% cut; Profit is worth now minus held × paid each, % is profit against what was paid.
- **FR-21** — What to do says « Sell N » when the due items are in the current character's bags (N capped by the bags), « Fetch N from the bank » when none are in the bags, else « Hold ».
- **FR-22** — The Total row gives the number of lines and what was paid, the after-cut worth, the profit and its percent, and « sells for » the gross value.
- **FR-23** — Pointing at a line shows the item's tooltip with the count in the bags, in the bank, on all characters, the peak held, and the early or stop rule when it applies.
- **FR-24** — The mouse wheel scrolls the lines when they do not all fit.

## Buy table

- **FR-25** — The Buy table lists the items under their target quantity and those with no target yet, with a Target column after Held; What to do says « Buy N » (target minus held) or « Set a target ».
- **FR-26** — Clicking a target opens an input on it; Enter saves the new target quantity, Escape cancels.
- **FR-27** — The Total row gives the lines under target and the quantity to buy, and over those lines only their worth, profit and percent, and what buying them costs at price now.

## Actions

- **FR-28** — Clicking a Sell line with « Sell N » posts N on the auction house; Alt-click posts all of it in the bags; a « Fetch » line says in chat to fetch it from the bank first.
- **FR-29** — Items are posted at price now rounded down to whole silver, for 24 hours; a non-commodity item posts one per click; the auction house must be open, and a price known, else a chat message says so.
- **FR-30** — Clicking a Buy line searches the item on the open default auction house window; with TradeSkillMaster's auction window open, a chat message asks to switch to the default one.
- **FR-31** — Check prices re-reads the counts and prices from TradeSkillMaster, without an auction house scan.
- **FR-32** — On the Sell tab, Post action posts the first line with « Sell N », disabled as « Nothing to sell now » when none; on the Buy tab, Buy action searches the first line under target, disabled as « Nothing to buy now » when none.
- **FR-33** — The Sell footer hints to click a line to buy or post it, to point at a line for the detail and to alt-click a Sell line to post all of it in the bags; the Buy footer hints to click a line to buy it, click a target to change it, point at a line, shift-click or drag an item in to track it, and right-click a line to stop tracking it.

## Tracking

- **FR-34** — Shift-clicking an item link, or dropping an item on the window, while it is open tracks the item; right-clicking a line stops tracking it; a chat line confirms each.
- **FR-35** — The tracked items, their targets, snapshots and peaks, the name and the dates are saved account-wide, shared by every character.
- **FR-36** — With nothing tracked, the table shows « Nothing tracked yet » and how to add an item, and the Total row is hidden.

## Without TradeSkillMaster

- **FR-37** — When TradeSkillMaster is not loaded, a red banner says Stockpile needs it and to enable it then /reload; the lines keep their names, every figure and the Next step show « — », Check prices is disabled and the action button reads « TSM needed ».

## Non-goals

- Scanning the auction house: prices are TradeSkillMaster's.
- Buying automatically: a Buy line only searches the item.
- Several stockpiles at once: one stockpile per account.

## Open questions

- **Q-01** — An item at or over its target leaves the Buy table, so its target can no longer be raised there: should the Buy table offer a way to show every tracked item?
- **Q-02** — « Fetch N from the bank » is also shown when the items sit on another character or in the mail: should it name where they are?

Retired:

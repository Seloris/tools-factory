# Farm profit

What holds for a mob's profit on every page: its terms and its rules. Pages cite these `BR` ids, never restate them.

## Glossary

| Business term | Identifier | Business meaning |
|---|---|---|
| `Or / 100 kills` | `total` | What 100 kills of a mob give, coin, vendor sales and auction sales together |
| `Part HV` | `share` | The part of that gold coming from auction house sales |
| `Dépeçage` | `skins` | The gold the mob's skins give per 100 kills, skinning on |

## Business rules

- **BR-01** — A mob is listed when it is a common mob of the 1.12 tables; bosses, rare spawns, raid mobs, town NPCs, guards and members of the Alliance or the Horde, and spawns of world events only are left out.
- **BR-02** — A mob's gold per 100 kills is its average coin plus the vendor value of its gear and junk per kill, × 100, plus, for each other item (trade goods, reagents, consumables, quest items), its earnings for its expected units per kill × 100; a drop rarer than 0.05 units per 100 kills (gear and junk: 0.5) counts at its vendor value only, a rare skin only with skinning on; a soulbound quest item, or a drop reserved to players on its quest, is left out.
- **BR-03** — An item's earnings: when it has a market price and sells 5 or more a day, min(units, sold per day) × price × 0.95 (the auction cut) plus the remaining units at vendor price; otherwise all units at vendor price.
- **BR-04** — Skinning on, a skinnable mob's skins join its items, one skinning per kill; an item that comes from both loot and skins sums its units before the cap of BR-03; the skins' share is the earnings of the skin units; an item from both shares its earnings between them by units.
- **BR-05** — The AH share is the auction earnings over the gold per 100 kills, coin included, as a rounded percentage, « — » when the total is zero.
- **BR-06** — The market price is the average of the cheapest 15 % of units listed; prices are read at most once an hour; the stock for sale is shown beside the price and never changes a gain.
- **BR-07** — A mob's spawns are the points where it can appear, a point shared by several mobs split evenly between them, the sum rounded to the nearest, at least 1.

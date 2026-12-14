# Farm board

Route: `/` · Domain: `farm-profit`

A WoW Forever player on the EU Horde Normal auction house comes here to pick which mobs to farm for gold, skins included.

## Header

- **FR-01** — The header names the house, fixed, « EU · Horde · Normal* » (the asterisk explained: ruleset inferred), the time of the prices and their age, and a visible link « Data by Umbral Market » to umbralmarket.com/forever, so that the source's terms are met.
- **FR-02** — When the prices are sample ones (source unreachable or demo), a banner above the board says « Prix d'exemple : ce ne sont pas les vrais prix de l'hôtel des ventes », and prices older than 2 hours are marked « données anciennes ».

## Filters

- **FR-03** — Filter chips: « Monde ouvert », « Donjons » (where), « Non-élite » (mob), « Niveau 55+ », « Niveau 45–54 », « Sous le niveau 45 »; a mob passes when it matches any chip of each group used; « Non-élite » alone is on at start; « + Ajouter un filtre » adds one, ✕ removes one.
- **FR-04** — The search box filters on the mob's name, its zone, or the name of a drop worth more than zero, ignoring case and accents; `/` puts the focus in it.
- **FR-05** — A « Dépeçage » switch, on at start, adds or removes the skins of every skinnable mob in every figure of the board and the drawer.
- **FR-11** — The chips, the search, the switch and the open mob are kept in the URL, so a reload or a shared link shows the same board.

## Board

- **FR-06** — Above the board one sentence gives the number of mobs listed and the column and direction they are sorted on, what « Or / 100 kills » counts (`farm-profit` BR-02), that drop rates, skin yields and spawns are estimates from the 1.12 tables, that sales per day are estimates too, and that a click on a mob opens its full loot.
- **FR-07** — The board's columns: rank, « Monstre » (name, marked « Élite » when it is, zone · level range), « Spawns ≈ » (`farm-profit` BR-07, an estimate, right beside the name so that it is seen without scrolling; an unknown count reads « ? », never 0), « Or / 100 kills », « Part HV » (`farm-profit` BR-05), « Dépeçage » (the skins' gold per 100 kills and its part of the mob's gold, « — » when the mob is not skinnable or the switch is off), « Pièces » (the coin of 100 kills), « Meilleurs drops » (the three items earning most, skins marked, quest items tagged « quête », each with its drop rate (an item from both loot and skins: the chance to get it from either), the price of one unit, « En vente » (the units listed at the auction house, a read figure with no ≈, « — » when unknown or when the item has no auction house price), its sales per day and its earnings; tagged « vendeur », at its vendor price, when no unit goes to the auction house).
- **FR-08** — A click on the header of « Monstre », « Or / 100 kills », « Part HV », « Dépeçage », « Pièces » or « Spawns ≈ » sorts on it, « Monstre » ascending first, the others descending first, a second click reversing; the board starts on « Or / 100 kills » descending.
- **FR-09** — The board shows 100 rows, then « Afficher plus (N restants) » adds 100.

- **FR-12** — No text of the board is cut, and the page never scrolls sideways: on a window too narrow for every column the board scrolls inside its own frame.

## Mob drawer

- **FR-10** — A click on a mob opens a drawer: name, zone, levels, elite or not, spawns, gold per 100 kills and AH share, then « Ce que donnent 100 kills »: loot and skins in two groups, each line its item (tagged « quête » when it is a quest item), drop rate (marked estimate), units, price of one unit, units for sale (« En vente », as on the board), sales per day (marked estimate), and earnings, tagged « vendeur » when no unit goes to the auction house; a coin and vendor-value line; a Wowhead link for the mob; ✕ or Escape closes it.

## Non-goals

- Items to farm, another region, faction or ruleset, a language switch, kills per hour or gold per hour.

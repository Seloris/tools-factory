# Technical debt

A flat list, no sections, priorities or metadata, new items appended at the bottom. Format: `- **<Short title> (<scope>):** <One sentence stating what is wrong or missing, not how to fix it>. See [<File>](<relative-path>).`

- **Flip quantities are totals (stockpile, core):** A scan records the total quantity listed per item and folds gear variants under one item id, so a flip's « to spend » is a lower bound, its line and expected profits upper bounds (the quantity may include listings above the lowest price), and gear is priced by its cheapest variant. See [Core.lua](../tools/stockpile/Core.lua).
- **UI main chunk near Lua limits (stockpile, ui):** UI.lua's main chunk holds 193 of Lua 5.1's 200 locals and `ns.render` 53 of its 60 upvalues, which the syntax check does not catch: a few more and the file no longer loads in game. See [UI.lua](../tools/stockpile/UI.lua).
- **Zones from map boxes (farm-ticker, data):** A mob's zone comes from overlapping map rectangles and a hand-written zone level table, not from the zones' outlines, so mobs near a border or off their zone's levels may show the neighbour zone. See [build-data.mjs](../tools/farm-ticker/scripts/build-data.mjs).
- **Bosses guessed (farm-ticker, data):** Bosses missing from the encounter table are guessed as elites with one spawn, so a lone elite trash mob is left out and a boss with two spawns stays listed. See [build-data.mjs](../tools/farm-ticker/scripts/build-data.mjs).
- **Rare drops at vendor price (farm-ticker, data):** Drops under 0.05 per 100 kills (gear and junk under 0.5) are folded into one vendor value per mob, so a rare recipe or trade good is never priced at the auction house. See [build-data.mjs](../tools/farm-ticker/scripts/build-data.mjs).

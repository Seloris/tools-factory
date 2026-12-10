# Technical debt

A flat list, no sections, priorities or metadata, new items appended at the bottom. Format: `- **<Short title> (<scope>):** <One sentence stating what is wrong or missing, not how to fix it>. See [<File>](<relative-path>).`

- **Unchecked in-game API choices (wow-volume, ui):** The speaker atlas and texture names and the frame templates were never checked in a running client. See [ui.lua](../tools/wow-volume/ui.lua).
- **Flip quantities are totals (stockpile, core):** A scan records the total quantity listed per item and folds gear variants under one item id, so a flip's « to spend » is a lower bound, its line and expected profits upper bounds (the quantity may include listings above the lowest price), and gear is priced by its cheapest variant. See [Core.lua](../tools/stockpile/Core.lua).
- **UI main chunk near Lua limits (stockpile, ui):** UI.lua's main chunk holds 193 of Lua 5.1's 200 locals and `ns.render` 53 of its 60 upvalues, which the syntax check does not catch: a few more and the file no longer loads in game. See [UI.lua](../tools/stockpile/UI.lua).

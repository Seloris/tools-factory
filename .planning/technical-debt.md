# Technical debt

A flat list, no sections, priorities or metadata, new items appended at the bottom. Format: `- **<Short title> (<scope>):** <One sentence stating what is wrong or missing, not how to fix it>. See [<File>](<relative-path>).`

- **Unchecked in-game API choices (wow-volume, ui):** The `.toc` Interface number, the speaker atlas and texture names and the frame templates were never checked in a running client. See [ui.lua](../tools/wow-volume/ui.lua).

# selo — World of Warcraft addon: the Selo line of the game's addon list, under which every Selo addon nests

```component
kind: lib
stack: World of Warcraft addon (.toc manifest only), WoW Forever client (interface 16001)
layers: []
```

## Structure

One folder that WoW loads as is, under the name of its `.toc`, `Selo` (root `CLAUDE.md`, WoW addon names: the group's head, the one Selo addon whose name and title are plainly `Selo`):

- `Selo.toc`: the whole addon: `## Interface`, `## Title: Selo`, `## Group: Selo`, `## IconTexture` (a stock game icon, `Interface\Icons\INV_Misc_Gear_01`), and no file to load: no code, no SavedVariables, no slash command.
- Every other Selo addon's `.toc` declares `## Group: Selo` and `## Dependencies: Selo`, the mechanism Manners (`Dependencies`) and NaowhForever (`Group` and `Dependencies`) use in the WoW Forever client: the list shows them nested under this line, and they load only while it is enabled.

## Conventions

- Keep it a manifest: anything an addon needs goes in that addon, never here (root `CLAUDE.md`, Tools: nothing is shared).
- The `## Interface` follows the other addons' (`16001`, read from the client, as `tools/bar/CLAUDE.md` says).

## Testing

No command: there is no code to parse or run. The check is manual, in game: the addon list shows one « Selo » line, collapsible, with « Selo: Bar », « Selo: Stockpile » and « Selo: Target » under it.

## Local run

No server, no port. `scripts/deploy-addons.mjs` copies `Selo.toc` into the game as `{AddOns}/Selo/` (root `CLAUDE.md`, Local development), then `/reload` in game.

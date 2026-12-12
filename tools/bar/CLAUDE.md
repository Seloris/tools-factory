# bar — World of Warcraft addon: a row of three buttons (RestedXP, Stockpile, volume) beside Ellesmere UI's micro menu

```component
kind: lib
stack: World of Warcraft addon (Lua 5.1, WoW widget API, .toc manifest), WoW Forever client (interface 16001)
layers: [core, ui]
commands:
  build: npm install --no-audit --no-fund --silent && node check-syntax.mjs
  test: node test-core.mjs
```

## Structure

One folder that WoW loads as is, under the name of its `.toc`, `SeloBar` (root `CLAUDE.md`, WoW addon names):

- `SeloBar.toc`: the manifest (`## Interface`, `## Title: Selo: Bar`, `## Group: Selo` and `## Dependencies: Selo` (nested under the `selo` addon's line of the addon list, and loaded only when it is enabled), `## OptionalDeps` for load order only: the addon works without RXPGuides, SeloStockpile and EllesmereUIDataBars, `## SavedVariables: BarDB`, the row's position once moved and `volumes`, the volume in percent per output device, by its name, `0` for the system default, then the Lua files in load order).
- `core`: `locale.lua` (the strings, `ns.L`), `core.lua` (`ns.core`, pure logic: volume steps, next real device, the volume of the device switched to, flip state, the name of the bar holding Ellesmere UI's micro menu, tooltip lines; no frame, no WoW API).
- `ui`: `ui.lua`: the row, its move and its anchor, the three buttons and their tooltips, the sound CVars and output devices, the calls to the other addons.
- `media/`: the icons, white on transparent 128 px PNG tinted in game: `restedxp`, `gavel`, `speaker`, `speaker-muted`, `dot`. To redraw one: take its SVG paths from `.planning/mockups/2026-12-12-macro-buttons.html`, all in white in a 128 px `<svg viewBox="0 0 24 24">` alone on a page with no margin (RestedXP's dark pin outline, class `k`, as an SVG mask so that it is cut out; the dot is a plain disc), then `chrome --headless=new --default-background-color=00000000 --force-device-scale-factor=1 --window-size=128,128 --screenshot={file}.png {page}`. Keep no SVG here: the deploy would copy it.

Dev tooling only, never copied into the game: `package.json`, `package-lock.json`, `check-syntax.mjs`, `test-core.mjs`, `tests/`, `node_modules/`.

## The other addons

What this addon reads of them, from their installed code (none is an API: check these names when one of them is updated and its button stops working):

- **RestedXP** (`RXPGuides`), through `LibStub("AceAddon-3.0"):GetAddon("RXPGuides", true)`: `settings.ToggleActive()` shows or hides everything, `settings.profile.showEnabled` says which. The blue line follows a hook on `v2.events.Trigger`, which `ToggleActive` calls; a hook on `ToggleActive` itself would miss the close button, which captured the function.
- **Stockpile** (`tools/stockpile`): its frames `SeloStockpileFrame` and `SeloStockpileListFrame` (the flip's window) are shown and hidden as its slash command does; the flip's step is `StockpileDB.shopping.step` (1 to 5, 6 done, nil none).
- **Ellesmere UI** (`EllesmereUIDataBars`): a micro menu button is named `EWB_MM_EDB{bar}_{block}_{key}`, its bar `EllesmereUIDataBarsBar{bar}`. The buttons are never created in combat, so the bar is looked up again on leaving combat. The row's measures and colours are constants at the top of `ui.lua`, taken from the person's profile.

## Conventions

- Lua 5.1 as embedded by the WoW client: no `goto`, no `//`, no bitwise operators, no integer division; `unpack`, `select('#', ...)`, string methods as in 5.1. The WoW API (`CreateFrame`, `C_*` namespaces, CVars, events) is the platform: use it rather than reimplementing anything.
- One addon namespace: each file starts with `local addonName, ns = ...` and shares through `ns`; no new global except the SavedVariables.
- Event-driven: register events on a frame, never poll with `OnUpdate` when an event exists.
- Never call a protected function, nor change protected frames, in combat (`InCombatLockdown()`). The row itself is not protected: it may be anchored to Ellesmere UI's protected bar at any time.
- UI strings in French, through `ns.L` only.
- `locale.lua` and `core.lua` stay runnable on Lua 5.3 too (their tests run on fengari): no `unpack`, `table.getn`, `math.pow`, `loadstring`; numbers shown through `string.format("%d", …)` on a floored value.
- The client is WoW Forever (`_forever_`, product `wowf`, build 1.60.x), not current retail: its own API flavour (`WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`), close to retail but not equal. The `.toc` `## Interface` is its interface number, `16001`, read from the client, never guessed: `.build.info`'s `Version` (`1.60.1` gives 1·10000 + 60·100 + 1), `WTF/Config.wtf`'s `lastAddonVersion`, or `/dump select(4, GetBuildInfo())` in game. Before using an API, check that the client has it: an addon installed under `_forever_/Interface/AddOns` whose `.toc` lists `16001` and calls it.
- This stack has no selo pack: this section is the place to grow its rules; a pack can be made from it later (`C:/WS/webapp-factory/plugins/selo-flow/stacks/README.md`).

## Testing

- `build` parses every `.lua` file of this folder as Lua 5.1 (`luaparse`, a local npm dev dependency) and reports `file:line` for each syntax error. It does not run the code and does not check globals.
- `test` runs `tests/core_test.lua` (plain asserts) on `locale.lua` and `core.lua` through `fengari`, a local npm dev dependency. fengari is Lua 5.3, not the client's 5.1: the 5.1 syntax stays gated by `build`. `ui.lua` needs the game and has no unit test.
- **No `lint`:** no `lua`, `luac`, `luacheck` nor `busted` on this machine (checked 2026-12-04).
- The check of the row and its buttons is manual, in game (Local run).

## Local run

No server, no port. The repository's `scripts/deploy-addons.mjs` copies this folder into the game as `{AddOns}/SeloBar/`, without the dev tooling (root `CLAUDE.md`, Local development): on its own after each change of `main` in the base checkout, or by hand with `node scripts/deploy-addons.mjs` from the repository root (a worktree's copy included). Then `/reload` in game (a new addon, or a new file in one, needs the game restarted); `/console scriptErrors 1` shows Lua errors.

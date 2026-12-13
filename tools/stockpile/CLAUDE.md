# stockpile — World of Warcraft addon: buy low, sell high: a trading assistant for auction house goods across all characters, priced by TradeSkillMaster

```component
kind: lib
stack: World of Warcraft addon (Lua 5.1, WoW widget API, .toc manifest), WoW Forever client (interface 16001)
layers: [core, ui]
commands:
  build: npm install --no-audit --no-fund --silent && node check-syntax.mjs
  test: node test-core.mjs
```

## Structure

One folder that WoW loads as is, under the name of its `.toc`, `SeloStockpile` (root `CLAUDE.md`, WoW addon names; formerly `Stockpile`):

- `SeloStockpile.toc`: the manifest (`## Interface`, `## Title: Selo: Stockpile`, `## Group: Selo` and `## Dependencies: Selo` (nested under the `selo` addon's line of the addon list, and loaded only when it is enabled), `## OptionalDeps: TradeSkillMaster`, `## SavedVariables: StockpileDB`, then the Lua files in load order). The SavedVariables global keeps its former name on purpose: the settings file carried over from `Stockpile.lua` assigns `StockpileDB`; renaming the global would lose them.
- `core`: `Locale.lua` (the strings, `ns.L`), `Core.lua` (pure logic: money, prices typed in the editor, signals, rows, order and summary; no frame, no WoW API), `Tsm.lua` (counts and prices read through `TSM_API`), `Scan.lua` (the Flip tab's auction house scan: a summary browse query read page by page through `C_AuctionHouse`; apart, one item search per item of the flip whose price depth is asked, whose lowest price a Sell reads, or of the Vendor tab, kept under the game's 100 searches a minute, and which house is open).
- `ui`: `UI.lua`: the window, its actions (post, auction house search, track and untrack, lock), the row of sub-tabs shared by Goods and Deals (`ns.subs`, filled by `ns.fillSubs`; the cards and the badge keep counting every item) with Goods' price resets, the events, the `/stockpile` and `/flip` slash commands; it calls `core` only, but for the fields the files loaded after it put on `ns`. `Shopping.lua`: the flip window (`ns.shop`, loaded after `UI.lua`, whose helpers it reads from `ns.ui`): the five steps of a flip started from the lines ticked on the Flip tab (Buy, Collect, Send, Receive, Sell), the purchases read from the `C_AuctionHouse` calls (every one, the flip's or not, counts as held in `StockpileDB.incoming` until the character's mailbox is read, as TradeSkillMaster counts it only then; one made in TradeSkillMaster's own window is left to it), the mail to the alt, the Sell recap; its frame keeps the name `SeloStockpileListFrame`. `Vendor.lua`: the Vendor tab (`ns.vendor`, loaded after `Shopping.lua`, filled from `UI.lua`'s render through `ns.vendor.fill`): the house's scan, whose items listed under their vendor sell price show at once, then their listings read in the background (`Scan.depth`, held while the person buys), the purchases it makes through `C_AuctionHouse` (as `NaowhForever_Market`'s `Purchase.lua` does; `ns.vendorBuying`, the line being bought, tells `Shopping.lua`'s hooks to count them as held but leave them out of the flip), the sale of what it bought at a merchant; it also holds what My consumables read and buys for it (`vendor.consumables`, `vendor.buy`), one purchase at a time between the two. `Consumables.lua`: Deals' sub-tab My consumables (`ns.consumables`, loaded after `Vendor.lua`, filled from `UI.lua`'s render through `ns.consumables.fill`), a list of its own in `StockpileDB.consumables`: its lines with their target and max price boxes, the percentage, its tracking; its logic is in `Core.lua` (`Core.consumable`).

Dev tooling only, never copied into the game: `package.json`, `package-lock.json`, `check-syntax.mjs`, `test-core.mjs`, `tests/`, `node_modules/`.

## Conventions

- Lua 5.1 as embedded by the WoW client: no `goto`, no `//`, no bitwise operators, no integer division; `unpack`, `select('#', ...)`, string methods as in 5.1. The WoW API (`CreateFrame`, `C_*` namespaces, events) is the platform: use it rather than reimplementing anything.
- One addon namespace: each file starts with `local addonName, ns = ...` and shares through `ns`; no new global except the SavedVariables and the `SLASH_*` / `SlashCmdList` entries (and the named `SeloStockpileFrame` and `SeloStockpileListFrame`, for Escape to close them).
- Lua 5.1's limits are near in `UI.lua`: 200 locals alive at once in a file's main chunk, 60 upvalues in a function (`ns.render`), an upvalue of a function inside it counting too. A new part goes in a `do` block or on `ns`; `build` may not see a limit passed, the game then refuses the file.
- Event-driven: register events on a frame, never poll with `OnUpdate` when an event exists.
- Never call a protected function, nor change protected frames, in combat (`InCombatLockdown()`).
- UI strings in English (the person's choice for this tool), through one table in `ns.L`.
- TradeSkillMaster is read through `TSM_API` only (`TradeSkillMaster/App/API.lua` in the game's AddOns folder is the reference), each call in `pcall`: the window works, and says so, when TSM is not loaded.
- `Core.lua`, `Scan.lua` and `Vendor.lua` stay runnable on Lua 5.3 too (their tests run on fengari): no `unpack`, `table.getn`, `math.pow`, `loadstring`; numbers shown through `string.format("%d", …)` on a floored value, never `tostring` or `..` on a number.
- The client is WoW Forever (`_forever_`, product `wowf`, build 1.60.x), not current retail: its own API flavour (`WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`), close to retail but not equal (auction durations 2, 8 and 24 hours, for one). The `.toc` `## Interface` is its interface number, `16001`, read from the client, never guessed: `.build.info`'s `Version` (`1.60.1` gives 1·10000 + 60·100 + 1), `WTF/Config.wtf`'s `lastAddonVersion`, or `/dump select(4, GetBuildInfo())` in game. Before using an API, check that the client has it: an addon installed under `_forever_/Interface/AddOns` whose `.toc` lists only `16001` and calls it, or TradeSkillMaster's `IsForever()` branches.
- This stack has no selo pack: this section is the place to grow its rules; a pack can be made from it later (`C:/WS/webapp-factory/plugins/selo-flow/stacks/README.md`).

## Testing

- `build` parses every `.lua` file of this folder as Lua 5.1 (`luaparse`, a local npm dev dependency) and reports `file:line` for each syntax error. It does not run the code and does not check globals.
- `test` runs `tests/core_test.lua` (plain asserts) on `Locale.lua` and `Core.lua`, then `tests/vendor_test.lua` and `tests/consumables_test.lua` (My consumables' reading and purchases) on the real `Scan.lua` and `Vendor.lua` over `tests/wow_stub.lua` (a stub of the part of the game they call: a clock, frames, an auction house answering when the test says so; a new API call goes there), through `fengari`, a local npm dev dependency. fengari is Lua 5.3, not the client's 5.1: the 5.1 syntax stays gated by `build`, and `Core.lua`, `Scan.lua` and `Vendor.lua` keep to the common subset (Conventions). `Tsm.lua`, `UI.lua`, `Shopping.lua` and `Consumables.lua` need the game and have no unit test, nor has `Scan.lua`'s house scan.
- **No `lint`:** no `lua`, `luac`, `luacheck` nor `busted` on this machine (checked 2026-12-04). To add them later: Lua 5.1 with LuaRocks, `busted` and `luacheck --std lua51` plus the WoW globals.
- The check of the window and its actions is manual, in game (Local run).

## Local run

No server, no port. The repository's `scripts/deploy-addons.mjs` copies this folder into the game as `{AddOns}/SeloStockpile/`, without the dev tooling (root `CLAUDE.md`, Local development): on its own after each change of `main` in the base checkout, or by hand with `node scripts/deploy-addons.mjs` from the repository root (a worktree's copy included). TradeSkillMaster must be enabled. Then `/reload` in game after each change, `/stockpile` to open the window; `/console scriptErrors 1` shows Lua errors.

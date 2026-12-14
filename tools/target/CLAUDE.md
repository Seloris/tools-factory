# target — World of Warcraft addon: one click targets and marks the mobs picked in Farm Ticker

```component
kind: lib
stack: World of Warcraft addon (Lua 5.1, WoW widget API, .toc manifest), WoW Forever client (interface 16001)
layers: [core, ui]
commands:
  build: npm install --no-audit --no-fund --silent && node check-syntax.mjs
  test: node test-core.mjs
```

## Structure

One folder that WoW loads as is, under the name of its `.toc`, `SeloTarget` (root `CLAUDE.md`, WoW addon names):

- `SeloTarget.toc`: the manifest (`## Interface`, `## Title: Selo: Target`, `## Group: Selo` and `## Dependencies: Selo` (nested under the `selo` addon's line of the addon list, and loaded only when it is enabled), `## SavedVariables: TargetDB`: `mobs`, the imported list in its order, each `{ name, mark, on }`, and `position`, the window's once moved; then the Lua files in load order).
- `core`: `locale.lua` (the strings, `ns.L`), `core.lua` (`ns.core`, pure logic: the import, the default marks, the macro of a line, the ticked mobs, the scroll's bounds; no frame, no WoW API).
- `ui`: `ui.lua`: the window and its 12 secure lines, the mob list, the import box, the events, the `/selotarget` slash command.

Dev tooling only, never copied into the game: `package.json`, `package-lock.json`, `check-syntax.mjs`, `test-core.mjs`, `tests/`, `node_modules/`.

The text it imports is written by `tools/farm-ticker`: the contract is `farm-board` FR-16 (`.planning/pages/farm-board.md`).

## Conventions

- Lua 5.1 as embedded by the WoW client: no `goto`, no `//`, no bitwise operators, no integer division; `unpack`, `select('#', ...)`, string methods as in 5.1. The WoW API (`CreateFrame`, `C_*` namespaces, events) is the platform: use it rather than reimplementing anything.
- One addon namespace: each file starts with `local addonName, ns = ...` and shares through `ns`; no new global except the SavedVariables, the `SLASH_*` / `SlashCmdList` entries, the named `SeloTargetListFrame` and `SeloTargetImportFrame` (for Escape to close them) and `SeloTargetImportScroll` (its template names its parts after it).
- Event-driven: register events on a frame, never poll with `OnUpdate` when an event exists.
- **The window is protected**, through the secure lines it holds: in combat nothing may show, hide, move, resize or refill it. Only `redraw` (which does nothing in combat and runs again at its end) and the drag (ended on `PLAYER_REGEN_DISABLED`) touch it; a change the person asks for goes through `apply`. The list and the import box stay separate frames, neither parent of nor anchored to it, so that they work in combat; the window stays out of `UISpecialFrames`, as Escape would hide it from addon code.
- **Marks go through the macro only** (`/tm`): `SetRaidTarget` is refused to addon code on this client, and a unit's mark may be a secret value, so it is never read. Conditions are bare (`[harm,nodead]`): `[@unit]` does not resolve on this client.
- UI strings in English, through `ns.L` only.
- `locale.lua` and `core.lua` stay runnable on Lua 5.3 too (their tests run on fengari): no `unpack`, `table.getn`, `math.pow`, `loadstring`; numbers shown through `string.format("%d", …)` on a floored value.
- The client is WoW Forever (`_forever_`, product `wowf`, build 1.60.x), not current retail: its own API flavour (`WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`), close to retail but not equal. The `.toc` `## Interface` is its interface number, `16001`, read from the client, never guessed: `.build.info`'s `Version` (`1.60.1` gives 1·10000 + 60·100 + 1), `WTF/Config.wtf`'s `lastAddonVersion`, or `/dump select(4, GetBuildInfo())` in game. Before using an API, check that the client has it: an addon installed under `_forever_/Interface/AddOns` whose `.toc` lists `16001` and calls it.
- This stack has no selo pack: this section is the place to grow its rules; a pack can be made from it later (`C:/WS/webapp-factory/plugins/selo-flow/stacks/README.md`).

## Testing

- `build` parses every `.lua` file of this folder as Lua 5.1 (`luaparse`, a local npm dev dependency) and reports `file:line` for each syntax error. It does not run the code and does not check globals.
- `test` runs `tests/core_test.lua` (plain asserts) on `locale.lua` and `core.lua` through `fengari`, a local npm dev dependency. fengari is Lua 5.3, not the client's 5.1: the 5.1 syntax stays gated by `build`. `ui.lua` needs the game and has no unit test.
- **No `lint`:** no `lua`, `luac`, `luacheck` nor `busted` on this machine (checked 2026-12-04).
- The check of the window, the targeting and the marks is manual, in game (Local run), in and out of combat.

## Local run

No server, no port. The repository's `scripts/deploy-addons.mjs` copies this folder into the game as `{AddOns}/SeloTarget/`, without the dev tooling (root `CLAUDE.md`, Local development): on its own after each change of `main` in the base checkout, or by hand with `node scripts/deploy-addons.mjs` from the repository root (a worktree's copy included). Then `/reload` in game (a new addon, or a new file in one, needs the game restarted), `/selotarget` to open the window; `/console scriptErrors 1` shows Lua errors.

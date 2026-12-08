# wow-volume — World of Warcraft addon: a small window to control the game volume, mute and audio output device

```component
kind: lib
stack: World of Warcraft addon (Lua 5.1, WoW widget API, .toc manifest), WoW Forever client (interface 16001)
layers: [core, ui]
commands:
  build: npm install --no-audit --no-fund --silent && node check-syntax.mjs
```

## Structure

One folder that WoW loads as is, under the addon name `SeloVolume` (root `CLAUDE.md`, WoW addon names; formerly `WowVolume`):

- `SeloVolume.toc`: the manifest (`## Interface`, `## Title: Selo: Volume`, `## Group: Selo` and `## Dependencies: Selo` (nested under the `selo` addon's line of the addon list, and loaded only when it is enabled), `## SavedVariables: WowVolumeDB`, then the Lua files in load order). The SavedVariables global keeps its former name on purpose: the settings file carried over from `WowVolume.lua` assigns `WowVolumeDB`; renaming the global would lose them.
- `core.lua` (`core`): the logic with no frame, over the game's CVars (`Sound_MasterVolume`, `Sound_EnableAllSound`, `Sound_OutputDriverIndex`) through `C_CVar.GetCVar` / `C_CVar.SetCVar` and `Sound_GameSystem_*`.
- `ui.lua` (`ui`): the strings (`ns.L`), the full window and the mini bar, the addon-compartment entry, `/volume`, the saved mode and positions (`WowVolumeDB`), the events (`ADDON_LOADED`, `CVAR_UPDATE`); it calls `core` only.
- The one global frame name, `SeloVolumeFrame`, is there because `UISpecialFrames` (Escape closes) takes names: the only exception to the no-new-global rule below.

Dev tooling only, never copied into the game: `package.json`, `package-lock.json`, `check-syntax.mjs`, `node_modules/`.

## Conventions

- Lua 5.1 as embedded by the WoW client: no `goto`, no `//`, no bitwise operators, no integer division; `unpack`, `select('#', ...)`, string methods as in 5.1. The WoW API (`CreateFrame`, `C_*` namespaces, CVars, events) is the platform: use it rather than reimplementing anything.
- One addon namespace: each file starts with `local addonName, ns = ...` and shares through `ns`; no new global except the SavedVariables and the `SLASH_*` / `SlashCmdList` entries.
- Event-driven: register events on a frame, never poll with `OnUpdate` when an event exists.
- Never call a protected function, nor change protected frames, in combat (`InCombatLockdown()`).
- UI strings in French by default, through one table in `ns.L`, since the client's locale can differ (`GetLocale()`): an English fallback is fine.
- The client is WoW Forever (`_forever_`, product `wowf`, build 1.60.x), not current retail: its own API flavour (`WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`), close to retail but not equal. The `.toc` `## Interface` is its interface number, `16001`, read from the client, never guessed: `.build.info`'s `Version` (`1.60.1` gives 1·10000 + 60·100 + 1), `WTF/Config.wtf`'s `lastAddonVersion`, or `/dump select(4, GetBuildInfo())` in game. Before using an API, check that the client has it: an addon installed under `_forever_/Interface/AddOns` whose `.toc` lists only `16001` and calls it, or TradeSkillMaster's `IsForever()` branches.
- This stack has no selo pack: this section is the place to grow its rules; a pack can be made from it later (`C:/WS/webapp-factory/plugins/selo-flow/stacks/README.md`).

## Testing

- `build` is the only command: it parses every `.lua` file of this folder as Lua 5.1 (`luaparse`, a local npm dev dependency, no global install) and reports `file:line` for each syntax error. It does not run the code and does not check globals.
- **No `test`, no `lint`:** on this machine (checked 2026-12-04) there is no `lua`, `luac`, `luacheck` nor `busted` on PATH. The only Node-run interpreter without a global install, `fengari`, runs Lua 5.3, not the client's 5.1, so unit tests on it would accept code the game rejects; luacheck's npm package needs a Lua runtime too.
- To add tests later: install Lua 5.1 with LuaRocks, then `busted` and `luacheck` (`luacheck --std lua51` plus the WoW globals); add `test: busted` and `lint: luacheck {files}` to the block above. Keep `core` free of frames so it can be unit-tested with the WoW API stubbed.
- Until then, the check of behaviour is manual, in game (Local run).

## Local run

No server, no port. The repository's `scripts/deploy-addons.mjs` copies this folder into the game as `{AddOns}/SeloVolume/`, without the dev tooling (root `CLAUDE.md`, Local development): on its own after each change of `main` in the base checkout, or by hand with `node scripts/deploy-addons.mjs` from the repository root (a worktree's copy included). Then `/reload` in game; `/console scriptErrors 1` shows Lua errors.

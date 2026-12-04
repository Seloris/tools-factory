# wow-volume — World of Warcraft addon: a small window to control the game volume, mute and audio output device

```component
kind: lib
stack: World of Warcraft addon (Lua 5.1, WoW widget API, .toc manifest), Retail client
layers: [core, ui]
commands:
  build: npm install --no-audit --no-fund --silent && node check-syntax.mjs
```

## Structure

No addon code yet: a later session writes it. Expected shape, one folder that WoW loads as is:

- `WowVolume.toc` (name to be chosen by that session): the manifest (`## Interface`, `## Title`, `## SavedVariables`, then the Lua files in load order).
- `core`: the logic with no frame, over the game's CVars (`Sound_MasterVolume`, `Sound_EnableAllSound`, `Sound_OutputDriverIndex`…) through `GetCVar` / `SetCVar` and `Sound_GameSystem_*`; the saved settings.
- `ui`: the window (frames, sliders, check buttons, dropdown), the slash command, the minimap or addon-compartment entry if any; it calls `core` only.

Dev tooling only, never copied into the game: `package.json`, `package-lock.json`, `check-syntax.mjs`, `node_modules/`.

## Conventions

- Lua 5.1 as embedded by the WoW client: no `goto`, no `//`, no bitwise operators, no integer division; `unpack`, `select('#', ...)`, string methods as in 5.1. The WoW API (`CreateFrame`, `C_*` namespaces, CVars, events) is the platform: use it rather than reimplementing anything.
- One addon namespace: each file starts with `local addonName, ns = ...` and shares through `ns`; no new global except the SavedVariables and the `SLASH_*` / `SlashCmdList` entries.
- Event-driven: register events on a frame, never poll with `OnUpdate` when an event exists.
- Never call a protected function, nor change protected frames, in combat (`InCombatLockdown()`).
- UI strings in French by default, through one table in `ns.L`, since the client's locale can differ (`GetLocale()`): an English fallback is fine.
- The Retail Interface number in the `.toc` is read from the current client (`/dump select(4, GetBuildInfo())` in game), never guessed.
- This stack has no selo pack: this section is the place to grow its rules; a pack can be made from it later (`C:/WS/webapp-factory/plugins/selo-flow/stacks/README.md`).

## Testing

- `build` is the only command: it parses every `.lua` file of this folder as Lua 5.1 (`luaparse`, a local npm dev dependency, no global install) and reports `file:line` for each syntax error. It does not run the code and does not check globals.
- **No `test`, no `lint`:** on this machine (checked 2026-12-04) there is no `lua`, `luac`, `luacheck` nor `busted` on PATH. The only Node-run interpreter without a global install, `fengari`, runs Lua 5.3, not the client's 5.1, so unit tests on it would accept code the game rejects; luacheck's npm package needs a Lua runtime too.
- To add tests later: install Lua 5.1 with LuaRocks, then `busted` and `luacheck` (`luacheck --std lua51` plus the WoW globals); add `test: busted` and `lint: luacheck {files}` to the block above. Keep `core` free of frames so it can be unit-tested with the WoW API stubbed.
- Until then, the check of behaviour is manual, in game (Local run).

## Local run

No server, no port. To try it, the folder must sit in the game's addon folder under the name of its `.toc`: `World of Warcraft/_retail_/Interface/AddOns/{AddonName}/` (copy the addon files, or link the folder: `mklink /J "{WoW}\_retail_\Interface\AddOns\{AddonName}" "{repo}\tools\wow-volume"`; the dev tooling files are ignored by the game). Then `/reload` in game after each change; `/console scriptErrors 1` shows Lua errors.

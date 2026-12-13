// Dev tooling, not part of the addon: runs tests/core_test.lua against Locale.lua and Core.lua, then tests/vendor_test.lua
// and tests/consumables_test.lua against Scan.lua and Vendor.lua on a stub of the game (tests/wow_stub.lua), each in a fresh Lua, loaded as the game
// loads them (each chunk gets the addon name and the shared namespace table as `...`).
// shortcut: fengari is Lua 5.3, the client is 5.1; check-syntax.mjs still gates 5.1 syntax. Move to busted on Lua 5.1 when installed.
import { readFileSync } from "node:fs";
import { join } from "node:path";
import fengari from "fengari";

const { lua, lauxlib, lualib, to_luastring, to_jsstring } = fengari;

function run(files) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  lua.lua_newtable(L);
  const ns = lauxlib.luaL_ref(L, lua.LUA_REGISTRYINDEX);
  for (const file of files) {
    const src = readFileSync(join(import.meta.dirname, file));
    let status = lauxlib.luaL_loadbuffer(L, src, null, to_luastring("@" + file));
    if (status === lua.LUA_OK) {
      lua.lua_pushstring(L, to_luastring("SeloStockpile"));
      lua.lua_rawgeti(L, lua.LUA_REGISTRYINDEX, ns);
      status = lua.lua_pcall(L, 2, 0, 0);
    }
    if (status !== lua.LUA_OK) {
      console.error(to_jsstring(lua.lua_tostring(L, -1)));
      process.exit(1);
    }
  }
}

run(["Locale.lua", "Core.lua", "tests/core_test.lua"]);
run(["Locale.lua", "Core.lua", "tests/wow_stub.lua", "Scan.lua", "Vendor.lua", "tests/vendor_test.lua"]);
run(["Locale.lua", "Core.lua", "tests/wow_stub.lua", "Scan.lua", "Vendor.lua", "tests/consumables_test.lua"]);

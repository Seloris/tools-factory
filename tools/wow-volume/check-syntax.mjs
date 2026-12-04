// Dev tooling, not part of the addon: parses every .lua file under this folder as Lua 5.1 (the WoW client's dialect).
// Prints file:line: message per syntax error and exits 1; exits 0 when every file parses (or there is none).
import { readdirSync, readFileSync } from "node:fs";
import { join, relative } from "node:path";
import luaparse from "luaparse";

const root = import.meta.dirname;
const files = readdirSync(root, { recursive: true })
  .filter((f) => f.endsWith(".lua") && !f.split(/[\\/]/).some((p) => p === "node_modules" || p.startsWith(".")))
  .map((f) => join(root, f));

let failed = 0;
for (const file of files) {
  try {
    luaparse.parse(readFileSync(file, "utf8"), { luaVersion: "5.1", comments: false });
  } catch (e) {
    failed++;
    console.error(`${relative(root, file)}:${e.line ?? "?"}: ${e.message}`);
  }
}
console.log(`${files.length} Lua file(s) checked, ${failed} with syntax errors`);
process.exit(failed ? 1 : 0);

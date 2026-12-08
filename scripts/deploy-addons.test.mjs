// Self-check of scripts/deploy-addons.mjs, in temp folders only: node --test scripts/
import { test } from "node:test";
import assert from "node:assert/strict";
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { deployAll, findAddons, migrateSavedVariables, shouldCopy } from "./deploy-addons.mjs";

function tree(root, files) {
  for (const [path, content] of Object.entries(files)) {
    mkdirSync(dirname(join(root, path)), { recursive: true });
    writeFileSync(join(root, path), content);
  }
}

test("shouldCopy keeps the game's files and skips docs, tests, dot files and dev tooling", () => {
  for (const name of ["SeloStockpile.toc", "core.lua", "ui.xml", "icon.tga", "media", "Locales"]) assert.ok(shouldCopy(name), name);
  for (const name of ["CLAUDE.md", "README.md", ".gitignore", ".luacheckrc", "tests", "spec", "core_spec.lua", "ui.test.lua",
    "package.json", "package-lock.json", "check-syntax.mjs", "node_modules"]) assert.ok(!shouldCopy(name), name);
});

test("findAddons finds each tools folder holding a .toc, named after it", () => {
  const tools = mkdtempSync(join(tmpdir(), "deploy-addons-"));
  tree(tools, { "wow-volume/SeloVolume.toc": "", "stockpile/SeloStockpile_Vanilla.toc": "", "stockpile/SeloStockpile.toc": "", "web-app/index.html": "", "broken/.toc": "" });
  const names = findAddons(tools).map((a) => a.name).sort();
  assert.deepEqual(names, ["SeloStockpile", "SeloVolume"]);
  assert.deepEqual(findAddons(join(tools, "missing")), []);
});

test("deployAll mirrors each addon, filtered, and leaves other addons alone", () => {
  const root = mkdtempSync(join(tmpdir(), "deploy-addons-"));
  const tools = join(root, "tools");
  const target = join(root, "AddOns");
  tree(tools, { "wow-volume/SeloVolume.toc": "toc", "wow-volume/core.lua": "lua", "wow-volume/CLAUDE.md": "",
    "wow-volume/tests/core_spec.lua": "", "wow-volume/node_modules/x/index.js": "", "wow-volume/media/icon.tga": "" });
  tree(target, { "SeloVolume/removed.lua": "old", "OtherAddon/Other.toc": "keep" });

  deployAll(tools, target);
  assert.deepEqual(readdirSync(join(target, "SeloVolume")).sort(), ["SeloVolume.toc", "core.lua", "media"]);
  assert.equal(readFileSync(join(target, "SeloVolume", "core.lua"), "utf8"), "lua");
  assert.equal(readFileSync(join(target, "OtherAddon", "Other.toc"), "utf8"), "keep");
  assert.ok(!existsSync(join(target, "SeloVolume", "removed.lua")));
});

test("deployAll replaces a junction left by an older setup without touching its source", () => {
  const root = mkdtempSync(join(tmpdir(), "deploy-addons-"));
  const tools = join(root, "tools");
  const target = join(root, "AddOns");
  tree(tools, { "wow-volume/SeloVolume.toc": "toc", "wow-volume/CLAUDE.md": "doc" });
  mkdirSync(target);
  symlinkSync(join(tools, "wow-volume"), join(target, "SeloVolume"), "junction");

  deployAll(tools, target);
  assert.deepEqual(readdirSync(join(target, "SeloVolume")), ["SeloVolume.toc"]);
  assert.ok(existsSync(join(tools, "wow-volume", "CLAUDE.md")));
});

test("migrateSavedVariables copies a former name's saved variables to the new name once, never overwriting", () => {
  const game = mkdtempSync(join(tmpdir(), "deploy-addons-"));
  const wtf = join(game, "WTF");
  tree(wtf, {
    "Account/ACC/SavedVariables/WowVolume.lua": "WowVolumeDB = {}",
    "Account/ACC/SavedVariables/WowVolume.lua.bak": "old",
    "Account/ACC/SavedVariables/Stockpile.lua": "StockpileDB = { old = true }",
    "Account/ACC/SavedVariables/SeloStockpile.lua": "StockpileDB = { new = true }",
    "Account/ACC/Realm/Char/SavedVariables/WowVolume.lua": "per character",
  });

  const copied = migrateSavedVariables(wtf, { WowVolume: "SeloVolume", Stockpile: "SeloStockpile" });
  assert.equal(copied.length, 2);
  assert.equal(readFileSync(join(wtf, "Account/ACC/SavedVariables/SeloVolume.lua"), "utf8"), "WowVolumeDB = {}");
  assert.equal(readFileSync(join(wtf, "Account/ACC/Realm/Char/SavedVariables/SeloVolume.lua"), "utf8"), "per character");
  assert.equal(readFileSync(join(wtf, "Account/ACC/SavedVariables/SeloStockpile.lua"), "utf8"), "StockpileDB = { new = true }");
  assert.ok(existsSync(join(wtf, "Account/ACC/SavedVariables/WowVolume.lua")));
  assert.ok(!existsSync(join(wtf, "Account/ACC/SavedVariables/SeloVolume.lua.bak")));
  assert.deepEqual(migrateSavedVariables(wtf, { WowVolume: "SeloVolume" }), []);
  assert.deepEqual(migrateSavedVariables(join(game, "missing"), { WowVolume: "SeloVolume" }), []);
});

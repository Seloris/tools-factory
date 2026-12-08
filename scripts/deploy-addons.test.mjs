// Self-check of scripts/deploy-addons.mjs, in temp folders only: node --test scripts/
import { test } from "node:test";
import assert from "node:assert/strict";
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { deployAll, findAddons, shouldCopy } from "./deploy-addons.mjs";

function tree(root, files) {
  for (const [path, content] of Object.entries(files)) {
    mkdirSync(dirname(join(root, path)), { recursive: true });
    writeFileSync(join(root, path), content);
  }
}

test("shouldCopy keeps the game's files and skips docs, tests, dot files and dev tooling", () => {
  for (const name of ["Stockpile.toc", "core.lua", "ui.xml", "icon.tga", "media", "Locales"]) assert.ok(shouldCopy(name), name);
  for (const name of ["CLAUDE.md", "README.md", ".gitignore", ".luacheckrc", "tests", "spec", "core_spec.lua", "ui.test.lua",
    "package.json", "package-lock.json", "check-syntax.mjs", "node_modules"]) assert.ok(!shouldCopy(name), name);
});

test("findAddons finds each tools folder holding a .toc, named after it", () => {
  const tools = mkdtempSync(join(tmpdir(), "deploy-addons-"));
  tree(tools, { "wow-volume/WowVolume.toc": "", "stockpile/Stockpile_Vanilla.toc": "", "stockpile/Stockpile.toc": "", "web-app/index.html": "", "broken/.toc": "" });
  const names = findAddons(tools).map((a) => a.name).sort();
  assert.deepEqual(names, ["Stockpile", "WowVolume"]);
  assert.deepEqual(findAddons(join(tools, "missing")), []);
});

test("deployAll mirrors each addon, filtered, and leaves other addons alone", () => {
  const root = mkdtempSync(join(tmpdir(), "deploy-addons-"));
  const tools = join(root, "tools");
  const target = join(root, "AddOns");
  tree(tools, { "wow-volume/WowVolume.toc": "toc", "wow-volume/core.lua": "lua", "wow-volume/CLAUDE.md": "",
    "wow-volume/tests/core_spec.lua": "", "wow-volume/node_modules/x/index.js": "", "wow-volume/media/icon.tga": "" });
  tree(target, { "WowVolume/removed.lua": "old", "OtherAddon/Other.toc": "keep" });

  deployAll(tools, target);
  assert.deepEqual(readdirSync(join(target, "WowVolume")).sort(), ["WowVolume.toc", "core.lua", "media"]);
  assert.equal(readFileSync(join(target, "WowVolume", "core.lua"), "utf8"), "lua");
  assert.equal(readFileSync(join(target, "OtherAddon", "Other.toc"), "utf8"), "keep");
  assert.ok(!existsSync(join(target, "WowVolume", "removed.lua")));
});

test("deployAll replaces a junction left by an older setup without touching its source", () => {
  const root = mkdtempSync(join(tmpdir(), "deploy-addons-"));
  const tools = join(root, "tools");
  const target = join(root, "AddOns");
  tree(tools, { "wow-volume/WowVolume.toc": "toc", "wow-volume/CLAUDE.md": "doc" });
  mkdirSync(target);
  symlinkSync(join(tools, "wow-volume"), join(target, "WowVolume"), "junction");

  deployAll(tools, target);
  assert.deepEqual(readdirSync(join(target, "WowVolume")), ["WowVolume.toc"]);
  assert.ok(existsSync(join(tools, "wow-volume", "CLAUDE.md")));
});

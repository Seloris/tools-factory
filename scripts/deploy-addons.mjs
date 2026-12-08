#!/usr/bin/env node
// Deploys every WoW addon of tools/ (a folder holding a .toc file) into the game's AddOns folder, under the .toc's base
// name, as a mirror copy of the files the game needs. Run by the .githooks hooks when main changes (CLAUDE.md, Local
// development); WOW_ADDONS_DIR overrides the target. Exit 1 when an addon cannot be written.
import { cpSync, existsSync, mkdirSync, readdirSync, rmSync } from "node:fs";
import { basename, join } from "node:path";
import { fileURLToPath } from "node:url";

export const DEFAULT_TARGET = "C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns";

const SKIPPED_NAMES = new Set(["node_modules", "package.json", "package-lock.json", "test", "tests", "spec", "specs", "__tests__"]);

// True for a file or folder the game needs: dot files, markdown (CLAUDE.md included), tests, specs and the Node dev
// tooling stay out.
export function shouldCopy(name) {
  return !name.startsWith(".") && !SKIPPED_NAMES.has(name)
    && !/\.(md|mjs|cjs|js)$/i.test(name) && !/[._-](spec|test)\.\w+$/i.test(name);
}

// [{ name, dir }] for each tools/*/ folder holding a .toc file; name is the .toc's base name (the shortest one when
// the folder holds per-flavor .toc files such as Foo.toc and Foo_Vanilla.toc).
export function findAddons(toolsDir) {
  if (!existsSync(toolsDir)) return [];
  return readdirSync(toolsDir, { withFileTypes: true }).filter((d) => d.isDirectory()).flatMap((d) => {
    const dir = join(toolsDir, d.name);
    // A name starting with a dot (".toc", "..toc") would make the target the AddOns folder itself.
    const tocs = readdirSync(dir).filter((f) => /^[^.].*\.toc$/i.test(f)).sort((a, b) => a.length - b.length);
    return tocs.length ? [{ name: tocs[0].slice(0, -4), dir }] : [];
  });
}

// Replaces target/{name} with the addon's filtered files; other folders of target are never touched.
export function deployAddon(addon, target) {
  const dest = join(target, addon.name);
  // A link or junction left by an older setup is removed as a link, never followed into the repository.
  rmSync(dest, { recursive: true, force: true });
  cpSync(addon.dir, dest, { recursive: true, filter: (src) => src === addon.dir || shouldCopy(basename(src)) });
}

export function deployAll(toolsDir, target) {
  mkdirSync(target, { recursive: true });
  const addons = findAddons(toolsDir);
  for (const addon of addons) deployAddon(addon, target);
  return addons;
}

if (import.meta.main) {
  const target = process.env.WOW_ADDONS_DIR || DEFAULT_TARGET;
  const toolsDir = fileURLToPath(new URL("../tools", import.meta.url));
  try {
    const addons = deployAll(toolsDir, target);
    console.log(`deploy-addons: ${addons.map((a) => a.name).join(", ") || "no addon"} -> ${target}`);
  } catch (e) {
    const denied = ["EACCES", "EPERM"].includes(e.code);
    console.error(denied
      ? `deploy-addons: cannot write to ${target} (${e.code}). Give your user write access to that folder (Properties > Security), or set WOW_ADDONS_DIR to a writable AddOns folder.`
      : `deploy-addons: ${e.message}`);
    process.exit(1);
  }
}

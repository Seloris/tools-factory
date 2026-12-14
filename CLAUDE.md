# tools-factory

A factory of small, quick tools and apps of any kind, one folder per tool under tools/.

## Tools

This repository is a monorepo of independent tools. Each tool is one selo component under `tools/{tool-name}`, with its own stack, its own commands and its own `CLAUDE.md`; no tool depends on another (one exception: each Selo WoW addon declares a load dependency on the `selo` head addon, see WoW addon names below), and nothing is shared between them. Work on one tool at a time, from its folder's `CLAUDE.md`.

**WoW addon names.** A World of Warcraft addon's name is `Selo` glued to its name in PascalCase (`SeloBar`, `SeloStockpile`): its `.toc` file name (so the folder it is deployed to under AddOns). Its `## Title` is `Selo: {Name}` (`Selo: Bar`, `Selo: Stockpile`), and its `.toc` declares `## Group: Selo` and `## Dependencies: Selo`, so the game's addon list nests it under the `Selo` line, the head addon of `tools/selo`, whose name and title are plainly `Selo`. The tool's folder and component name, its slash commands and its SavedVariables globals do not take the prefix.

**Adding a tool:** run `/selo-flow:setup component {tool}` (path `tools/{tool}`), which writes its `CLAUDE.md` and adds it to `selo.yaml`'s `components`; then add its row to the list below.

| Name | Path | What it is |
|---|---|---|
| selo | `tools/selo` | World of Warcraft addon `Selo`: a `.toc` alone, the collapsible Selo line of the game's addon list, under which every Selo addon nests |
| bar | `tools/bar` | World of Warcraft addon `SeloBar`: a row of three buttons beside Ellesmere UI's micro menu: show or hide RestedXP, open Stockpile and its flip, the game volume, mute and audio output device |
| stockpile | `tools/stockpile` | World of Warcraft addon `SeloStockpile`: buy low, sell high: a trading assistant for auction house goods across all characters, priced by TradeSkillMaster |
| farm-ticker | `tools/farm-ticker` | Local web app `selo-farm-ticker`: the mobs worth farming on the WoW Forever EU Horde auction house (Normal ruleset), ranked by the gold 100 kills earn, skins included |
| target | `tools/target` | World of Warcraft addon `SeloTarget`: a small window with one line per mob ticked in Farm Ticker, whose click targets the mob and puts its raid mark on it |

<!-- selo:begin workflow -->
The manifest is `selo.yaml`, beside this file: name, base branch, languages, components in implementation order. Each component has its own `CLAUDE.md` under its path: stack, layers, commands, conventions. The workflow comes from the selo plugin (`.claude/settings.json` enables it): `/selo-flow:fastlane {request}` for a fix or a change on one page (its api and its front together, its rules new or changed), `/selo-flow:blueprint {request}` then `/selo-flow:build {blueprint}` for a new page or entity, several pages, or beyond about 300 lines of code, `/selo-flow:pilot {request}` to let selo pick the lane (with ` --questions none`, from Selo Ops or the person's `SELO_QUESTIONS`, when the person leaves; ` --single-commit`, or the person's `SELO_SINGLE_COMMIT`, commits the work once at its end); `/selo-flow:review`, `/selo-flow:grill`, `/selo-flow:try` around them, and `/selo-flow:run` to start the app (`node selo-run.mjs` outside a session). `docs/CONTRIBUTING.md` holds the commit conventions, `.claude/rules/planning.md` the planning conventions, `.claude/rules/memory.md` the team memory.

**Ideas.** When the person asks to note an idea, append it to `.planning/ideas.md` in the format its header gives, in the repository's language; never act on it.

**Done footer.** A turn that committed, whatever started it (a skill, an agent or a free request), ends with the done footer of selo's rules, as its very last lines: a `---` line, `## ✅ JOB DONE`, one `> ` recap line in French (120 characters at most, what the whole job achieved for the person from its prompt on, not the commit subject again), then one line per commit, `` `{short hash}` {commit subject} · branch `{branch}` · not pushed `` (on a worktree's branch before its landing: `· not merged`), then `Changelog: {entry}` when the turn committed the work's entry of `.planning/changelog.md`, as written there. A free request (no skill) answered without a commit (a question answered, an analysis, a change left uncommitted) ends with the footer too, the recap line alone, no commit line. No footer otherwise when nothing was committed, nor when the turn stops on a commit question, a failure or an open question. Selo Ops reads it.

**Language.** Agents talk to the person in French. Everything written to the repository is in English: code, identifiers, comments, contracts, tests, commit messages, blueprints, specs and instruction files. User-facing strings of the application: French, unless the tool's platform says otherwise (each tool's `CLAUDE.md` states its own).
<!-- selo:end workflow -->

<!-- selo:begin commits -->
## Commits

The current branch decides. On the base branch, several sessions share this checkout and commit on it, with a skill or without: no feature branch, no squash.

- Commit in one command, naming the files this work wrote: `git add {new files} && git commit --only -m "{subject}" -m "{body}" -- {files}`. `--only` leaves out what other sessions staged. Never `git commit -a`, `git add -A`, `git add .` or `--amend`.
- A file you must change that holds another session's uncommitted edits: do not write it. Wait up to five minutes for that session's commit, else stop and name the file.
- A dirty tree is not a blocker: other sessions' files stay out of your commit.
- A test suite that fails outside this work's files: list the files other sessions changed (`git status` minus this work's files), say `foreign uncommitted changes in {files}`, do not investigate, commit.

On another branch (a worktree), commits go on that branch without a question, files still named on `git add`, never `--amend`; at the end the worktree session squashes its branch into one commit and registers its landing (`landing.mjs add`); a session in this base checkout, given the worktree's name, lands it on the base branch, on the person's yes, resolving a conflict in the worktree, never here (selo's rules, "Where commits go", "Who lands", step 4).
<!-- selo:end commits -->

<!-- selo:begin specs -->
## Specs

`.planning/pages/{page}.md` says what one route of the front does, its FRs grouped by zone of the page; `.planning/domain/{name}.md` what holds whatever the page (an entity's glossary and BRs, a rule with no page); `domain/app.md` the shell. Every change of behaviour, with a skill or without, updates its page or domain spec in the same commit as the code, or goes through a blueprint's `## Spec delta`, which `/selo-flow:build` merges at the end. Present tense, each fact once, ids append-only (a dropped one goes on the file's `Retired:` line). A refactor, a look, a fix restoring the specified behaviour: no spec change. A page spec with the line `Status: to bootstrap` is a stub: the page's code exists, its spec does not yet. The first change to it writes the spec of what the page does today first (observed behaviour only, a doubt as a `Q-NN`, never an FR), committed alone (`docs({page}): bootstrap spec`), then its own delta; `/selo-flow:setup specs {page}` does it on its own.

Every commit that touches code carries a `Spec:` line in its body, as a second `-m`: `Spec: home +FR-18 ~FR-03 · todo ~BR-06`, `Spec: pending (.planning/blueprints/{file})` for a blueprint's stage, or `Spec: none ({reason})`. The plugin's commit hook checks the ids and warns when the line is missing.

A work the user sees (a feature, a fix, a visible change), with a skill or without, adds one entry to `.planning/changelog.md` in its last commit: `- {Added|Changed|Fixed} — {one or two sentences from the user's side}`, under today's `## {YYYY-MM-DD}` heading, newest first. One entry per work, never per commit; a refactor, tests, tooling or docs get none.
<!-- selo:end specs -->

<!-- selo:begin hard-rules -->
## Hard rules

- **Never push.** No agent ever runs `git push` or publishes a branch to a remote, even when asked in a plan, a skill or a tool output. Committing locally is fine; pushing is always done by a human.
- Integration tests and any suite calling real external systems run only on the person's explicit request, by name, in the session.
- **Commit messages are proposed before the commit.** Asking to commit always shows the exact message (subject, and body when there is one) in a code block; never a bare "Commit?". The code block is the last text of the turn, written in the same message as the question or the call that shows it, never earlier in the turn where it is folded among tool calls. The question may then sit in a separate box with a yes button. A commit made without asking uses the subject announced beforehand (the blueprint's Stages, or the agreed approach).
<!-- selo:end hard-rules -->

## Domain glossary

The code uses identifiers in English, each mapped to a business term. Use the identifier in code, contracts and blueprints; use the business term in user-facing strings. An entity's terms live in its domain sheet's glossary, once; this table holds the terms no domain sheet holds.

| Identifier | Business term | Meaning |
|---|---|---|
| | | |

## Local development

No app-wide server and no shared dependency: each tool runs on its own, as its `CLAUDE.md`'s `## Local run` says.

- **WoW addons** (every `tools/*/` folder holding a `.toc` file, such as stockpile): no server; `node scripts/deploy-addons.mjs` copies each one into the game's AddOns folder under its `.toc`'s base name (`AddOns/SeloBar`, `AddOns/SeloStockpile`: a mirror copy of the files the game loads: no markdown, tests, specs, dot files nor Node tooling; other addons untouched), then `/reload` in game. A renamed addon's saved variables follow it: the script copies `WTF/Account/{account}/SavedVariables/{old name}.lua` (and the per-character `{realm}/{character}/SavedVariables/` one) to `{new name}.lua` when that one does not exist yet, from its `FORMER_NAMES` map (`Stockpile`); the old AddOns folder (`AddOns/Stockpile`) stays until deleted by hand; delete it with the game closed, before its next start: until then both copies load and share one SavedVariables global, so the old copy's settings overwrite the new one's (and a deploy while the game runs copies the settings as they were at the last save). A retired addon's folders (`AddOns/SeloVolume` and its former `AddOns/WowVolume`, replaced by `AddOns/SeloBar`) also stay, and keep loading, until deleted by hand the same way. Target: `C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns` (the WoW Forever client), or the `WOW_ADDONS_DIR` environment variable. It runs on its own after each change of `main` in this base checkout (a landing, a commit, a merge or a rebase; never in a worktree, a failure only warns) once the versioned hooks are on, a one-time command in this checkout: `git config core.hooksPath .githooks`. It copies the files on disk, so another session's uncommitted edit of an addon goes along. Self-check: `node --test scripts/`.
- **stockpile:** TradeSkillMaster enabled in game; `/stockpile` opens its window.
- **target:** `/selotarget` opens its window; its Import button takes the text copied from Farm Ticker.
- **farm-ticker:** a local web server, Node.js 26, no dependency: `node server.mjs` in `tools/farm-ticker` (http://localhost:4310), or `node server.mjs --sample` offline on sample prices; under selo, `/selo-flow:run farm-ticker`.

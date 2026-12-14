# farm-ticker — Local web app `selo-farm-ticker`: which mobs to farm for gold on the WoW Forever EU Horde auction house of the Normal ruleset, skinning included

```component
kind: front
stack: Node.js 26, no dependency (node:http server, vanilla HTML/CSS/JS front as ES modules, node:test)
skin: pro
layers: [data, server, page]
commands:
  build: node --check server.mjs
  test: node --test
  serve: node server.mjs
  demo: node server.mjs --sample
port: 4310
demo_port: 4315
```

## Structure

- `data`: the farm data, read once at start: mobs, their loot and skinning tables, item vendor prices, built offline from open game databases and committed as JSON; the price feed (fetched on the server side, cached, with sample prices as its fallback); the pure profit computation, shared by the board and the mob drawer.
- `server`: `server.mjs`, one `node:http` server on `PORT`: serves `public/` and one JSON endpoint for the page. `--sample` starts it on the committed sample prices, never calling the outside (the demo, the tests).
- `page`: `public/`: one page, `index.html`, its module script and styles; no framework, no build step.

## Conventions

- No npm dependency: Node's built-ins (`node:http`, `fetch`, `node:test`) and the browser's platform. A dependency is a Technical default of a blueprint.
- An outside price source is called from the server only, never from the browser, at most once an hour per house (cached in memory), with a `User-Agent` naming the tool. A key or secret, if a source ever needs one, is read from an environment variable on the server, documented in `.env.example` without a value, never committed nor sent to the browser.
- Without the outside source (down, slow, `--sample`), the app still starts and works on the sample prices, and the page says plainly that the prices are not real.
- Money is computed in copper (integers), shown as gold, silver, copper.
- User-facing strings in French, in one table of the page script; item and mob names as the data source gives them.
- A figure that comes from an estimate (a drop rate, a skinning yield, a sales count) is labelled as one on the page, never shown as a fact.
- This stack has no selo pack: this section is the place to grow its rules; a pack can be made from it later (`C:/WS/webapp-factory/plugins/selo-flow/stacks/README.md`).

## Design

Skin `pro` (dense rows, tabular numbers): its tokens are `public/skin.css`, copied as is from the plugin, never edited; the project's values go in `public/overrides.css`, loaded after it. Styles read the tokens only.

- **Look:** a dark gold ledger, close to farm-ticker.vercel.app's: near-black warm background, cream text, gold accent, monospace text, a small-caps serif for titles, uppercase spaced column headers, hairline rows. It is dark whatever the system's scheme (the tokens of `overrides.css` win over both of the skin's). Nothing is copied or linked from that site: fonts are the system's, no web font, no item icon.
- **Money** shows as amounts followed by a gold, silver or copper dot drawn in CSS; the unit's letter stays in the text for a screen reader or a copy.
- **The board** is a data table, one row per mob, numbers right-aligned in tabular figures; what helps choose a mob is in the row, the drawer keeps what cannot fit. A name wraps, never an ellipsis. Its width is at least `--board-width`: under it the board scrolls in its own frame, from 1280 px its header sticks to the window.

## Testing

- `test`: `node --test` runs every `*.test.mjs` file: the profit computation (formula, sales cap, vendor fallback, skinning on and off), the price feed's parsing and its fallback, and the server's endpoint on `--sample` data. No test calls an outside system.
- `build` is a syntax check of the server entry; the page's modules are covered by the tests that import them and by the browser test.
- No `lint`.

## Data build

`data/farm.json` is committed and rebuilt by hand only: `node scripts/build-data.mjs {dump.sql.gz} {UiMap.csv} {UiMapAssignment.csv} {Map.csv} {FactionTemplate.csv}`, from `Full_DB/ClassicDB_1_12_1_z2815.sql.gz` of cmangos/classic-db (GPL v3) and the WoW Classic Era client's UiMap, UiMapAssignment, Map and FactionTemplate tables as CSV (wago.tools, `?product=wow_classic_era`). Download them into an empty folder outside the repository; they are parsed, never run, never committed. `serve`, `demo` and the tests never run the build.

## Local run

From `tools/farm-ticker`: `node server.mjs` (port from `PORT`, default 4310), then http://localhost:4310. Needs Node.js 26 and nothing else; prices are fetched live on the server side. `node server.mjs --sample` (the demo, port 4315 under selo) runs on the committed sample prices, offline.

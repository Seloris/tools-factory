# Farm ticker: the mobs worth farming on the EU Horde Normal auction house, skins included

Pages: `farm-board` (new, `Route: /`) · Domain: `farm-profit` (new) · Components: `farm-ticker` (new, `tools/farm-ticker`) · Ticket #32

## Reference (farm-ticker.vercel.app, studied 2026-12-14; builders need not reopen it)
- What it is: a static site for WoW Forever (launched 2026-11-04, 1.12-era content), tabs « Mobs to farm » and « Items to farm », a region / ruleset / faction (Horde, Alliance, Blackwater) / language switch. Data: static JSON it builds itself from Blizzard's auction API every hour (prices, sales counted by comparing hourly snapshots) plus CMaNGOS 1.12 loot tables; no polling, data fetched once at load; status bar flags data older than 2 h. Its JSON is its own derived dataset: not used.
- `?mf=normal` is its mob filter (Non-elite only, Open world dropped), not the ruleset: the studied page showed EU PvP* Horde. Its numbers (Black Slayer 91g) are that house's, not ours.
- Mobs board as studied: 1,573 mobs; columns #, Mob (name, zone · level range), Gold / 100 kills, From AH sales %, Best drops on your AH (top 3 by value, drop %), Spawns; 100 rows then « Show more (N left) »; sort on Mob, Gold, AH %, Spawns; chips Where (Open world, Dungeons), Mob (Non-elite), Level (55+, 45–54, under 45), any-of within a group, all-of across; search on mob, zone or a valued drop, `/` to focus; drawer per mob: « What 100 kills give » (item, drop, units, sells/day, earns or « vendor »), coin row, Wowhead link; state in the URL.
- Its loot excludes skinning (Black Slayer: Thick Leather 100 % on skinning, absent from its drops): skins are purely added here.
- Kept: the board, chips (default Non-elite only, as the studied URL), search, sort, show more, drawer, URL state, the formula (`farm-profit`). Dropped: Items tab, region / faction / ruleset / language switches, item drawer, item icons, price sparklines, its dark-gold look (skin `pro`). Different: sales per day are Umbral Market's TradeSkillMaster estimate, not an hourly diff.

## Spec delta
- farm-board + FR-01 — The header names the house, fixed, « EU · Horde · Normal* » (the asterisk explained: ruleset inferred), the time of the prices and their age, and a visible link « Data by Umbral Market » to umbralmarket.com/forever, so that the source's terms are met.
- farm-board + FR-02 — When the prices are sample ones (source unreachable or demo), a banner above the board says « Prix d'exemple : ce ne sont pas les vrais prix de l'hôtel des ventes », and prices older than 2 hours are marked « données anciennes ».
- farm-board + FR-03 — Filter chips: « Monde ouvert », « Donjons » (where), « Non-élite » (mob), « Niveau 55+ », « Niveau 45–54 », « Sous le niveau 45 »; a mob passes when it matches any chip of each group used; « Non-élite » alone is on at start; « + Ajouter un filtre » adds one, ✕ removes one.
- farm-board + FR-04 — The search box filters on the mob's name, its zone, or the name of a drop worth more than zero, ignoring case and accents; `/` puts the focus in it.
- farm-board + FR-05 — A « Dépeçage » switch, on at start, adds or removes the skins of every skinnable mob in every figure of the board and the drawer.
- farm-board + FR-06 — Above the board one sentence gives the number of mobs listed and the column and direction they are sorted on, what « Or / 100 kills » counts (`farm-profit` BR-02), and that drop rates and skin yields are estimates from the 1.12 loot tables.
- farm-board + FR-07 — The board's columns: rank, « Monstre » (name, zone · level range), « Or / 100 kills », « Part HV » (`farm-profit` BR-05), « Dépeçage » (the skins' gold per 100 kills, « — » when the mob is not skinnable or the switch is off), « Meilleurs drops » (the three items earning most, with their drop rate, skins marked), « Spawns ».
- farm-board + FR-08 — A click on the header of « Monstre », « Or / 100 kills », « Part HV », « Dépeçage » or « Spawns » sorts on it, « Monstre » ascending first, the others descending first, a second click reversing; the board starts on « Or / 100 kills » descending.
- farm-board + FR-09 — The board shows 100 rows, then « Afficher plus (N restants) » adds 100.
- farm-board + FR-10 — A click on a mob opens a drawer: name, zone, levels, elite or not, spawns, gold per 100 kills and AH share, then « Ce que donnent 100 kills »: loot and skins in two groups, each line its item, drop rate (marked estimate), units, sales per day (marked estimate), and earnings, tagged « vendeur » when no unit goes to the auction house; a coin and vendor-value line; a Wowhead link for the mob; ✕ or Escape closes it.
- farm-board + FR-11 — The chips, the search, the switch and the open mob are kept in the URL, so a reload or a shared link shows the same board.
- farm-board + Non-goal: « Items to farm, another region, faction or ruleset, a language switch, kills per hour or gold per hour. »
- farm-profit + BR-01 — A mob is listed when it is a common mob of the 1.12 tables; bosses, rare spawns, raid mobs, town NPCs, guards and members of the Alliance or the Horde, and spawns of world events only are left out.
- farm-profit + BR-02 — A mob's gold per 100 kills is its average coin plus the vendor value of its gear and junk per kill, × 100, plus, for each other item (trade goods, reagents, consumables), its earnings for its expected units per kill × 100; a drop rarer than 0.05 units per 100 kills (gear and junk: 0.5) counts at its vendor value only, a rare skin only with skinning on.
- farm-profit + BR-03 — An item's earnings: when it has a market price and sells 5 or more a day, min(units, sold per day) × price × 0.95 (the auction cut) plus the remaining units at vendor price; otherwise all units at vendor price.
- farm-profit + BR-04 — Skinning on, a skinnable mob's skins join its items, one skinning per kill; an item that comes from both loot and skins sums its units before the cap of BR-03; the skins' share is the earnings of the skin units; an item from both shares its earnings between them by units.
- farm-profit + BR-05 — The AH share is the auction earnings over the gold per 100 kills, coin included, as a rounded percentage, « — » when the total is zero.
- farm-profit + BR-06 — The market price is the average of the cheapest 15 % of units listed; prices are read at most once an hour.

## Business decisions
- Skinning → a switch, on by default; the skins' share shows apart from the loot's (dev agent, person away).
- Strings → French; item and mob names as the data source gives them, in English (dev agent).
- Prices → Umbral Market's free public API for WoW Forever, no key, no account (found by research); not the reference's backend; were a keyed source ever used, its key is server-side from an environment variable, documented without value (dev agent).
- Anything not sourced → shown as an estimate, never as a fact; no kill rate invented (the reference has none) (dev agent).
- Scope → local only, no deployment, no outside account (dev agent).

### Decided during build
- Skins share of an item that drops from both loot and skins → its earnings split by units, skins' units over all units (BR-04 gives no split; proportional keeps loot + skins = total).
- Drawer line earnings → the amount always, with a « vendeur » tag when no unit goes to the auction house (FR-10 « earnings or vendeur » read as both, so the vendor value stays visible).
- « Dépeçage » column → sortable too, descending first, like the other figures; # and « Meilleurs drops » not sortable (FR-08 named no column list).
- Intro sentence (FR-06) → names the active sort column and direction, then what « Or / 100 kills » counts (it said « classés par or » whatever the sort).
- Best drops (FR-07) → an item from both loot and skins is one drop, its earnings summed, marked as a skin.
- Guards and faction members → left out (BR-01): ExtraFlags guard or StaticFlags1 no-XP (Stonard Grunt, Booty Bay Bruiser), or a faction template of or friendly to the Alliance or the Horde (Hammerfall Grunt: a Horde player cannot attack it); FactionTemplate CSV from the same client tables.

## Technical defaults
- House → EU (the person's region), set B `normal`, Horde: house 114 at Umbral (`/api/forever/v1/items?region=eu&set=B&faction=horde`: `mkt`, `minp` copper per unit, `sold_per_day`, `ts`); both sources say the ruleset label is inferred. BR-06 checked against Umbral's API doc (developers page, read 2026-12-14): `mkt` = market value, average of the cheapest 15 % of units, copper per unit; times are unix seconds (UTC).
- Fetch → server side only, cached one hour in memory, `User-Agent` naming the tool; on failure the last good prices, else the sample ones (FR-02).
- Sample prices → synthetic, derived from vendor prices, committed: never a copy of Umbral's feed (its terms forbid republishing); the demo and every test use them.
- Loot, skins, coin, vendor prices, levels, rank, spawns → CMaNGOS classic-db (GPL v3) creature, creature_template, creature/reference/skinning loot and item tables; expected units = chance × average count, grouped and reference loot expanded, quest-only drops out.
- Zone → risk: CMaNGOS stores map and coordinates, not zones; take each NPC's zone from an open NPC database that has it (Questie's: no longer under `Database/Classic` on its master branch, checked 2026-12-14; find where it moved), else the continent or instance name; flagged as a shortcut.
- Data build → one offline script turns the dump (`Full_DB/ClassicDB_1_12_1_z2815.sql.gz` of cmangos/classic-db, 13 MB, checked 2026-12-14; downloaded by hand, never committed) into compact committed JSON; never run by `serve`, `demo` or tests. If the dumps cannot be fetched in the build session: ship the script, a small committed sample of mobs marked sample, and say so.
- Items new in Forever → absent from the 1.12 tables: not shown (said in the intro, as the reference does).
- Split → pure profit module shared by the server tests and the page (the switch recomputes in the browser); one JSON endpoint gives mobs, items and prices; no framework, no dependency.

### Decided during build
- Zone source → not Questie: its NPC data left the repository on 2026-09-01 (« Remove provider-owned entity data »), so not reused from history; zone = the WoW Classic Era client's UiMapAssignment boxes (wago.tools CSV) for the spawn point, boxes fitting the mob's level first (hand table of 1.12 zone levels, the client's are 0), then the most central; instance maps by name; shortcut, in technical-debt.md.
- Dump fetched → yes, in this session (13 MB, cmangos/classic-db master), so real data shipped: 2,440 mobs, 1,197 items, `data/farm.json` 1.4 MB.
- Spawns → `creature` rows plus `creature_spawn_entry` and creature spawn groups (Black Slayer spawns only through one); spawns of a group under a world state count as world-event spawns (BR-01), as do positive `game_event_creature` ones.
- Bosses → the encounter table's kill credits plus any elite with a single spawn (the table misses most dungeon bosses); shortcut, in technical-debt.md.
- Rare drops → per mob, drops under 0.0005 units per kill (gear and junk under 0.005) folded into one vendor value per kill (`g`, shown on the drawer's coin line) to keep the JSON small (19 MB → 1.4 MB), rare skins apart (`gs`, counted only with skinning on; none in today's data); in BR-02; shortcut, in technical-debt.md.
- Gear and junk (BR-02) → item class weapon or armour, or poor quality; their market price is ignored.
- Sample prices → computed at load from vendor prices, deterministic per item id (no committed price file to keep in step with the data).
- Price fetch → strictly one attempt per hour, a failed one included (the source's terms); only our items' prices go to the browser; 15 s timeout; plain rows only (variants ignored).
- Tests → under `test/`, not `public/`, so the server never serves them.

## Stages
1. farm-ticker — `feat(farm-ticker): farm-ticker — mobs to farm on the EU Horde Normal auction house, skins included`

## Tests
- farm-ticker: profit (BR-02 to BR-05: AH vs vendor at sold 4 and 5, cap, cut, coin only, zero total, item in loot and skins summed before the cap, switch off), exclusions (BR-01), price parsing (Umbral fields, missing item, failure to last good, to sample), endpoint on `--sample`, URL state round trip.
- browser: demo at 1280 and 390 px: board, sample banner, chips add and remove, search, sort both ways, show more, switch on and off changes « Dépeçage » and totals, drawer and Escape, reload keeps state, Umbral link present.

## Progress
- [x] Stage 1 — farm-ticker
- [x] Review
- [x] Browser test
- [x] Spec merged

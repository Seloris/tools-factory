// Offline data build: turns the CMaNGOS classic-db dump and the game client's map tables into data/farm.json.
// Usage: node scripts/build-data.mjs {ClassicDB.sql.gz} {UiMap.csv} {UiMapAssignment.csv} {Map.csv} {FactionTemplate.csv}
// The inputs are downloaded by hand (see the component's CLAUDE.md); they are parsed as data, never executed.
import { createReadStream, readFileSync, writeFileSync } from 'node:fs';
import { createGunzip } from 'node:zlib';
import { createInterface } from 'node:readline';

const TABLES = ['creature', 'creature_template', 'creature_loot_template', 'reference_loot_template',
  'skinning_loot_template', 'item_template', 'creature_spawn_entry', 'game_event_creature', 'instance_encounters',
  'spawn_group', 'spawn_group_entry', 'spawn_group_spawn'];
const EXCLUDED_TYPES = new Set([8, 11, 12, 13]); // critter, totem, non-combat pet, gas cloud
const CITIES = new Set(['Stormwind City', 'Orgrimmar', 'Ironforge', 'Thunder Bluff', 'Darnassus', 'Undercity',
  'Horde PVP Barracks', 'Alliance PVP Barracks']);
const NON_ATTACKABLE = 0x2 | 0x2000000; // UNIT_FLAG_NON_ATTACKABLE | UNIT_FLAG_NOT_SELECTABLE
const GUARD = 0x400, NO_XP = 0x2; // ExtraFlags guard; StaticFlags1 no-XP (town guards and their kin)
const ALLIANCE = 0x2, HORDE = 0x4; // FactionTemplate groups
const SKINNABLE = 0x1, HERB_OR_MINE = 0x100 | 0x200; // CreatureTypeFlags

// One `(…),(…)` VALUES list of a mysqldump INSERT into arrays of numbers, strings and nulls.
export function parseSqlValues(text) {
  const rows = [];
  let row = null, i = 0;
  while (i < text.length) {
    const ch = text[i];
    if (ch === '(' && !row) { row = []; i++; continue; }
    if (ch === ')' && row) { rows.push(row); row = null; i++; continue; }
    if (!row || ch === ',' || ch === ' ') { i++; continue; }
    if (ch === "'") {
      let s = '';
      i++;
      while (text[i] !== "'") {
        if (text[i] === '\\') { i++; s += { n: '\n', r: '\r', t: '\t', 0: '\0' }[text[i]] ?? text[i]; } else s += text[i];
        i++;
      }
      row.push(s);
      i++;
      continue;
    }
    let j = i;
    while (j < text.length && text[j] !== ',' && text[j] !== ')') j++;
    const raw = text.slice(i, j);
    row.push(raw === 'NULL' ? null : Number(raw));
    i = j;
  }
  return rows;
}

// Expected units and chance per kill of each item a loot entry gives, groups and references expanded, quest drops out.
// rows: Map(entry -> [{ item, chance, group, minOrRef, max }]); refs: the same for reference_loot_template.
export function expectedLoot(rows, refs, entry, out = new Map(), factor = 1, depth = 0) {
  const add = (r, p) => {
    if (r.minOrRef < 0) {
      if (depth < 6) expectedLoot(refs, refs, -r.minOrRef, out, factor * p * r.max, depth + 1);
      return;
    }
    const q = Math.min(1, factor * p);
    const acc = out.get(r.item) ?? { chance: 0, units: 0 };
    acc.chance = 1 - (1 - acc.chance) * (1 - q);
    acc.units += factor * p * (r.minOrRef + r.max) / 2;
    out.set(r.item, acc);
  };
  const groups = new Map();
  for (const r of rows.get(entry) ?? []) {
    if (r.chance < 0) continue;
    if (r.group === 0) add(r, r.chance / 100);
    else groups.set(r.group, [...(groups.get(r.group) ?? []), r]);
  }
  for (const members of groups.values()) {
    const explicit = members.filter((r) => r.chance > 0);
    const equal = members.filter((r) => r.chance === 0);
    const left = Math.max(0, 100 - explicit.reduce((sum, r) => sum + r.chance, 0));
    for (const r of explicit) add(r, r.chance / 100);
    for (const r of equal) add(r, left / equal.length / 100);
  }
  return out;
}

// farm-profit BR-01: a common mob of the 1.12 tables (ctx: the mob's spawns, place and loot, its boss mark).
export function isListed(t, ctx) {
  return (t.Rank === 0 || t.Rank === 1)
    && t.NpcFlags === 0 && !t.Civilian && !(t.UnitFlags & NON_ATTACKABLE)
    && !(t.ExtraFlags & GUARD) && !(t.StaticFlags1 & NO_XP)
    && !EXCLUDED_TYPES.has(t.CreatureType)
    && !ctx.boss && !ctx.factionMember && ctx.spawns > 0 && !ctx.raidOrPvp && !CITIES.has(ctx.zone)
    && (ctx.coin > 0 || ctx.hasLoot);
}

export function isSkinnable(t) {
  return Boolean(t.SkinningLootId && (t.CreatureTypeFlags & SKINNABLE) && !(t.CreatureTypeFlags & HERB_OR_MINE));
}

// The 1.12 zones' level ranges (the client's UiMap rows leave them at 0), to tell overlapping map boxes apart.
const ZONE_LEVELS = {
  'Durotar': [1, 10], 'Mulgore': [1, 10], 'Teldrassil': [1, 10], 'Elwynn Forest': [1, 10], 'Dun Morogh': [1, 10], 'Tirisfal Glades': [1, 10],
  'The Barrens': [10, 25], 'Darkshore': [10, 20], 'Westfall': [10, 20], 'Loch Modan': [10, 20], 'Silverpine Forest': [10, 20],
  'Redridge Mountains': [15, 25], 'Stonetalon Mountains': [15, 27], 'Ashenvale': [18, 30], 'Duskwood': [18, 30], 'Wetlands': [20, 30],
  'Hillsbrad Foothills': [20, 30], 'Thousand Needles': [25, 35], 'Alterac Mountains': [30, 40], 'Arathi Highlands': [30, 40],
  'Desolace': [30, 40], 'Stranglethorn Vale': [30, 45], 'Dustwallow Marsh': [35, 45], 'Badlands': [35, 45], 'Swamp of Sorrows': [35, 45],
  'Feralas': [40, 50], 'Tanaris': [40, 50], 'The Hinterlands': [40, 50], 'Searing Gorge': [43, 50], 'Azshara': [45, 55],
  'Blasted Lands': [45, 55], "Un'Goro Crater": [48, 55], 'Felwood': [48, 55], 'Burning Steppes': [50, 58],
  'Western Plaguelands': [51, 58], 'Eastern Plaguelands': [53, 60], 'Winterspring': [53, 60], 'Silithus': [55, 60],
  'Deadwind Pass': [55, 60], 'Moonglade': [55, 60],
};

// The zone of a spawn: of the client's map boxes holding the point (they overlap, each map image has margins),
// those whose level range fits the mob first, then the one the point sits most central in.
// boxes: [{ map, name, minX, minY, maxX, maxY }].
// shortcut: boxes, not the zones' real outlines, so a mob near a border may get the neighbour zone; upgrade with an area-id source.
export function zoneAt(boxes, map, x, y, level) {
  let best = null, bestScore = Infinity;
  for (const b of boxes) {
    if (b.map !== map || x < b.minX || x > b.maxX || y < b.minY || y > b.maxY) continue;
    const [min, max] = ZONE_LEVELS[b.name] ?? [1, 60];
    const fits = level >= min - 2 && level <= max + 2;
    const edge = Math.max(Math.abs(x - (b.minX + b.maxX) / 2) / (b.maxX - b.minX), Math.abs(y - (b.minY + b.maxY) / 2) / (b.maxY - b.minY));
    const score = (fits ? 0 : 1) + edge;
    if (score < bestScore) { best = b.name; bestScore = score; }
  }
  return best;
}

export function parseCsv(text) {
  const rows = [];
  let row = [], field = '', quoted = false;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (quoted) {
      if (ch === '"' && text[i + 1] === '"') { field += '"'; i++; } else if (ch === '"') quoted = false; else field += ch;
    } else if (ch === '"') quoted = true;
    else if (ch === ',') { row.push(field); field = ''; } else if (ch === '\n') { row.push(field); rows.push(row); row = []; field = ''; } else if (ch !== '\r') field += ch;
  }
  if (field || row.length) { row.push(field); rows.push(row); }
  const [head, ...body] = rows;
  return body.map((r) => Object.fromEntries(head.map((h, k) => [h, r[k]])));
}

async function readDump(path) {
  const tables = Object.fromEntries(TABLES.map((t) => [t, []]));
  let table = null, columns = [];
  const lines = createInterface({ input: createReadStream(path).pipe(createGunzip()), crlfDelay: Infinity });
  for await (const line of lines) {
    const create = /^CREATE TABLE `(\w+)`/.exec(line);
    if (create) { table = create[1]; columns = []; continue; }
    const column = /^ {2}`(\w+)` /.exec(line);
    if (column && table) { columns.push(column[1]); continue; }
    const insert = /^INSERT INTO `(\w+)` VALUES /.exec(line);
    if (insert && tables[insert[1]]) {
      const names = columns;
      for (const values of parseSqlValues(line.slice(insert[0].length))) {
        tables[insert[1]].push(Object.fromEntries(names.map((n, k) => [n, values[k]])));
      }
    }
  }
  return tables;
}

// shortcut: condition_id is ignored, so a drop needing a held item (the E'ko) counts for everyone; read it when such a drop misleads the ranking.
const lootRows = (list) => {
  const map = new Map();
  for (const r of list) {
    const row = { item: r.item, chance: r.ChanceOrQuestChance, group: r.groupid, minOrRef: r.mincountOrRef, max: r.maxcount };
    map.set(r.entry, [...(map.get(r.entry) ?? []), row]);
  }
  return map;
};

const round = (n, d) => Math.round(n * 10 ** d) / 10 ** d;

// Keeps the drops that matter one by one (and registers them in items); the rare rest (mostly world drops) only adds its
// vendor value per kill to `rare`. expected: Map(id -> { chance, units }); templates: Map(id -> item_template row).
// shortcut: a rare trade good or recipe (< 0.05 per 100 kills) counts at vendor price, not its AH price.
export function pack(expected, templates, items) {
  const kept = [];
  let rare = 0;
  for (const [id, e] of expected) {
    const it = templates.get(id);
    if (!it || e.units <= 0) continue;
    if (it.class === 12 && (it.bonding === 1 || it.bonding === 4)) continue; // soulbound on pickup or quest-bound: never sold
    const vendorOnly = it.class === 2 || it.class === 4 || it.Quality === 0;
    if (e.units < (vendorOnly ? 0.005 : 0.0005)) { rare += e.units * it.SellPrice; continue; }
    items[id] = [it.name, it.SellPrice, vendorOnly ? 1 : 0, ...(it.class === 12 ? [1] : [])]; // the 4th: a quest item
    kept.push([id, round(e.chance, 4), round(e.units, 4)]);
  }
  return { kept, rare };
}

// farm-profit BR-07: entry -> { spawns, points, zones: Map(name -> count), instanceType }. A point shared by n mobs is
// 1/n spawn of each in `spawns` (rounded, at least 1); `points` and `zones` count it whole for each.
export function spawnPlaces(creatures, entriesOf, placeOf) {
  const places = new Map();
  for (const c of creatures) {
    const entries = entriesOf(c);
    for (const entry of entries) {
      const { zone, instanceType } = placeOf(c, entry);
      const p = places.get(entry) ?? { spawns: 0, points: 0, zones: new Map(), instanceType };
      p.spawns += 1 / entries.length;
      p.points++;
      p.zones.set(zone, (p.zones.get(zone) ?? 0) + 1);
      places.set(entry, p);
    }
  }
  for (const p of places.values()) p.spawns = Math.max(1, Math.round(round(p.spawns, 6))); // the inner round: float sums of 1/n
  return places;
}

async function main([dumpPath, uiMapPath, assignPath, mapPath, factionPath]) {
  if (!factionPath) throw new Error('usage: node scripts/build-data.mjs {dump.sql.gz} {UiMap.csv} {UiMapAssignment.csv} {Map.csv} {FactionTemplate.csv}');
  // A faction template of the Alliance or the Horde, or friendly to one (town guards, outposts): not a mob to farm.
  const sideFactions = new Set(parseCsv(readFileSync(factionPath, 'utf8'))
    .filter((f) => (Number(f.FactionGroup) | Number(f.FriendGroup)) & (ALLIANCE | HORDE)).map((f) => Number(f.ID)));
  const uiMaps = new Map(parseCsv(readFileSync(uiMapPath, 'utf8')).map((m) => [m.ID, m]));
  const boxes = parseCsv(readFileSync(assignPath, 'utf8'))
    .filter((a) => uiMaps.get(a.UiMapID)?.Type === '3')
    .map((a) => ({ map: Number(a.MapID), name: uiMaps.get(a.UiMapID).Name_lang,
      minX: Number(a.Region_0), minY: Number(a.Region_1), maxX: Number(a.Region_3), maxY: Number(a.Region_4) }));
  const maps = new Map(parseCsv(readFileSync(mapPath, 'utf8')).map((m) => [Number(m.ID), m]));

  const db = await readDump(dumpPath);
  const loot = lootRows(db.creature_loot_template);
  const refs = lootRows(db.reference_loot_template);
  const skins = lootRows(db.skinning_loot_template);
  const itemTemplates = new Map(db.item_template.map((i) => [i.entry, i]));
  const bosses = new Set(db.instance_encounters.filter((e) => e.creditType === 0).map((e) => e.creditEntry));
  const eventGuids = new Set(db.game_event_creature.filter((e) => e.event > 0).map((e) => e.guid));
  const spawnEntries = new Map();
  for (const s of db.creature_spawn_entry) spawnEntries.set(s.guid, [...(spawnEntries.get(s.guid) ?? []), s.entry]);
  // A spawn without an entry may take one of its creature spawn group's entries.
  const creatureGroups = new Set(db.spawn_group.filter((g) => g.Type === 0).map((g) => g.Id));
  const groupEntries = new Map();
  for (const e of db.spawn_group_entry) if (creatureGroups.has(e.Id)) groupEntries.set(e.Id, [...(groupEntries.get(e.Id) ?? []), e.Entry]);
  // A group spawned only under a world state belongs to a world event (the Qiraji war, the Scourge invasion).
  const eventGroups = new Set(db.spawn_group.filter((g) => g.WorldState || g.WorldStateExpression).map((g) => g.Id));
  for (const s of db.spawn_group_spawn) {
    if (eventGroups.has(s.Id)) eventGuids.add(s.Guid);
    if (!creatureGroups.has(s.Id) || spawnEntries.has(s.Guid)) continue;
    spawnEntries.set(s.Guid, groupEntries.get(s.Id) ?? []);
  }

  const templates = new Map(db.creature_template.map((t) => [t.Entry, t]));
  const places = spawnPlaces(db.creature.filter((c) => !eventGuids.has(c.guid)), (c) => (c.id ? [c.id] : spawnEntries.get(c.guid) ?? []), (c, entry) => {
    const t = templates.get(entry);
    const info = maps.get(c.map);
    const zone = (c.map === 0 || c.map === 1) && t
      ? zoneAt(boxes, c.map, c.position_x, c.position_y, (t.MinLevel + t.MaxLevel) / 2) ?? info?.MapName_lang
      : info?.MapName_lang;
    return { zone, instanceType: Number(info?.InstanceType ?? 0) };
  });

  const items = {};

  const mobs = [];
  for (const t of db.creature_template) {
    const place = places.get(t.Entry);
    if (!place) continue;
    const zone = [...place.zones].sort((a, b) => b[1] - a[1])[0][0] ?? '?';
    const coin = Math.round((t.MinLootGold + t.MaxLootGold) / 2);
    const lootList = t.LootId ? [...expectedLoot(loot, refs, t.LootId)] : [];
    // shortcut: an elite with a single spawn point is taken for a boss (the encounter table misses many); a lone elite trash mob goes too.
    const ctx = { boss: bosses.has(t.Entry) || (t.Rank === 1 && place.points === 1), factionMember: sideFactions.has(t.Faction), spawns: place.spawns, raidOrPvp: place.instanceType >= 2, zone, coin, hasLoot: lootList.length > 0 };
    if (!isListed(t, ctx)) continue;
    const mob = { id: t.Entry, n: t.Name, z: zone, l: [t.MinLevel, t.MaxLevel], e: t.Rank === 1 ? 1 : 0,
      d: place.instanceType === 1 ? 1 : 0, s: place.spawns, c: coin };
    const looted = pack(new Map(lootList), itemTemplates, items);
    mob.loot = looted.kept;
    mob.g = round(looted.rare, 2);
    if (isSkinnable(t)) {
      const skin = pack(expectedLoot(skins, refs, t.SkinningLootId), itemTemplates, items);
      mob.skin = skin.kept;
      if (skin.rare) mob.gs = round(skin.rare, 2); // counted only with skinning on
    }
    mobs.push(mob);
  }
  const out = new URL('../data/farm.json', import.meta.url);
  writeFileSync(out, JSON.stringify({ source: 'cmangos/classic-db (GPL v3), zones from the game client map tables', mobs, items }));
  console.log(`${mobs.length} mobs, ${Object.keys(items).length} items -> data/farm.json`);
}

if (import.meta.main) await main(process.argv.slice(2));

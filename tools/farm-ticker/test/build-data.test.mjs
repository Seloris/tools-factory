import { test } from 'node:test';
import assert from 'node:assert/strict';
import { parseSqlValues, expectedLoot, isListed, isSkinnable, zoneAt, parseCsv, pack } from '../scripts/build-data.mjs';

test('rare drops: under 0.0005 units per kill (gear and junk 0.005) folded into one vendor value', () => {
  const templates = new Map([
    [1, { name: 'Linen', class: 7, Quality: 1, SellPrice: 10 }],
    [2, { name: 'Recipe', class: 9, Quality: 2, SellPrice: 100 }],
    [3, { name: 'Sword', class: 2, Quality: 2, SellPrice: 1000 }],
    [4, { name: 'Junk', class: 15, Quality: 0, SellPrice: 50 }],
    [5, { name: 'Quest', class: 12, Quality: 1, SellPrice: 7 }],
  ]);
  const expected = new Map([
    [1, { chance: 0.0005, units: 0.0005 }], // at the threshold: kept
    [2, { chance: 0.0004, units: 0.0004 }], // under: folded, 0.04
    [3, { chance: 0.0049, units: 0.0049 }], // gear under 0.005: folded, 4.9
    [4, { chance: 0.005, units: 0.005 }], // junk at 0.005: kept
    [5, { chance: 1, units: 1 }], // quest item: out
  ]);
  const items = {};
  const { kept, rare } = pack(expected, templates, items);
  assert.deepEqual(kept.map(([id]) => id), [1, 4]);
  assert.ok(Math.abs(rare - (0.0004 * 100 + 0.0049 * 1000)) < 1e-9);
  assert.deepEqual(items, { 1: ['Linen', 10, 0], 4: ['Junk', 50, 1] });
});

test('dump values: numbers, escaped strings, NULL', () => {
  assert.deepEqual(parseSqlValues("(1,'Gor\\'s, Axe',NULL,-2.5),(2,'a\\\\b',0,1)"), [[1, "Gor's, Axe", null, -2.5], [2, 'a\\b', 0, 1]]);
});

const row = (item, chance, group = 0, minOrRef = 1, max = 1) => ({ item, chance, group, minOrRef, max });

test('loot: independent chances, average count, quest drops out', () => {
  const rows = new Map([[1, [row(10, 50, 0, 1, 3), row(11, -100)]]]);
  const out = expectedLoot(rows, new Map(), 1);
  assert.deepEqual(out.get(10), { chance: 0.5, units: 1 });
  assert.equal(out.has(11), false);
});

test('loot: a group shares what its explicit chances leave equally', () => {
  const rows = new Map([[1, [row(10, 40, 1), row(11, 0, 1), row(12, 0, 1)]]]);
  const out = expectedLoot(rows, new Map(), 1);
  assert.equal(out.get(10).units, 0.4);
  assert.equal(out.get(11).units, 0.3);
  assert.equal(out.get(12).units, 0.3);
});

test('loot: a reference rolls maxcount times at its chance', () => {
  const rows = new Map([[1, [row(500, 10, 0, -500, 2)]]]);
  const refs = new Map([[500, [row(20, 0, 1), row(21, 0, 1)]]]);
  const out = expectedLoot(rows, refs, 1);
  assert.ok(Math.abs(out.get(20).units - 0.1) < 1e-9);
  assert.ok(Math.abs(out.get(21).units - 0.1) < 1e-9);
});

const common = { Rank: 0, NpcFlags: 0, Civilian: 0, UnitFlags: 0, CreatureType: 1, ExtraFlags: 0, StaticFlags1: 0 };
const place = { boss: false, spawns: 3, raidOrPvp: false, zone: 'Durotar', coin: 10, hasLoot: true };

test('BR-01: a common mob is listed', () => {
  assert.equal(isListed(common, place), true);
  assert.equal(isListed({ ...common, Rank: 1 }, place), true);
});

test('BR-01: bosses, rares, raids, town NPCs and event-only spawns are left out', () => {
  for (const Rank of [2, 3, 4]) assert.equal(isListed({ ...common, Rank }, place), false);
  assert.equal(isListed(common, { ...place, boss: true }), false);
  assert.equal(isListed(common, { ...place, raidOrPvp: true }), false);
  assert.equal(isListed(common, { ...place, factionMember: true }), false); // Hammerfall Grunt
  assert.equal(isListed({ ...common, NpcFlags: 128 }, place), false);
  assert.equal(isListed({ ...common, Civilian: 1 }, place), false);
  assert.equal(isListed({ ...common, ExtraFlags: 0x400 }, place), false); // Booty Bay Bruiser
  assert.equal(isListed({ ...common, StaticFlags1: 0x2 }, place), false); // Stonard Grunt
  assert.equal(isListed({ ...common, UnitFlags: 0x2000000 }, place), false);
  assert.equal(isListed({ ...common, CreatureType: 8 }, place), false);
  assert.equal(isListed(common, { ...place, zone: 'Orgrimmar' }), false);
  assert.equal(isListed(common, { ...place, spawns: 0 }), false);
  assert.equal(isListed(common, { ...place, coin: 0, hasLoot: false }), false);
});

test('skinnable: the skinning flag, not herbalism or mining', () => {
  assert.equal(isSkinnable({ SkinningLootId: 5, CreatureTypeFlags: 1 }), true);
  assert.equal(isSkinnable({ SkinningLootId: 5, CreatureTypeFlags: 0x101 }), false);
  assert.equal(isSkinnable({ SkinningLootId: 0, CreatureTypeFlags: 1 }), false);
});

test('zone: the box whose levels fit, then the most central one', () => {
  const boxes = [
    { map: 1, name: 'Durotar', minX: 0, minY: 0, maxX: 100, maxY: 100 },
    { map: 1, name: 'The Barrens', minX: 50, minY: 50, maxX: 400, maxY: 400 },
  ];
  assert.equal(zoneAt(boxes, 1, 90, 90, 15), 'The Barrens');
  assert.equal(zoneAt(boxes, 1, 90, 90, 5), 'Durotar');
  assert.equal(zoneAt(boxes, 1, 300, 300, 5), 'The Barrens');
  assert.equal(zoneAt(boxes, 0, 90, 90, 5), null);
});

test('csv: quoted fields', () => {
  assert.deepEqual(parseCsv('Name,ID\n"Un\'Goro, Crater",1449\nDurotar,1411\n'), [{ Name: "Un'Goro, Crater", ID: '1449' }, { Name: 'Durotar', ID: '1411' }]);
});

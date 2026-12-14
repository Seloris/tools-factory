import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { passesChips, matchesSearch, sortRows, readState, writeState, formatMoney, topDrops, exportText, readTicked, boardView } from '../public/board.mjs';

const boar = { id: 1, n: 'Mottled Boar', z: 'Durotar', l: [1, 2], e: 0, d: 0, s: 64 };
const monk = { id: 2, n: 'Scarlet Monk', z: 'Scarlet Monastery', l: [35, 36], e: 1, d: 1, s: 26 };
const yeti = { id: 3, n: 'Ice Thistle Yeti', z: 'Winterspring', l: [53, 55], e: 0, d: 0, s: 30 };

test('FR-03: any chip within a group, every group used', () => {
  assert.equal(passesChips(boar, []), true);
  assert.equal(passesChips(monk, ['ne']), false);
  assert.equal(passesChips(monk, ['ow', 'dg']), true);
  assert.equal(passesChips(yeti, ['ne', '55']), true);
  assert.equal(passesChips(yeti, ['ne', 'lt45']), false);
  assert.equal(passesChips(yeti, ['45']), true);
  assert.equal(passesChips(boar, ['55', 'lt45', 'ow']), true);
});

test('FR-04: search on name, zone or a drop worth more than zero, case and accents ignored', () => {
  const row = (mob, lines = []) => ({ mob, profit: { lines } });
  assert.equal(matchesSearch(row(boar), 'DUROTAR'), true);
  assert.equal(matchesSearch(row(boar), 'mottlé'), true);
  assert.equal(matchesSearch(row(boar, [{ name: 'Chunk of Boar Meat', earned: 5 }]), 'chunk'), true);
  assert.equal(matchesSearch(row(boar, [{ name: 'Chunk of Boar Meat', earned: 0 }]), 'chunk'), false);
  assert.equal(matchesSearch(row(boar), '  '), true);
});

test('FR-08: sort both ways, name ascending', () => {
  const rows = [boar, monk, yeti].map((mob, i) => ({ mob, profit: { total: [5, 9, 1][i], share: null, skins: null } }));
  assert.deepEqual(sortRows(rows, 'gold', 'desc').map((r) => r.mob.id), [2, 1, 3]);
  assert.deepEqual(sortRows(rows, 'gold', 'asc').map((r) => r.mob.id), [3, 1, 2]);
  assert.deepEqual(sortRows(rows, 'name', 'asc').map((r) => r.mob.n), ['Ice Thistle Yeti', 'Mottled Boar', 'Scarlet Monk']);
  assert.deepEqual(sortRows(rows, 'spawns', 'desc').map((r) => r.mob.id), [1, 3, 2]);
});

test('FR-08: sort on coin; spawns descending, an unknown count comes after the known ones', () => {
  const rows = [boar, { ...monk, s: undefined }, yeti].map((mob, i) => ({ mob, profit: { coin: [5, 9, 1][i] } }));
  assert.deepEqual(sortRows(rows, 'coin', 'desc').map((r) => r.mob.id), [2, 1, 3]);
  assert.deepEqual(sortRows(rows, 'spawns', 'desc').map((r) => r.mob.id), [1, 3, 2]);
});

test('FR-07: the three drops earning most, an item from loot and skins once, marked as a skin', () => {
  const line = (id, source, earned, chance = 0.1) => ({ id, source, earned, chance });
  const lines = [line(1, 'loot', 50, 0.2), line(2, 'loot', 40), line(3, 'loot', 30), line(1, 'skin', 20, 0.5), line(4, 'skin', 45), line(5, 'loot', 0)];
  assert.deepEqual(topDrops(lines).map((l) => [l.id, l.earned, l.skin]), [[1, 70, true], [4, 45, true], [2, 40, false]]);
  // Either source gives it: 1 - 0.8 × 0.5.
  assert.ok(Math.abs(topDrops(lines)[0].chance - 0.6) < 1e-9);
  assert.equal(topDrops(lines)[1].chance, 0.1);
  assert.deepEqual(topDrops([line(5, 'loot', 0)]), []);
});

test('FR-11: defaults give an empty query; state round trips', () => {
  assert.deepEqual(readState(''), { chips: ['ne'], q: '', skinning: true, mob: null });
  assert.equal(writeState(readState('')), '');
  const state = { chips: ['55', 'ow'], q: 'black é', skinning: false, mob: 5982 };
  assert.deepEqual(readState(writeState(state)), { ...state, chips: ['ow', '55'] });
  assert.deepEqual(readState('?f=').chips, []);
  assert.equal(writeState({ chips: [], q: '', skinning: true, mob: null }), '?f=');
  assert.deepEqual(readState('?f=zz,ne&mob=abc'), { chips: ['ne'], q: '', skinning: true, mob: null });
});

test('money in gold, silver, copper', () => {
  assert.equal(formatMoney(5), '5c');
  assert.equal(formatMoney(1205), '12s 05c');
  assert.equal(formatMoney(912345), '91g 23s');
});

const exportRows = [boar, monk, yeti].map((mob, i) => ({ mob, profit: { total: [5, 9, 1][i] } }));

test('FR-16: the export holds the ticked mobs, raw names, in the current sort order', () => {
  assert.equal(exportText(exportRows, new Set([3, 1, 2]), 'gold', 'desc'), 'SELOFARM1\n2;Scarlet Monk\n1;Mottled Boar\n3;Ice Thistle Yeti');
  assert.equal(exportText(exportRows, new Set([1, 3]), 'name', 'asc'), 'SELOFARM1\n3;Ice Thistle Yeti\n1;Mottled Boar');
  assert.equal(exportText(exportRows, new Set([1, 3]), 'name', 'desc'), 'SELOFARM1\n1;Mottled Boar\n3;Ice Thistle Yeti');
});

test('FR-16: an empty selection gives the header alone', () => {
  assert.equal(exportText(exportRows, new Set(), 'gold', 'desc'), 'SELOFARM1');
});

test('FR-14: a ticked mob hidden by a filter is still exported', () => {
  const sort = { key: 'gold', dir: 'desc' };
  const rows = exportRows.map((r) => ({ ...r, profit: { ...r.profit, lines: [] } }));
  const byChip = boardView(rows, { chips: ['ne'], q: '' }, new Set([1, 2]), sort);
  assert.deepEqual(byChip.visible.map((r) => r.mob.id), [1, 3]);
  assert.equal(byChip.text, 'SELOFARM1\n2;Scarlet Monk\n1;Mottled Boar');
  const bySearch = boardView(rows, { chips: [], q: 'yeti' }, new Set([1, 2]), sort);
  assert.deepEqual(bySearch.visible.map((r) => r.mob.id), [3]);
  assert.equal(bySearch.text, byChip.text);
});

test('FR-13: stored ticks: unknown mobs ignored, an absent or malformed value is an empty selection', () => {
  const mobs = [boar, monk, yeti];
  assert.deepEqual(readTicked('[3,1,99999,"2",null,1]', mobs), new Set([3, 1]));
  for (const stored of [null, '', '{oops', 'null', '{"1":true}', '7', '"123"']) assert.deepEqual(readTicked(stored, mobs), new Set());
});

test('FR-16: every mob of the data fits a line of the export', () => {
  const { mobs } = JSON.parse(readFileSync(new URL('../data/farm.json', import.meta.url), 'utf8'));
  assert.equal(new Set(mobs.map((m) => m.id)).size, mobs.length);
  assert.deepEqual(mobs.filter((m) => !Number.isInteger(m.id) || !m.n || m.n !== m.n.trim() || /[;\p{Cc}<>[\]|]/u.test(m.n)), []);
});

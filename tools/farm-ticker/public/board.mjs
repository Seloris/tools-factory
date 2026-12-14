// The board's pure rules: filter chips, search, sort, URL state, ticked mobs and their export, money. Shared by the page and the tests.

// FR-03: a mob passes when it matches any chip of each group in use.
export const CHIPS = [
  { id: 'ow', group: 'where', test: (m) => !m.d },
  { id: 'dg', group: 'where', test: (m) => Boolean(m.d) },
  { id: 'ne', group: 'mob', test: (m) => !m.e },
  { id: '55', group: 'level', test: (m) => m.l[1] >= 55 },
  { id: '45', group: 'level', test: (m) => m.l[1] >= 45 && m.l[0] <= 54 },
  { id: 'lt45', group: 'level', test: (m) => m.l[0] < 45 },
];
export const DEFAULT_CHIPS = ['ne'];

export function passesChips(mob, chipIds) {
  const groups = new Map();
  for (const chip of CHIPS.filter((c) => chipIds.includes(c.id))) groups.set(chip.group, [...(groups.get(chip.group) ?? []), chip]);
  return [...groups.values()].every((chips) => chips.some((c) => c.test(mob)));
}

export const normalize = (text) => text.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();

// FR-04: name, zone, or a drop worth more than zero. row: { mob, profit }.
export function matchesSearch(row, query) {
  const q = normalize(query.trim());
  if (!q) return true;
  return normalize(row.mob.n).includes(q) || normalize(row.mob.z).includes(q)
    || row.profit.lines.some((l) => l.earned > 0 && normalize(l.name).includes(q));
}

// FR-08: « Monstre » ascending first, the others descending first.
export const SORTS = {
  name: { value: (r) => r.mob.n, first: 'asc' },
  gold: { value: (r) => r.profit.total, first: 'desc' },
  share: { value: (r) => r.profit.share ?? -1, first: 'desc' },
  skins: { value: (r) => r.profit.skins ?? -1, first: 'desc' },
  coin: { value: (r) => r.profit.coin, first: 'desc' },
  spawns: { value: (r) => r.mob.s ?? -1, first: 'desc' },
};

export function sortRows(rows, key, dir) {
  const { value } = SORTS[key];
  const sign = dir === 'asc' ? 1 : -1;
  return [...rows].sort((a, b) => {
    const x = value(a), y = value(b);
    return sign * (typeof x === 'string' ? x.localeCompare(y) : x - y) || a.mob.id - b.mob.id;
  });
}

// FR-07: the three items earning most. An item from both loot and skins is one drop: its earnings summed,
// its chance that of getting it from either, marked as a skin.
export function topDrops(lines) {
  const byId = new Map();
  for (const l of lines) {
    const seen = byId.get(l.id);
    const skin = l.source === 'skin';
    byId.set(l.id, seen
      ? { ...seen, earned: seen.earned + l.earned, chance: 1 - (1 - seen.chance) * (1 - l.chance), skin: seen.skin || skin }
      : { ...l, skin });
  }
  return [...byId.values()].filter((l) => l.earned > 0).sort((a, b) => b.earned - a.earned).slice(0, 3);
}

// FR-11: chips, search, skinning switch and open mob in the query string; defaults leave it empty.
export function readState(search) {
  const p = new URLSearchParams(search);
  const known = new Set(CHIPS.map((c) => c.id));
  return {
    chips: p.has('f') ? p.get('f').split(',').filter((id) => known.has(id)) : [...DEFAULT_CHIPS],
    q: p.get('q') ?? '',
    skinning: p.get('skin') !== '0',
    mob: Number(p.get('mob')) || null,
  };
}

export function writeState(state) {
  const p = new URLSearchParams();
  const chips = CHIPS.map((c) => c.id).filter((id) => state.chips.includes(id));
  if (chips.join(',') !== DEFAULT_CHIPS.join(',')) p.set('f', chips.join(','));
  if (state.q) p.set('q', state.q);
  if (!state.skinning) p.set('skin', '0');
  if (state.mob) p.set('mob', String(state.mob));
  const query = p.toString();
  return query ? `?${query}` : '';
}

// FR-13: the ticked mobs' ids, from their stored JSON (null when absent); anything unreadable or unknown is ignored.
export function readTicked(stored, mobs) {
  let ids;
  try { ids = JSON.parse(stored); } catch { /* malformed: nothing ticked */ }
  const known = new Set(mobs.map((m) => m.id));
  return new Set(Array.isArray(ids) ? ids.filter((id) => known.has(id)) : []);
}

// FR-16: the contract with the addon.
export function exportText(rows, ticked, key, dir) {
  const picked = sortRows(rows.filter((r) => ticked.has(r.mob.id)), key, dir);
  return ['SELOFARM1', ...picked.map(({ mob }) => `${mob.id};${mob.n}`)].join('\n');
}

// rows: every mob's. FR-14: the filters narrow what is visible, never what is exported.
export function boardView(rows, { chips, q }, ticked, { key, dir }) {
  return {
    visible: sortRows(rows.filter((r) => passesChips(r.mob, chips) && matchesSearch(r, q)), key, dir),
    text: exportText(rows, ticked, key, dir),
  };
}

// Copper as « 12g 34s 56c »; copper left out from 1 gold.
export function formatMoney(copper) {
  const c = Math.round(copper);
  const g = Math.floor(c / 10000), s = Math.floor((c % 10000) / 100), r = c % 100;
  if (g > 0) return `${g.toLocaleString('fr-FR')}g ${String(s).padStart(2, '0')}s`;
  if (s > 0) return `${s}s ${String(r).padStart(2, '0')}c`;
  return `${r}c`;
}

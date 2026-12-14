import { mobProfit } from './profit.mjs';
import { CHIPS, SORTS, passesChips, matchesSearch, sortRows, readState, writeState, formatMoney } from './board.mjs';

const T = {
  houseNote: '* Règles du royaume déduites par la source des prix (Normal = PvE).',
  pricesAt: (date, age) => `Prix du ${date} (${age})`,
  ageMin: (n) => `il y a ${n} min`,
  ageHour: (n) => `il y a ${n} h`,
  stale: 'données anciennes',
  sample: "Prix d'exemple : ce ne sont pas les vrais prix de l'hôtel des ventes",
  loading: 'Chargement…',
  loadError: 'Impossible de charger les données. Relancez la page.',
  chips: { ow: 'Monde ouvert', dg: 'Donjons', ne: 'Non-élite', 55: 'Niveau 55+', 45: 'Niveau 45–54', lt45: 'Sous le niveau 45' },
  addChip: '+ Ajouter un filtre',
  removeChip: (label) => `Retirer le filtre ${label}`,
  search: 'Monstre, zone ou objet…  ( / )',
  searchLabel: 'Rechercher un monstre, une zone ou un objet',
  skinning: 'Dépeçage',
  intro: (n, column, dir) => `${n.toLocaleString('fr-FR')} ${n > 1 ? 'monstres, classés' : 'monstre, classé'} par « ${column} » (${dir === 'asc' ? 'croissant' : 'décroissant'}). L'or pour 100 kills compte les pièces, les objets vendus au marchand et les ventes à l'hôtel des ventes (moins la taxe de 5 %, dans la limite des ventes du jour). Taux de drop et rendements de dépeçage sont des estimations d'après les tables de butin 1.12 ; les objets propres à Forever n'y figurent pas.`,
  columns: { rank: '#', name: 'Monstre', gold: 'Or / 100 kills', share: 'Part HV', skins: 'Dépeçage', drops: 'Meilleurs drops', spawns: 'Spawns' },
  levels: ([min, max]) => (min === max ? `niv. ${min}` : `niv. ${min}–${max}`),
  skinMark: 'dépeçage',
  more: (n) => `Afficher plus (${n.toLocaleString('fr-FR')} restants)`,
  empty: 'Aucun monstre ne correspond.',
  close: 'Fermer',
  elite: 'Élite',
  nonElite: 'Non-élite',
  spawns: (n) => `${n} spawns`,
  give: 'Ce que donnent 100 kills',
  lootGroup: 'Butin',
  skinGroup: 'Dépeçage',
  skinOff: 'Dépeçage désactivé.',
  notSkinnable: 'Ne se dépèce pas.',
  noLoot: 'Aucun objet notable.',
  head: { item: 'Objet', chance: 'Drop ≈', units: 'Unités', sold: 'Ventes / jour ≈', earned: 'Gain' },
  vendor: 'vendeur',
  coins: (coin, misc) => `Pièces : ${coin} · Autres objets au marchand : ${misc}`,
  estimate: '≈ : estimation (tables de butin 1.12, ventes estimées par TradeSkillMaster).',
  wowhead: 'Voir sur Wowhead',
};
const PAGE = 100;
const STALE_MS = 2 * 3600 * 1000;

const $ = (id) => document.getElementById(id);
const el = (tag, props = {}, ...children) => {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children.filter((c) => c !== null && c !== undefined && c !== false));
  return node;
};
const pct = (x) => `${(x * 100).toLocaleString('fr-FR', { maximumSignificantDigits: 2 })} %`;
const num = (x) => x.toLocaleString('fr-FR', { maximumFractionDigits: x < 10 ? 1 : 0 });

let data = null;
let rows = [];
let state = readState(location.search);
let sort = { key: 'gold', dir: 'desc' };
let shown = PAGE;

function syncUrl() {
  history.replaceState(null, '', location.pathname + writeState(state));
}

function computeRows() {
  rows = data.mobs.map((mob) => ({ mob, profit: mobProfit(mob, data.items, data.prices.rows, state.skinning) }));
}

function renderHeader() {
  $('house').textContent = `${data.house.label}${data.house.inferred ? '*' : ''}`;
  $('house-note').textContent = T.houseNote;
  const minutes = Math.max(0, Math.round((Date.now() - data.prices.ts) / 60000));
  const date = new Date(data.prices.ts).toLocaleString('fr-FR', { dateStyle: 'short', timeStyle: 'short' });
  $('prices-time').textContent = T.pricesAt(date, minutes < 120 ? T.ageMin(minutes) : T.ageHour(Math.floor(minutes / 60)));
  $('stale').textContent = T.stale;
  $('stale').hidden = Date.now() - data.prices.ts <= STALE_MS;
  $('sample-banner').textContent = T.sample;
  $('sample-banner').hidden = !data.prices.sample;
}

function renderChips() {
  const box = $('chips');
  box.replaceChildren();
  for (const chip of CHIPS.filter((c) => state.chips.includes(c.id))) {
    const label = T.chips[chip.id];
    box.append(el('span', { className: 'chip' }, label,
      el('button', { type: 'button', className: 'chip-x', textContent: '✕', ariaLabel: T.removeChip(label),
        onclick: () => update({ chips: state.chips.filter((id) => id !== chip.id) }) })));
  }
  const free = CHIPS.filter((c) => !state.chips.includes(c.id));
  if (!free.length) return;
  const menu = el('details', { className: 'add-chip' }, el('summary', { textContent: T.addChip }),
    el('ul', {}, ...free.map((c) => el('li', {}, el('button', { type: 'button', textContent: T.chips[c.id],
      onclick: () => update({ chips: [...state.chips, c.id] }) })))));
  box.append(menu);
}

function renderHead() {
  const tr = document.querySelector('#board thead tr');
  tr.replaceChildren();
  const cols = ['rank', 'name', 'gold', 'share', 'skins', 'drops', 'spawns'];
  for (const col of cols) {
    const th = el('th', { scope: 'col', className: `col-${col}` });
    if (SORTS[col]) {
      if (sort.key === col) th.ariaSort = sort.dir === 'asc' ? 'ascending' : 'descending';
      const arrow = sort.key === col ? (sort.dir === 'asc' ? ' ▲' : ' ▼') : '';
      th.append(el('button', { type: 'button', className: 'sort', textContent: T.columns[col] + arrow,
        onclick: () => {
          sort = sort.key === col ? { key: col, dir: sort.dir === 'asc' ? 'desc' : 'asc' } : { key: col, dir: SORTS[col].first };
          render();
        } }));
    } else th.textContent = T.columns[col];
    tr.append(th);
  }
}

function dropsCell(profit) {
  // An item from both loot and skins is one drop: its two lines summed, marked as a skin if either is.
  const byId = new Map();
  for (const l of profit.lines) {
    const seen = byId.get(l.id);
    if (seen) byId.set(l.id, { ...seen, earned: seen.earned + l.earned, skin: seen.skin || l.source === 'skin' });
    else byId.set(l.id, { ...l, skin: l.source === 'skin' });
  }
  const top = [...byId.values()].filter((l) => l.earned > 0).sort((a, b) => b.earned - a.earned).slice(0, 3);
  return el('td', { className: 'col-drops' }, ...top.map((l) => el('span', { className: 'drop' },
    l.name, ' ', el('span', { className: 'muted' }, `≈ ${pct(l.chance)}`),
    l.skin ? el('span', { className: 'badge', textContent: T.skinMark }) : null)));
}

function render() {
  renderChips();
  renderHead();
  const visible = sortRows(rows.filter((r) => passesChips(r.mob, state.chips) && matchesSearch(r, state.q)), sort.key, sort.dir);
  $('intro').textContent = T.intro(visible.length, T.columns[sort.key], sort.dir);
  $('empty').textContent = T.empty;
  $('empty').hidden = visible.length > 0;
  const body = document.querySelector('#board tbody');
  body.replaceChildren(...visible.slice(0, shown).map(({ mob, profit }, i) => {
    const tr = el('tr', { onclick: () => openDrawer(mob.id) },
      el('td', { className: 'num col-rank', textContent: String(i + 1) }),
      el('td', { className: 'col-name' },
        el('button', { type: 'button', className: 'mob-link', textContent: mob.n }),
        el('span', { className: 'muted small block', textContent: `${mob.z} · ${T.levels(mob.l)}${mob.e ? ` · ${T.elite}` : ''}` })),
      el('td', { className: 'num col-gold', textContent: formatMoney(profit.total) }),
      el('td', { className: 'num col-share', textContent: profit.share === null ? '—' : `${profit.share} %` }),
      el('td', { className: 'num col-skins', textContent: profit.skins === null ? '—' : formatMoney(profit.skins) }),
      dropsCell(profit),
      el('td', { className: 'num col-spawns', textContent: String(mob.s) }));
    return tr;
  }));
  const left = visible.length - shown;
  $('more').hidden = left <= 0;
  $('more').textContent = T.more(Math.max(0, left));
}

function lineTable(lines) {
  return el('table', { className: 'lines' },
    el('thead', {}, el('tr', {}, ...Object.values(T.head).map((h, i) => el('th', { scope: 'col', className: i ? 'num' : '', textContent: h })))),
    el('tbody', {}, ...lines.map((l) => el('tr', {},
      el('td', { textContent: l.name }),
      el('td', { className: 'num', textContent: `≈ ${pct(l.chance)}` }),
      el('td', { className: 'num', textContent: num(l.units) }),
      el('td', { className: 'num', textContent: l.sold === null ? '—' : `≈ ${num(l.sold)}` }),
      el('td', { className: 'num' }, formatMoney(l.earned), l.auction ? null : el('span', { className: 'badge', textContent: T.vendor }))))));
}

function openDrawer(id) {
  const row = rows.find((r) => r.mob.id === id);
  if (!row) {
    state.mob = null;
    syncUrl();
    return;
  }
  const { mob, profit } = row;
  const loot = profit.lines.filter((l) => l.source === 'loot');
  const skins = profit.lines.filter((l) => l.source === 'skin');
  const skinPart = !mob.skin?.length ? T.notSkinnable : !state.skinning ? T.skinOff : null;
  const dialog = $('drawer');
  dialog.replaceChildren(
    el('div', { className: 'drawer-head' },
      el('h2', { id: 'drawer-title', textContent: mob.n }),
      el('button', { type: 'button', className: 'btn-icon', textContent: '✕', ariaLabel: T.close, onclick: () => dialog.close() })),
    el('p', { className: 'muted', textContent: [mob.z, T.levels(mob.l), mob.e ? T.elite : T.nonElite, T.spawns(mob.s)].join(' · ') }),
    el('div', { className: 'figures' },
      el('div', {}, el('span', { className: 'muted small block', textContent: T.columns.gold }), el('strong', { textContent: formatMoney(profit.total) })),
      el('div', {}, el('span', { className: 'muted small block', textContent: T.columns.share }), el('strong', { textContent: profit.share === null ? '—' : `${profit.share} %` }))),
    el('h3', { textContent: T.give }),
    el('h4', { textContent: T.lootGroup }),
    loot.length ? lineTable(loot) : el('p', { className: 'muted', textContent: T.noLoot }),
    el('h4', { textContent: T.skinGroup }),
    skinPart ? el('p', { className: 'muted', textContent: skinPart }) : lineTable(skins),
    el('p', { textContent: T.coins(formatMoney(profit.coin), formatMoney(profit.vendorMisc)) }),
    el('p', { className: 'muted small', textContent: T.estimate }),
    el('a', { href: `https://www.wowhead.com/classic/npc=${mob.id}`, target: '_blank', rel: 'noopener', textContent: T.wowhead }));
  if (!dialog.open) dialog.showModal();
  state.mob = id;
  syncUrl();
}

function update(change) {
  const skinningChanged = 'skinning' in change && change.skinning !== state.skinning;
  state = { ...state, ...change };
  shown = PAGE;
  if (skinningChanged) computeRows();
  syncUrl();
  render();
  if (skinningChanged && state.mob) openDrawer(state.mob);
}

async function start() {
  $('intro').textContent = T.loading;
  $('search').placeholder = T.search;
  $('search').ariaLabel = T.searchLabel;
  $('search').value = state.q;
  $('skinning').checked = state.skinning;
  $('skinning-label').textContent = T.skinning;
  try {
    const res = await fetch('/api/board');
    if (!res.ok) throw new Error(String(res.status));
    data = await res.json();
  } catch {
    $('intro').textContent = T.loadError;
    return;
  }
  renderHeader();
  computeRows();
  render();
  if (state.mob) openDrawer(state.mob);

  $('search').addEventListener('input', (e) => update({ q: e.target.value }));
  $('skinning').addEventListener('change', (e) => update({ skinning: e.target.checked }));
  $('more').addEventListener('click', () => { shown += PAGE; render(); });
  $('drawer').addEventListener('close', () => { state.mob = null; syncUrl(); });
  document.addEventListener('keydown', (e) => {
    if (e.key !== '/' || $('drawer').open || e.target.closest?.('input, textarea, select')) return;
    e.preventDefault();
    $('search').focus();
  });
}

start();

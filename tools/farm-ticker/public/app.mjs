import { mobProfit } from './profit.mjs';
import { CHIPS, SORTS, readState, writeState, formatMoney, topDrops, readTicked, boardView } from './board.mjs';

const T = {
  tagline: "Quoi farmer, d'après l'hôtel des ventes · WoW Forever",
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
  intro: (n, column, dir) => `${n.toLocaleString('fr-FR')} ${n > 1 ? 'monstres, classés' : 'monstre, classé'} par « ${column} » (${dir === 'asc' ? 'croissant' : 'décroissant'}). L'or pour 100 kills compte les pièces, les objets vendus au marchand et les ventes à l'hôtel des ventes (moins la taxe de 5 %, dans la limite des ventes du jour). ≈ : estimation ; taux de drop, rendements de dépeçage et spawns viennent des tables 1.12 (les objets propres à Forever n'y figurent pas), les ventes par jour de TradeSkillMaster. Cliquez sur un monstre pour son butin complet.`,
  columns: { rank: '#', name: 'Monstre', gold: 'Or / 100 kills', share: 'Part HV', skins: 'Dépeçage', coin: 'Pièces', drops: 'Meilleurs drops', spawns: 'Spawns ≈' },
  levels: ([min, max]) => (min === max ? `niv. ${min}` : `niv. ${min}–${max}`),
  skinMark: 'dépeçage',
  more: (n) => `Afficher plus (${n.toLocaleString('fr-FR')} restants)`,
  empty: 'Aucun monstre ne correspond.',
  close: 'Fermer',
  elite: 'Élite',
  nonElite: 'Non-élite',
  spawns: (n) => (n == null ? 'spawns inconnus' : `≈ ${n} spawn${n > 1 ? 's' : ''}`),
  spawnsUnknown: 'Nombre de spawns inconnu',
  skinsPart: (n) => `${n} % de l'or`,
  give: 'Ce que donnent 100 kills',
  lootGroup: 'Butin',
  skinGroup: 'Dépeçage',
  skinOff: 'Dépeçage désactivé.',
  notSkinnable: 'Ne se dépèce pas.',
  noLoot: 'Aucun objet notable.',
  head: { item: 'Objet', chance: 'Drop ≈', units: 'Unités', price: 'Prix', stock: 'En vente', sold: 'Ventes/j ≈', earned: 'Gain' },
  vendor: 'vendeur',
  quest: 'quête',
  vendorMisc: 'Autres objets au marchand',
  estimate: '≈ : estimation (tables de butin 1.12, ventes estimées par TradeSkillMaster).',
  wowhead: 'Voir sur Wowhead',
  tick: (name) => `Cocher ${name}`,
  exportTicked: (n) => `Exporter vers l'addon (${n.toLocaleString('fr-FR')})`,
  untickAll: 'Tout décocher',
  unticked: 'Tous les monstres sont décochés.',
  copied: (n) => (n > 1 ? `${n.toLocaleString('fr-FR')} monstres copiés dans le presse-papiers.` : '1 monstre copié dans le presse-papiers.'),
  copyFailed: 'La copie a échoué : copiez le texte ci-dessous à la main.',
  exportLabel: "Texte à copier pour l'addon",
};
const PAGE = 100;
const STALE_MS = 2 * 3600 * 1000;
const TICKED_KEY = 'farm-ticker.ticked';

const $ = (id) => document.getElementById(id);
const el = (tag, props = {}, ...children) => {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children.filter((c) => c !== null && c !== undefined && c !== false));
  return node;
};
const pct = (x) => `${(x * 100).toLocaleString('fr-FR', { maximumSignificantDigits: 2 })} %`;
const num = (x) => x.toLocaleString('fr-FR', { maximumFractionDigits: x < 10 ? 1 : 0 });

// The amount with a coin dot for each unit; its letter stays in the text, for a copy or a screen reader.
const money = (copper) => el('span', { className: 'money' }, ...formatMoney(copper).split(' ').map((part, i) =>
  el('span', {}, (i ? ' ' : '') + part.slice(0, -1), el('span', { className: `coin coin-${part.at(-1)}`, textContent: part.at(-1) }))));
const vendorBadge = (line) => (line.auction ? null : el('span', { className: 'badge', textContent: T.vendor }));
const questBadge = (line) => (line.quest ? el('span', { className: 'badge', textContent: T.quest }) : null);
const stock = (line) => (line.stock === null ? '—' : num(line.stock));
const sold = (line) => (line.sold === null ? '—' : `≈ ${num(line.sold)}`);

let data = null;
let rows = [];
let state = readState(location.search);
let sort = { key: 'gold', dir: 'desc' };
let shown = PAGE;
let ticked = new Set();

function syncUrl() {
  history.replaceState(null, '', location.pathname + writeState(state));
}

function computeRows() {
  rows = data.mobs.map((mob) => ({ mob, profit: mobProfit(mob, data.items, data.prices.rows, state.skinning) }));
}

function renderHeader() {
  $('tagline').textContent = T.tagline;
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
  const cols = ['rank', 'name', 'spawns', 'gold', 'share', 'skins', 'coin', 'drops'];
  for (const col of cols) {
    const th = el('th', { scope: 'col', className: `col-${col}` });
    if (SORTS[col]) {
      if (sort.key === col) th.ariaSort = sort.dir === 'asc' ? 'ascending' : 'descending';
      const arrow = sort.key === col ? (sort.dir === 'asc' ? ' ↑' : ' ↓') : '';
      th.append(el('button', { type: 'button', className: 'sort', textContent: T.columns[col] + arrow,
        onclick: () => {
          sort = sort.key === col ? { key: col, dir: sort.dir === 'asc' ? 'desc' : 'asc' } : { key: col, dir: SORTS[col].first };
          render();
          renderExport();
          document.querySelector(`#board .col-${col} .sort`).focus({ preventScroll: true }); // the header was rebuilt
        } }));
    } else if (col === 'drops') {
      const { chance, price, stock: forSale, sold: perDay, earned } = T.head;
      // Screen readers get each figure's label in its cell (dropsCell), not all of them in the header.
      th.append(el('div', { className: 'drop' }, el('span', { textContent: T.columns.drops }),
        ...[chance, price, forSale, perDay, earned].map((h) => el('span', { ariaHidden: 'true', textContent: h }))));
    } else th.textContent = T.columns[col];
    tr.append(th);
  }
}

function dropsCell(profit) {
  const figure = (label, value) => el('span', {}, el('span', { className: 'sr-only', textContent: ` ${label} : ` }), value);
  return el('td', { className: 'col-drops' }, ...topDrops(profit.lines).map((l) => el('div', { className: 'drop' },
    el('span', { className: 'drop-name' }, l.name, l.skin ? el('span', { className: 'badge badge-skin', textContent: T.skinMark }) : null, questBadge(l), vendorBadge(l)),
    figure(T.head.chance, `≈ ${pct(l.chance)}`), figure(T.head.price, money(l.price)),
    figure(T.head.stock, stock(l)), figure(T.head.sold, sold(l)), figure(T.head.earned, money(l.earned)))));
}

// Called when the ticks or the order may have changed: the last copy is stale, its message goes.
function renderExport() {
  $('export-bar').hidden = false;
  $('export').textContent = T.exportTicked(ticked.size);
  $('export').disabled = $('untick').disabled = ticked.size === 0;
  $('export-status').textContent = '';
  $('export-text').hidden = true;
}

function saveTicked() {
  try { localStorage.setItem(TICKED_KEY, JSON.stringify([...ticked])); } catch { /* storage blocked: the ticks last until the page closes */ }
}

function loadTicked() {
  let stored = null;
  try { stored = localStorage.getItem(TICKED_KEY); } catch { /* storage blocked */ }
  ticked = readTicked(stored, data.mobs);
}

async function exportTicked() {
  renderExport();
  const n = ticked.size;
  const { text } = boardView(rows, state, ticked, sort);
  try {
    await navigator.clipboard.writeText(text); // no clipboard at all outside https and localhost: it throws too
    $('export-status').textContent = T.copied(n);
  } catch {
    $('export-status').textContent = T.copyFailed;
    $('export-text').value = text;
    $('export-text').hidden = false;
    $('export-text').select();
  }
}

function rankCell(mob, rank) {
  const box = el('input', { type: 'checkbox', className: 'check', checked: ticked.has(mob.id), ariaLabel: T.tick(mob.n),
    onchange: (e) => {
      if (e.target.checked) ticked.add(mob.id);
      else ticked.delete(mob.id);
      saveTicked();
      renderExport();
    } });
  // The row opens the mob's detail on a click: not from this cell.
  return el('td', { className: 'num col-rank', onclick: (e) => e.stopPropagation() }, el('label', { className: 'tick' }, box, String(rank)));
}

function render() {
  renderChips();
  renderHead();
  const { visible } = boardView(rows, state, ticked, sort);
  $('intro').textContent = T.intro(visible.length, T.columns[sort.key], sort.dir);
  $('empty').textContent = T.empty;
  $('empty').hidden = visible.length > 0;
  const body = document.querySelector('#board tbody');
  body.replaceChildren(...visible.slice(0, shown).map(({ mob, profit }, i) => {
    const tr = el('tr', { onclick: () => openDrawer(mob.id) },
      rankCell(mob, i + 1),
      el('td', { className: 'col-name' },
        el('button', { type: 'button', className: 'mob-link', textContent: mob.n }),
        mob.e ? el('span', { className: 'badge', textContent: T.elite }) : null,
        el('span', { className: 'muted small block' }, `${mob.z} · `, el('span', { className: 'nowrap', textContent: T.levels(mob.l) }))),
      el('td', { className: 'num col-spawns' }, mob.s == null ? el('abbr', { title: T.spawnsUnknown, textContent: '?' }) : String(mob.s)),
      el('td', { className: 'num col-gold' }, money(profit.total)),
      el('td', { className: 'num col-share', textContent: profit.share === null ? '—' : `${profit.share} %` }),
      el('td', { className: 'num col-skins' }, ...(profit.skins === null ? ['—'] : [money(profit.skins),
        profit.total > 0 ? el('span', { className: 'muted small block', textContent: T.skinsPart(Math.round((profit.skins / profit.total) * 100)) }) : null])),
      el('td', { className: 'num col-coin' }, money(profit.coin)),
      dropsCell(profit));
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
      el('td', {}, l.name, questBadge(l)),
      el('td', { className: 'num', textContent: `≈ ${pct(l.chance)}` }),
      el('td', { className: 'num', textContent: num(l.units) }),
      el('td', { className: 'num' }, money(l.price)),
      el('td', { className: 'num', textContent: stock(l) }),
      el('td', { className: 'num', textContent: sold(l) }),
      el('td', { className: 'num' }, money(l.earned), vendorBadge(l))))));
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
      el('div', {}, el('span', { className: 'muted small block', textContent: T.columns.gold }), el('strong', {}, money(profit.total))),
      el('div', {}, el('span', { className: 'muted small block', textContent: T.columns.share }), el('strong', { textContent: profit.share === null ? '—' : `${profit.share} %` }))),
    el('h3', { textContent: T.give }),
    el('h4', { textContent: T.lootGroup }),
    loot.length ? lineTable(loot) : el('p', { className: 'muted', textContent: T.noLoot }),
    el('h4', { textContent: T.skinGroup }),
    skinPart ? el('p', { className: 'muted', textContent: skinPart }) : lineTable(skins),
    el('p', {}, `${T.columns.coin} : `, money(profit.coin), ` · ${T.vendorMisc} : `, money(profit.vendorMisc)),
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
  if (skinningChanged) renderExport();
  if (skinningChanged && state.mob) openDrawer(state.mob);
}

async function start() {
  $('intro').textContent = T.loading;
  $('search').placeholder = T.search;
  $('search').ariaLabel = T.searchLabel;
  $('search').value = state.q;
  $('skinning').checked = state.skinning;
  $('skinning-label').textContent = T.skinning;
  $('untick').textContent = T.untickAll;
  $('export-text').ariaLabel = T.exportLabel;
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
  loadTicked();
  render();
  renderExport();
  if (state.mob) openDrawer(state.mob);

  $('search').addEventListener('input', (e) => update({ q: e.target.value }));
  $('skinning').addEventListener('change', (e) => update({ skinning: e.target.checked }));
  $('more').addEventListener('click', () => { shown += PAGE; render(); });
  $('export').addEventListener('click', exportTicked);
  $('untick').addEventListener('click', () => {
    ticked.clear();
    saveTicked();
    render();
    renderExport();
    $('export-status').textContent = T.unticked;
    $('export-status').focus(); // both buttons are now disabled
  });
  $('drawer').addEventListener('close', () => { state.mob = null; syncUrl(); });
  document.addEventListener('keydown', (e) => {
    if (e.key !== '/' || $('drawer').open || e.target.closest?.('input:not([type=checkbox]), textarea, select')) return;
    e.preventDefault();
    $('search').focus();
  });
}

start();

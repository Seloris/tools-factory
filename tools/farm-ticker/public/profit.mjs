// farm-profit: what 100 kills of a mob give, in copper. Pure; shared by the page and the tests.
export const AH_CUT = 0.95;
export const MIN_SOLD_PER_DAY = 5;
const KILLS = 100;

// BR-03: units sold at the auction house up to the daily sales, the rest at vendor price.
export function earnings(units, vendor, price) {
  const [market, sold] = price ?? [0, 0];
  if (!market || sold < MIN_SOLD_PER_DAY) return { ah: 0, vendor: units * vendor };
  const auctioned = Math.min(units, sold);
  return { ah: auctioned * market * AH_CUT, vendor: (units - auctioned) * vendor };
}

// BR-02, BR-04, BR-05. mob: { c: coin per kill, g / gs: vendor value per kill of its rare unlisted loot / skins,
// loot / skin: [[itemId, chance, units per kill]] }; items: { id: [name, vendor, vendorOnly, quest] }; prices: { id: [market, sold, stock] }.
export function mobProfit(mob, items, prices, skinning) {
  const byItem = new Map();
  const collect = (list, source) => {
    for (const [id, chance, units] of list ?? []) {
      const entry = byItem.get(id) ?? { id, loot: null, skin: null };
      entry[source] = { chance, units: units * KILLS };
      byItem.set(id, entry);
    }
  };
  collect(mob.loot, 'loot');
  if (skinning) collect(mob.skin, 'skin');

  const lines = [];
  let ah = 0, goods = 0, skins = 0;
  for (const entry of byItem.values()) {
    const [name, vendor, vendorOnly, quest] = items[entry.id];
    const price = vendorOnly ? null : prices[entry.id];
    const units = (entry.loot?.units ?? 0) + (entry.skin?.units ?? 0);
    const e = earnings(units, vendor, price);
    const earned = e.ah + e.vendor;
    ah += e.ah;
    goods += earned;
    for (const source of ['loot', 'skin']) {
      const part = entry[source];
      if (!part) continue;
      const share = part.units / units;
      if (source === 'skin') skins += earned * share;
      lines.push({ id: entry.id, name, quest: Boolean(quest), source, chance: part.chance, units: Math.round(part.units * 100) / 100,
        price: e.ah > 0 ? price[0] : vendor, stock: price?.[0] ? price[2] ?? null : null, sold: price ? price[1] : null, earned: Math.round(earned * share), auction: e.ah > 0 });
    }
  }
  const coin = mob.c * KILLS;
  const rareSkins = skinning ? (mob.gs ?? 0) * KILLS : 0;
  const vendorMisc = Math.round((mob.g ?? 0) * KILLS + rareSkins);
  const total = Math.round(coin + vendorMisc + goods);
  return {
    total, coin, vendorMisc, ah: Math.round(ah),
    share: total > 0 ? Math.round((ah / total) * 100) : null,
    skins: skinning && (mob.skin?.length || mob.gs) ? Math.round(skins + rareSkins) : null,
    lines: lines.sort((a, b) => b.earned - a.earned),
  };
}

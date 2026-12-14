import { test } from 'node:test';
import assert from 'node:assert/strict';
import { earnings, mobProfit } from '../public/profit.mjs';

const items = {
  1: ['Light Leather', 10, 0],
  2: ['Worn Sword', 50, 1],
  3: ['Ruined Pelt', 5, 0],
  4: ['Vulture Gizzard', 7, 0, 1],
};

test('BR-03: below 5 sales a day every unit goes at vendor price', () => {
  assert.deepEqual(earnings(10, 10, [1000, 4]), { ah: 0, vendor: 100 });
});

test('BR-03: from 5 sales a day units sell at market price minus the 5 % cut', () => {
  assert.deepEqual(earnings(5, 10, [1000, 5]), { ah: 4750, vendor: 0 });
});

test('BR-03: units beyond the daily sales go at vendor price', () => {
  assert.deepEqual(earnings(8, 10, [1000, 5]), { ah: 4750, vendor: 30 });
});

test('BR-03: no market price means vendor price', () => {
  assert.deepEqual(earnings(3, 10, undefined), { ah: 0, vendor: 30 });
  assert.deepEqual(earnings(3, 10, [0, 50]), { ah: 0, vendor: 30 });
});

test('a line carries what one unit sells for: the market price when some go to the auction house, else the vendor price', () => {
  const price = (market) => mobProfit({ c: 0, loot: [[1, 1, 1]] }, items, { 1: market }, true).lines[0].price;
  assert.equal(price([1000, 5]), 1000);
  assert.equal(price([1000, 4]), 10);
  assert.equal(price(undefined), 10);
});

test('a line carries the stock for sale, the gain unchanged by it; null when unknown or without a market price', () => {
  const line = (market, id = 1) => mobProfit({ c: 0, loot: [[id, 1, 1]] }, items, { [id]: market }, true).lines[0];
  assert.equal(line([1000, 200, 22]).stock, 22);
  assert.equal(line([1000, 200, 22]).earned, 95000);
  assert.equal(line([1000, 200, 0]).stock, 0);
  assert.equal(line([1000, 4, 22]).stock, 22); // sold to the vendor, still for sale
  assert.equal(line([1000, 200, null]).stock, null);
  assert.equal(line([0, 200, 22]).stock, null);
  assert.equal(line(undefined).stock, null);
  assert.equal(line([1000, 200, 22], 2).stock, null); // gear: no auction price counted
});

test('BR-02: a quest item is flagged and earns like any other item', () => {
  const quest = (market) => mobProfit({ c: 0, loot: [[4, 0.5, 0.5]] }, items, { 4: market }, true).lines[0];
  assert.deepEqual([quest([1000, 60]).quest, quest([1000, 60]).earned, quest([1000, 60]).auction], [true, 47500, true]);
  assert.deepEqual([quest([1000, 4]).quest, quest([1000, 4]).earned, quest([1000, 4]).auction], [true, 350, false]);
  assert.equal(mobProfit({ c: 0, loot: [[1, 1, 1]] }, items, {}, true).lines[0].quest, false);
});

test('BR-02: coin only', () => {
  const p = mobProfit({ c: 25, g: 0, loot: [] }, items, {}, true);
  assert.equal(p.total, 2500);
  assert.equal(p.share, 0);
  assert.equal(p.skins, null);
});

test('BR-05: a zero total has no AH share', () => {
  const p = mobProfit({ c: 0, g: 0, loot: [] }, items, {}, true);
  assert.equal(p.total, 0);
  assert.equal(p.share, null);
});

test('BR-02: gear sells at vendor price even with a market price; rare drops add their vendor value', () => {
  const p = mobProfit({ c: 10, g: 1.5, loot: [[2, 0.1, 0.1]] }, items, { 2: [99999, 100] }, true);
  // coin 1000 + rare vendor 150 + 10 swords × 50
  assert.equal(p.total, 1650);
  assert.equal(p.ah, 0);
  assert.equal(p.lines[0].auction, false);
});

test('BR-04: an item from loot and skins sums its units before the sales cap', () => {
  const mob = { c: 0, g: 0, loot: [[1, 0.1, 0.03]], skin: [[1, 1, 0.07]] };
  // 3 + 7 = 10 units, 6 sold a day: 6 × 1000 × 0.95 + 4 × 10
  const p = mobProfit(mob, items, { 1: [1000, 6] }, true);
  assert.equal(p.total, 5740);
  assert.equal(p.ah, 5700);
  assert.equal(p.share, 99);
  assert.equal(p.skins, Math.round(5740 * 0.7));
  const skin = p.lines.find((l) => l.source === 'skin');
  assert.equal(skin.units, 7);
  assert.equal(skin.earned, Math.round(5740 * 0.7));
});

test('BR-04: skinning off drops the skins from every figure', () => {
  const mob = { c: 0, g: 0, loot: [[1, 0.1, 0.03]], skin: [[1, 1, 0.07], [3, 0.5, 0.5]] };
  const p = mobProfit(mob, items, { 1: [1000, 6] }, false);
  assert.equal(p.total, 2850);
  assert.equal(p.skins, null);
  assert.ok(p.lines.every((l) => l.source === 'loot'));
});

test('BR-04: rare skins count in the total and the skins share only with skinning on', () => {
  const mob = { c: 0, g: 1, gs: 2, loot: [], skin: [[3, 1, 1]] };
  const on = mobProfit(mob, items, {}, true);
  assert.equal(on.total, 100 + 200 + 500);
  assert.equal(on.skins, 200 + 500);
  const off = mobProfit(mob, items, {}, false);
  assert.equal(off.total, 100);
  assert.equal(off.skins, null);
});

test('BR-04: a skinnable mob shows its skins share', () => {
  const p = mobProfit({ c: 0, g: 0, loot: [], skin: [[3, 1, 1]] }, items, {}, true);
  assert.equal(p.skins, 500);
  assert.equal(p.total, 500);
});

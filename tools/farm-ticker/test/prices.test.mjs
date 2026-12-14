import { test } from 'node:test';
import assert from 'node:assert/strict';
import { parseFeed, samplePrices, createPriceSource, USER_AGENT } from '../prices.mjs';

// A hand-written answer in the feed's compact shape (field list, one array per row); not real figures.
const feed = {
  ts: 1797000000,
  fields: ['id', 'bkey', 'sfx', 'name', 'minp', 'mkt', 'sold_per_day', 'qty'],
  rows: [
    [2318, '', '', 'Light Leather', 90, 100, 12.5, 22],
    [2318, '1:2', 'of the Bear', 'Light Leather', 1, 999, 1, 5],
    [4304, '', '', 'Thick Leather', 400, 450, 3, 0],
    [99999, '', '', 'Not ours', 1, 1, 1, 1],
  ],
};
const items = { 2318: ['Light Leather', 15, 0], 4304: ['Thick Leather', 50, 0], 2934: ['Ruined Leather Scraps', 3, 0], 25: ['Worn Shortsword', 7, 1] };
const ids = new Set([2318, 4304, 2934, 25]);
const answer = (body, ok = true) => async () => ({ ok, status: ok ? 200 : 503, json: async () => body });

test('feed: fields read by name, plain items of ours only, ts in ms', () => {
  assert.deepEqual(parseFeed(feed, ids), { ts: 1797000000000, sample: false, rows: { 2318: [100, 12.5, 22], 4304: [450, 3, 0] } });
});

test('feed: an unknown stock never fails the reading, nor reads as 0', () => {
  assert.deepEqual(parseFeed({ ...feed, fields: feed.fields.slice(0, -1) }, ids).rows, { 2318: [100, 12.5, null], 4304: [450, 3, null] });
  const body = (qty) => ({ ...feed, rows: [[2318, '', '', 'Light Leather', 90, 100, 12.5, qty]] });
  for (const qty of [null, undefined, '', 'n/a']) assert.deepEqual(parseFeed(body(qty), ids).rows, { 2318: [100, 12.5, null] });
  assert.deepEqual(parseFeed(body('22'), ids).rows, { 2318: [100, 12.5, 22] });
});

test('feed: a missing field is an error', () => {
  assert.throws(() => parseFeed({ ...feed, fields: ['id', 'bkey', 'mkt'] }, ids), /sold_per_day/);
  assert.throws(() => parseFeed(null, ids), /no id/);
});

test('sample prices: from vendor prices, deterministic, no vendor-only items', () => {
  const a = samplePrices(items, 5), b = samplePrices(items, 5);
  assert.deepEqual(a, b);
  assert.equal(a.sample, true);
  assert.equal(a.rows[25], undefined);
  assert.equal(a.rows[2318][0] % 15, 0);
  assert.ok(Number.isInteger(a.rows[2318][2]));
});

test('source: one read an hour, with the tool User-Agent', async () => {
  let calls = 0, t = 0, agent;
  const fetchImpl = async (url, opts) => { calls++; agent = opts.headers['User-Agent']; return answer(feed)(); };
  const get = createPriceSource({ items, fetchImpl, now: () => t });
  await Promise.all([get(), get()]);
  t = 59 * 60 * 1000;
  assert.equal((await get()).rows[4304][0], 450);
  assert.equal(calls, 1);
  assert.equal(agent, USER_AGENT);
  t = 60 * 60 * 1000;
  await get();
  assert.equal(calls, 2);
});

test('source: a failure keeps the last good prices', async () => {
  let t = 0, fail = false;
  const fetchImpl = async () => (fail ? answer(null, false)() : answer(feed)());
  const get = createPriceSource({ items, fetchImpl, now: () => t, log: () => {} });
  await get();
  fail = true;
  t = 2 * 3600 * 1000;
  const prices = await get();
  assert.equal(prices.sample, false);
  assert.equal(prices.ts, 1797000000000);
});

test('source: a failed read blocks any retry for one hour', async () => {
  let calls = 0, t = 0;
  const fetchImpl = async () => { calls++; throw new Error('offline'); };
  const get = createPriceSource({ items, fetchImpl, now: () => t, log: () => {} });
  await get();
  t = 59 * 60 * 1000;
  await get();
  assert.equal(calls, 1);
  t = 60 * 60 * 1000;
  await get();
  assert.equal(calls, 2);
});

test('source: a failure with nothing good falls back to the sample prices', async () => {
  const fetchImpl = async () => { throw new Error('offline'); };
  const prices = await createPriceSource({ items, fetchImpl, log: () => {} })();
  assert.equal(prices.sample, true);
});

test('source: --sample never calls out', async () => {
  const fetchImpl = async () => { throw new Error('must not be called'); };
  const prices = await createPriceSource({ items, sample: true, fetchImpl })();
  assert.equal(prices.sample, true);
});

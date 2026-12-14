import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../server.mjs';

let server, base;
before(async () => {
  server = createApp({ sample: true, fetchImpl: async () => { throw new Error('no outside call'); } });
  await new Promise((resolve) => server.listen(0, resolve));
  base = `http://localhost:${server.address().port}`;
});
after(() => server.close());

test('endpoint on --sample: mobs, items, sample prices of our items, the house', async () => {
  const res = await fetch(`${base}/api/board`);
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.prices.sample, true);
  assert.ok(body.mobs.length > 100);
  assert.ok(Object.keys(body.prices.rows).every((id) => id in body.items));
  assert.equal(body.house.label, 'EU · Horde · Normal');
});

test('serves the page and its modules, nothing outside public/', async () => {
  const page = await fetch(`${base}/`);
  assert.equal(page.status, 200);
  assert.match(await page.text(), /href="https:\/\/umbralmarket\.com\/forever"[^>]*>Data by Umbral Market</); // FR-01 credit
  assert.match((await fetch(`${base}/profit.mjs`)).headers.get('content-type'), /javascript/);
  assert.equal((await fetch(`${base}/..%2fserver.mjs`)).status, 404);
  assert.equal((await fetch(`${base}/%E0%A4%A`)).status, 404);
  assert.equal((await fetch(`${base}/api/board`, { method: 'POST' })).status, 405);
});

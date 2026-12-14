// The price feed of the EU Horde Normal auction house (Umbral Market, free, no key), server side only.
// Its terms: one request per house per hour, a User-Agent naming the tool, a visible credit, no republishing
// (so only the items of our own data leave this server).
export const FEED_URL = 'https://umbralmarket.com/api/forever/v1/items?region=eu&set=B&faction=horde';
export const USER_AGENT = 'selo-farm-ticker/1.0 (local tool)';
const HOUR = 3600 * 1000;

// Umbral's compact answer -> { ts (ms), sample: false, rows: { id: [market, soldPerDay, stock (null: unknown)] } }, plain items of ours only.
export function parseFeed(body, ids) {
  const at = Object.fromEntries((body?.fields ?? []).map((f, i) => [f, i]));
  for (const field of ['id', 'bkey', 'mkt', 'sold_per_day']) {
    if (!(field in at)) throw new Error(`price feed: no ${field} field`);
  }
  if (!Number.isFinite(body.ts) || !Array.isArray(body.rows)) throw new Error('price feed: no ts or rows');
  const rows = {};
  for (const r of body.rows) {
    const id = r[at.id];
    if (r[at.bkey] !== '' || !ids.has(id)) continue; // a variant (« of the Bear ») keeps its own price
    const stock = parseFloat(r[at.qty]); // shown only: a feed without it still gives the prices
    rows[id] = [Math.round(Number(r[at.mkt]) || 0), Number(r[at.sold_per_day]) || 0, Number.isFinite(stock) ? stock : null];
  }
  return { ts: body.ts * 1000, sample: false, rows };
}

// Synthetic prices from vendor prices, deterministic per item: never a copy of the feed.
export function samplePrices(items, now) {
  const rows = {};
  for (const [id, [, vendor, vendorOnly]] of Object.entries(items)) {
    if (vendorOnly) continue;
    const hash = Math.imul(Number(id), 2654435761) >>> 0;
    rows[id] = [Math.max(vendor, 1) * (2 + (hash % 7)), hash % 41, hash % 503];
  }
  return { ts: now, sample: true, rows };
}

// get() -> the prices: read at most once an hour; on failure the last good ones, else the sample ones.
export function createPriceSource({ items, sample = false, fetchImpl = fetch, now = Date.now, timeoutMs = 15000, log = console.warn }) {
  const ids = new Set(Object.keys(items).map(Number));
  let lastGood = null, triedAt = -Infinity, inflight = null;
  const refresh = async () => {
    triedAt = now();
    try {
      const res = await fetchImpl(FEED_URL, { headers: { 'User-Agent': USER_AGENT }, signal: AbortSignal.timeout(timeoutMs) });
      if (!res.ok) throw new Error(`price feed: HTTP ${res.status}`);
      lastGood = parseFeed(await res.json(), ids);
    } catch (err) {
      log(`farm-ticker: prices not refreshed (${err.message}); ${lastGood ? 'last good prices kept' : 'sample prices'}`);
    }
  };
  return async function get() {
    if (sample) return samplePrices(items, now());
    if (now() - triedAt >= HOUR) {
      inflight ??= refresh().finally(() => { inflight = null; });
      await inflight;
    } else if (inflight) await inflight;
    return lastGood ?? samplePrices(items, now());
  };
}

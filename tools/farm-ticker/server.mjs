// The farm ticker: serves public/ and GET /api/board (mobs, items, prices). `--sample`: sample prices, no outside call.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { readFileSync } from 'node:fs';
import { extname, join, normalize, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createPriceSource } from './prices.mjs';

const ROOT = fileURLToPath(new URL('.', import.meta.url));
const PUBLIC = join(ROOT, 'public');
const TYPES = { '.html': 'text/html; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8' };
const HOUSE = { label: 'EU · Horde · Normal', inferred: true };

export function createApp({ sample = false, fetchImpl } = {}) {
  const farm = JSON.parse(readFileSync(join(ROOT, 'data', 'farm.json'), 'utf8'));
  const getPrices = createPriceSource({ items: farm.items, sample, fetchImpl });
  return createServer(async (req, res) => {
    const path = new URL(req.url, 'http://localhost').pathname;
    if (req.method !== 'GET') return send(res, 405, 'text/plain', 'Method not allowed');
    if (path === '/api/board') {
      const prices = await getPrices();
      return send(res, 200, 'application/json', JSON.stringify({ house: HOUSE, prices, mobs: farm.mobs, items: farm.items }));
    }
    try {
      const file = normalize(join(PUBLIC, path === '/' ? 'index.html' : decodeURIComponent(path)));
      if (!file.startsWith(PUBLIC + sep) || !TYPES[extname(file)]) return send(res, 404, 'text/plain', 'Not found');
      send(res, 200, TYPES[extname(file)], await readFile(file));
    } catch {
      send(res, 404, 'text/plain', 'Not found');
    }
  });
}

function send(res, status, type, body) {
  res.writeHead(status, { 'Content-Type': type, 'Cache-Control': 'no-cache' });
  res.end(body);
}

if (import.meta.main) {
  const sample = process.argv.includes('--sample');
  const port = Number(process.env.PORT) || 4310;
  createApp({ sample }).listen(port, () => console.log(`farm-ticker on http://localhost:${port}${sample ? ' (sample prices)' : ''}`));
}

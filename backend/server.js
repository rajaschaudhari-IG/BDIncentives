// CF Incentive backend: runs the fixed incentive queries against ClickHouse.
// Every secret comes from environment variables set in Render. Nothing secret lives in this repo.
import express from 'express';
import { readFileSync } from 'node:fs';
import { timingSafeEqual } from 'node:crypto';

const {
  PORT = 10000,
  CLICKHOUSE_URL,          // e.g. https://host:8443
  CLICKHOUSE_USER,
  CLICKHOUSE_PASSWORD,
  CLICKHOUSE_DATABASE = 'impactguru',
  API_TOKEN,               // shared admin token; the frontend sends it as "Authorization: Bearer <token>"
  ALLOWED_ORIGINS = '',    // comma separated, e.g. https://<user>.github.io
} = process.env;

// Only these named queries can run. The browser never sends SQL.
const QUERIES = Object.fromEntries(['bd', 'camp', 'rev'].map(n =>
  [n, readFileSync(new URL(`./queries/${n}.sql`, import.meta.url), 'utf8')]));

const origins = ALLOWED_ORIGINS.split(',').map(s => s.trim()).filter(Boolean);
const app = express();

app.use((req, res, next) => {
  const o = req.headers.origin;
  if (o && origins.includes(o)) {
    res.set('Access-Control-Allow-Origin', o);
    res.set('Vary', 'Origin');
    res.set('Access-Control-Allow-Headers', 'Authorization, Content-Type');
  }
  if (req.method === 'OPTIONS') return res.sendStatus(204);
  next();
});

app.get('/health', (_req, res) => res.json({ ok: true }));

function authorized(req) {
  if (!API_TOKEN) return false;
  const got = Buffer.from((req.headers.authorization || '').replace(/^Bearer /, ''));
  const want = Buffer.from(API_TOKEN);
  return got.length === want.length && timingSafeEqual(got, want);
}

// GET /api/query/bd?month=2026-11
app.get('/api/query/:name', async (req, res) => {
  if (!authorized(req)) return res.status(401).json({ error: 'unauthorized' });
  const sql = QUERIES[req.params.name];
  if (!sql) return res.status(404).json({ error: 'unknown query' });
  const month = String(req.query.month || '');
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(month)) return res.status(400).json({ error: 'month must be YYYY-MM' });
  if (!CLICKHOUSE_URL) return res.status(503).json({ error: 'ClickHouse is not configured' });
  try {
    const r = await fetch(`${CLICKHOUSE_URL}/?database=${encodeURIComponent(CLICKHOUSE_DATABASE)}&default_format=JSON&readonly=1`, {
      method: 'POST',
      headers: {
        'X-ClickHouse-User': CLICKHOUSE_USER || 'default',
        'X-ClickHouse-Key': CLICKHOUSE_PASSWORD || '',
      },
      body: sql.replaceAll('{M}', `${month}-01`),
    });
    const text = await r.text();
    if (!r.ok) return res.status(502).json({ error: 'query failed', detail: text.slice(0, 500) });
    res.json(JSON.parse(text).data);
  } catch (e) {
    res.status(502).json({ error: 'query failed', detail: String(e.message || e) });
  }
});

app.listen(PORT, () => console.log(`listening on ${PORT}`));

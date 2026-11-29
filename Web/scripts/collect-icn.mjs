// Collects Incheon International Airport scheduled passenger flights (data.go.kr 15114085,
// B551177/StatusOfPaxFltSched) for the current season and archives them to Web/sources/icn/<date>.json.gz.
// Usage: node Web/scripts/collect-icn.mjs 2026-11-29
// The service key is read from $KAC_KEY or ~/.config/kalradar/kac.key (same data.go.kr key) and never written to the repo.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const date = process.argv[2];
if (!/^\d{4}-\d{2}-\d{2}$/.test(date || '')) throw new Error('usage: collect-icn.mjs YYYY-MM-DD');
const key = (process.env.KAC_KEY || fs.readFileSync(path.join(os.homedir(), '.config/kalradar/kac.key'), 'utf8')).trim();
const base = 'https://apis.data.go.kr/B551177/StatusOfPaxFltSched';
const ROWS = 1000;
const MAX_CALLS = 20;     // safety cap per run (development quota is 500/day)
let calls = 0;

async function page(op, pageNo) {
  if (++calls > MAX_CALLS) throw new Error(`call cap ${MAX_CALLS} reached`);
  const res = await fetch(`${base}/${op}?serviceKey=${key}&type=json&numOfRows=${ROWS}&pageNo=${pageNo}`, {signal: AbortSignal.timeout(60000)});
  const json = await res.json().catch(() => null);
  const body = json?.response?.body;
  if (!res.ok || json?.response?.header?.resultCode !== '00' || !body) {
    throw new Error(`${op} page ${pageNo}: ${JSON.stringify(json?.OpenAPI_ServiceResponse?.cmmMsgHeader || json?.response?.header || res.status)}`);
  }
  const items = body.items?.item ?? body.items ?? [];
  return {total: body.totalCount, items: Array.isArray(items) ? items : [items]};
}
async function all(op) {
  const first = await page(op, 1);
  const items = [...first.items];
  for (let p = 2; p <= Math.ceil(first.total / ROWS); p++) items.push(...(await page(op, p)).items);
  if (items.length !== first.total) throw new Error(`${op}: got ${items.length} of ${first.total}`);
  return items;
}

const departures = await all('getPaxFltSchedDeparturesDeOdp');
const arrivals = await all('getPaxFltSchedArrivalsDeOdp');
const out = path.join(root, 'sources/icn', `${date}.json.gz`);
fs.mkdirSync(path.dirname(out), {recursive: true});
fs.writeFileSync(out, zlib.gzipSync(JSON.stringify({source: base, collectedAt: new Date().toISOString(), departures, arrivals})));
console.log(`departures ${departures.length}, arrivals ${arrivals.length}, ${calls} calls -> ${path.relative(root, out)}`);

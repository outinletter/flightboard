// Collects the Korea Airports Corporation published flight schedule (data.go.kr B551178/flight-schedule)
// for one date and archives the raw items to Web/sources/kac/<date>.json.gz.
// Usage: node Web/scripts/collect-kac.mjs 2026-11-28 [dom,int]
// The service key is read from $KAC_KEY or ~/.config/kalradar/kac.key and is never written into the repo.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const date = process.argv[2];
if (!/^\d{4}-\d{2}-\d{2}$/.test(date || '')) throw new Error('usage: collect-kac.mjs YYYY-MM-DD');
const key = (process.env.KAC_KEY || fs.readFileSync(path.join(os.homedir(), '.config/kalradar/kac.key'), 'utf8')).trim();
const base = 'https://apis.data.go.kr/B551178/flight-schedule';
const ROWS = 100;          // the gateway rejects larger pages
const MAX_CALLS = 80;      // safety cap per run (daily quota is 5,000)
let calls = 0;

async function page(op, pageNo) {
  if (++calls > MAX_CALLS) throw new Error(`call cap ${MAX_CALLS} reached`);
  const url = `${base}/${op}?serviceKey=${key}&pageNo=${pageNo}&numOfRows=${ROWS}&type=json&schDate=${date.replaceAll('-', '')}`;
  const res = await fetch(url, {signal: AbortSignal.timeout(30000)});
  const json = await res.json().catch(() => null);
  const body = json?.response?.body;
  if (!res.ok || json?.response?.header?.resultCode !== '00' || !body) {
    throw new Error(`${op} page ${pageNo}: ${JSON.stringify(json?.OpenAPI_ServiceResponse?.cmmMsgHeader || json?.response?.header || res.status)}`);
  }
  const item = body.items?.item ?? [];
  return {total: body.totalCount, items: Array.isArray(item) ? item : [item]};
}

async function all(op) {
  const first = await page(op, 1);
  const items = [...first.items];
  const pages = Math.ceil(first.total / ROWS);
  for (let p = 2; p <= pages; p++) items.push(...(await page(op, p)).items);
  if (items.length !== first.total) throw new Error(`${op}: got ${items.length} of ${first.total}`);
  return items;
}

const ops = (process.argv[3] || 'dom,int').split(',');
const dom = ops.includes('dom') ? await all('dom') : [];
const int = ops.includes('int') ? await all('int') : [];
const out = path.join(root, 'sources/kac', `${date}.json.gz`);
fs.mkdirSync(path.dirname(out), {recursive: true});
fs.writeFileSync(out, zlib.gzipSync(JSON.stringify({source: base, schDate: date, collectedAt: new Date().toISOString(), dom, int})));
console.log(`dom ${dom.length}, int ${int.length}, ${calls} calls -> ${path.relative(root, out)}`);

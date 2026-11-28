import {readFileSync, writeFileSync, readdirSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {resolve} from 'node:path';
import {gunzipSync} from 'node:zlib';

// Input: every Web/sources/kac/*.json.gz written by collect-kac.mjs (Korea Airports Corporation published schedule).
// Output: Shared/radar.json timetable — Korean domestic flights (all times KST) for airlines without their own official source.
// International records carry a single time per flight, so they are not imported.
// Usage: node Web/scripts/import-kac.mjs
const root = fileURLToPath(new URL('../../', import.meta.url));
const dir = resolve(root, 'Web/sources/kac');
const files = readdirSync(dir).filter(f => f.endsWith('.json.gz')).sort();
if (!files.length) throw Error('No archives in Web/sources/kac');
const path = resolve(root, 'Shared/radar.json'), config = JSON.parse(readFileSync(path, 'utf8'));
const official = new Set((config.timetable?.sources || []).map(s => s.airline).filter(a => a !== 'KAC'));
const dayKeys = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const hhmm = s => { if (!/^([01]\d|2[0-3])[0-5]\d$/.test(s)) throw Error('Bad time: ' + s); return s.slice(0, 2) + ':' + s.slice(2); };
const flights = new Map(), airlines = {}, cities = {};
let latest = '', skipped = 0;
for (const file of files) {
  const archive = JSON.parse(gunzipSync(readFileSync(resolve(dir, file))).toString('utf8'));
  if (archive.collectedAt.slice(0, 10) > latest) latest = archive.collectedAt.slice(0, 10);
  for (const r of archive.dom) {
    const m = /^([A-Z0-9]{2})(\d{1,4})$/.exec(r.domesticNum);
    if (!m) throw Error('Bad flight number: ' + r.domesticNum);
    const a = m[1];
    if (official.has(a) || r.flightPurpose !== '여객기') { skipped++; continue; }
    const days = dayKeys.map((k, i) => r['domestic' + k] === 'Y' ? i + 1 : '').join('');
    const from = r.domesticStdate.slice(0, 10), to = r.domesticEddate.slice(0, 10);
    if (!days || to < from) { skipped++; continue; }
    const dep = hhmm(r.domesticStartTime), arr = hhmm(r.domesticArrivalTime);
    const entry = {a, n: m[2], o: r.startcityCode, d: r.arrivalcityCode, dep, depOff: 540, arr, arrOff: 540, arrDay: arr < dep ? 1 : 0, days, eq: null, from, to};
    flights.set(JSON.stringify(entry), entry);
    airlines[a] = [r.airlineEnglish, r.airlineKorean];
    cities[r.startcityCode] = r.startcity; cities[r.arrivalcityCode] = r.arrivalcity;
  }
}
const list = [...flights.values()].sort((x, y) => x.o.localeCompare(y.o) || x.dep.localeCompare(y.dep) || x.a.localeCompare(y.a) || x.n.localeCompare(y.n) || x.from.localeCompare(y.from));
const missing = Object.keys(cities).filter(c => !config.airports[c]);
if (missing.length) throw Error('Add city names to Shared/radar.json airports: ' + missing.map(c => c + '(' + cities[c] + ')').join(' '));
for (const [code, names] of Object.entries(airlines)) if (!config.airlines[code]) config.airlines[code] = names;
config.airlines.KAC ??= ['KOREA AIRPORTS CORPORATION', '한국공항공사'];
const sources = (config.timetable.sources || []).filter(s => s.airline !== 'KAC');
sources.push({airline: 'KAC', collectedAt: latest, url: 'https://www.data.go.kr/', note: '한국공항공사 공개 운항 스케줄(공공데이터포털) · 국내선 · ' + Object.keys(airlines).sort().join(' ')});
const kac = new Set(Object.keys(airlines));
const kept = config.timetable.flights.filter(f => !kac.has(f.a));
config.timetable = {sources: sources.sort((x, y) => x.airline.localeCompare(y.airline)), flights: [...kept, ...list]};
writeFileSync(path, JSON.stringify(config, null, 1) + '\n');
console.log(JSON.stringify({archives: files.length, flights: list.length, skipped, airlines: Object.keys(airlines).sort()}));

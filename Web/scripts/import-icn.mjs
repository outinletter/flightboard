import {readFileSync, writeFileSync, readdirSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {resolve} from 'node:path';
import {gunzipSync} from 'node:zlib';

// Input: the newest Web/sources/icn/*.json.gz written by collect-icn.mjs (Incheon Airport scheduled passenger flights).
// Output: Shared/radar.json timetable — one-sided entries with only the Incheon time (departures: dep, arrivals: arr).
// Operating (Master) flights only; airlines that have their own official two-sided source (KE) and domestic routes
// (covered by the Korea Airports Corporation import) are skipped. The other airport's time is never guessed.
// Usage: node Web/scripts/import-icn.mjs
const root = fileURLToPath(new URL('../../', import.meta.url));
const dir = resolve(root, 'Web/sources/icn');
const file = readdirSync(dir).filter(f => f.endsWith('.json.gz')).sort().pop();
if (!file) throw Error('No archives in Web/sources/icn');
const archive = JSON.parse(gunzipSync(readFileSync(resolve(dir, file))).toString('utf8'));
const path = resolve(root, 'Shared/radar.json'), config = JSON.parse(readFileSync(path, 'utf8'));

// English names for airlines not yet in the config (the API gives Korean names only).
const AIRLINE_EN = {
  '3U': 'SICHUAN AIRLINES', '5J': 'CEBU PACIFIC', '8M': 'MYANMAR AIRWAYS INTERNATIONAL', '9C': 'SPRING AIRLINES',
  '9G': 'SUN PHU QUOC AIRWAYS', '9H': 'AIR CHANGAN', 'AA': 'AMERICAN AIRLINES', 'AC': 'AIR CANADA', 'AF': 'AIR FRANCE',
  'AI': 'AIR INDIA', 'AK': 'AIRASIA', 'AM': 'AEROMEXICO', 'AS': 'ALASKA AIRLINES', 'AY': 'FINNAIR', 'BI': 'ROYAL BRUNEI AIRLINES',
  'BR': 'EVA AIR', 'C6': 'CENTRUM AIR', 'CA': 'AIR CHINA', 'CI': 'CHINA AIRLINES', 'CX': 'CATHAY PACIFIC',
  'CZ': 'CHINA SOUTHERN AIRLINES', 'DL': 'DELTA AIR LINES', 'DV': 'SCAT AIRLINES', 'EK': 'EMIRATES', 'ET': 'ETHIOPIAN AIRLINES',
  'EY': 'ETIHAD AIRWAYS', 'FM': 'SHANGHAI AIRLINES', 'GA': 'GARUDA INDONESIA', 'GS': 'TIANJIN AIRLINES', 'HH': 'QANOT SHARQ',
  'HU': 'HAINAN AIRLINES', 'HX': 'HONG KONG AIRLINES', 'HY': 'UZBEKISTAN AIRWAYS', 'IT': 'TIGERAIR TAIWAN', 'JQ': 'JETSTAR',
  'KC': 'AIR ASTANA', 'KL': 'KLM', 'LH': 'LUFTHANSA', 'LO': 'LOT POLISH AIRLINES', 'M0': 'AERO MONGOLIA', 'MF': 'XIAMEN AIRLINES',
  'MH': 'MALAYSIA AIRLINES', 'MM': 'PEACH AVIATION', 'MU': 'CHINA EASTERN AIRLINES', 'NX': 'AIR MACAU', 'OD': 'BATIK AIR MALAYSIA',
  'OM': 'MIAT MONGOLIAN AIRLINES', 'PR': 'PHILIPPINE AIRLINES', 'QR': 'QATAR AIRWAYS', 'QV': 'LAO AIRLINES', 'QW': 'QINGDAO AIRLINES',
  'SC': 'SHANDONG AIRLINES', 'SK': 'SAS', 'SQ': 'SINGAPORE AIRLINES', 'T5': 'TURKMENISTAN AIRLINES', 'TG': 'THAI AIRWAYS',
  'TK': 'TURKISH AIRLINES', 'TR': 'SCOOT', 'UA': 'UNITED AIRLINES', 'UL': 'SRILANKAN AIRLINES', 'UO': 'HK EXPRESS',
  'VJ': 'VIETJET AIR', 'VN': 'VIETNAM AIRLINES', 'VS': 'VIRGIN ATLANTIC', 'VZ': 'THAI VIETJET AIR', 'YP': 'AIR PREMIA',
  'ZA': 'SKY ANGKOR AIRLINES', 'ZG': 'ZIPAIR', 'ZH': 'SHENZHEN AIRLINES',
};
const AIRLINE_KO = {'9H': '장안항공'};   // the API leaves this one blank
// New airports: [English city, Korean city, region id].
const AIRPORTS = {
  ADD: ['ADDIS ABABA', '아디스아바바', 'ME'], ALA: ['ALMATY', '알마티', 'CA'], ASB: ['ASHGABAT', '아시가바트', 'CA'],
  AUH: ['ABU DHABI', '아부다비', 'ME'], BCN: ['BARCELONA', '바르셀로나', 'EU'], BKI: ['KOTA KINABALU', '코타키나발루', 'SEA'],
  BTH: ['BATAM', '바탐', 'SEA'], BWN: ['BANDAR SERI BEGAWAN', '반다르스리브가완', 'SEA'], CGQ: ['CHANGCHUN', '창춘', 'NEA'],
  CIT: ['SHYMKENT', '쉼켄트', 'CA'], CKG: ['CHONGQING', '충칭', 'NEA'], CMB: ['COLOMBO', '콜롬보', 'SEA'],
  CPH: ['COPENHAGEN', '코펜하겐', 'EU'], CRK: ['CLARK', '클라크', 'SEA'], DOH: ['DOHA', '도하', 'ME'],
  DTW: ['DETROIT', '디트로이트', 'AM'], DXB: ['DUBAI', '두바이', 'ME'], EWR: ['NEWARK', '뉴어크', 'AM'],
  FSZ: ['SHIZUOKA', '시즈오카', 'NEA'], HAK: ['HAIKOU', '하이커우', 'NEA'], HEL: ['HELSINKI', '헬싱키', 'EU'],
  HIJ: ['HIROSHIMA', '히로시마', 'NEA'], HKD: ['HAKODATE', '하코다테', 'NEA'], HPH: ['HAI PHONG', '하이퐁', 'SEA'],
  HRB: ['HARBIN', '하얼빈', 'NEA'], HSG: ['SAGA', '사가', 'NEA'], ISG: ['ISHIGAKI', '이시가키', 'NEA'],
  JMU: ['JIAMUSI', '자무쓰', 'NEA'], JUB: ['JUBA', '주바', 'ME'], KHH: ['KAOHSIUNG', '가오슝', 'NEA'],
  KKJ: ['KITAKYUSHU', '기타큐슈', 'NEA'], KLO: ['KALIBO', '칼리보', 'SEA'], KMI: ['MIYAZAKI', '미야자키', 'NEA'],
  KWE: ['GUIYANG', '구이양', 'NEA'], KWL: ['GUILIN', '구이린', 'NEA'], LYI: ['LINYI', '린이', 'NEA'],
  MDC: ['MANADO', '마나도', 'SEA'], MEL: ['MELBOURNE', '멜버른', 'OC'], MEX: ['MEXICO CITY', '멕시코시티', 'AM'],
  MSP: ['MINNEAPOLIS', '미니애폴리스', 'AM'], MTY: ['MONTERREY', '몬테레이', 'AM'], MUC: ['MUNICH', '뮌헨', 'EU'],
  MYJ: ['MATSUYAMA', '마쓰야마', 'NEA'], NGB: ['NINGBO', '닝보', 'NEA'], NQZ: ['ASTANA', '아스타나', 'CA'],
  PKX: ['BEIJING DAXING', '베이징 다싱', 'NEA'], SAI: ['SIEM REAP', '씨엠립', 'SEA'], SDJ: ['SENDAI', '센다이', 'NEA'],
  SHI: ['SHIMOJISHIMA', '시모지시마', 'NEA'], SJW: ['SHIJIAZHUANG', '스자좡', 'NEA'], SLC: ['SALT LAKE CITY', '솔트레이크시티', 'AM'],
  SPN: ['SAIPAN', '사이판', 'OC'], SYX: ['SANYA', '싼야', 'NEA'], TAG: ['BOHOL', '보홀', 'SEA'],
  TAK: ['TAKAMATSU', '다카마쓰', 'NEA'], TAS: ['TASHKENT', '타슈켄트', 'CA'], TFU: ['CHENGDU TIANFU', '청두 톈푸', 'NEA'],
  TKS: ['TOKUSHIMA', '도쿠시마', 'NEA'], TNA: ['JINAN', '지난', 'NEA'], URC: ['URUMQI', '우루무치', 'NEA'],
  VTE: ['VIENTIANE', '비엔티안', 'SEA'], WAW: ['WARSAW', '바르샤바', 'EU'], WEH: ['WEIHAI', '웨이하이', 'NEA'],
  WNZ: ['WENZHOU', '원저우', 'NEA'], WRO: ['WROCLAW', '브로츠와프', 'EU'], WUS: ['WUYISHAN', '우이산', 'NEA'],
  WUX: ['WUXI', '우시', 'NEA'], YGJ: ['YONAGO', '요나고', 'NEA'], YIH: ['YICHANG', '이창', 'NEA'],
  YNT: ['YANTAI', '옌타이', 'NEA'], YNZ: ['YANCHENG', '옌청', 'NEA'], YTY: ['YANGZHOU', '양저우', 'NEA'],
};

const KR = new Set((config.regions.find(r => r.id === 'KR') || {airports: []}).airports);
const official = new Set(config.timetable.sources.map(s => s.airline).filter(a => a.length === 2));   // e.g. KE
const dayKeys = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
const hhmm = s => { if (!/^([01]\d|2[0-3])[0-5]\d$/.test(s)) throw Error('Bad time: ' + s); return s.slice(0, 2) + ':' + s.slice(2); };
const ymd = s => { if (!/^\d{8}$/.test(s)) throw Error('Bad date: ' + s); return s.slice(0, 4) + '-' + s.slice(4, 6) + '-' + s.slice(6); };
const flights = new Map(), airlines = {};
let skipped = 0;
for (const [side, items] of [['dep', archive.departures], ['arr', archive.arrivals]]) {
  for (const r of items) {
    const m = /^([A-Z0-9]{2})(\d{1,4})$/.exec(r.flightid);
    if (!m) throw Error('Bad flight number: ' + r.flightid);
    const a = m[1];
    if (r.codeshare !== 'Master' || official.has(a) || KR.has(r.airportcode)) { skipped++; continue; }
    const days = dayKeys.map((k, i) => r[k] === 'Y' ? i + 1 : '').join('');
    const from = ymd(r.firstdate), to = ymd(r.lastdate);
    if (!days || to < from) { skipped++; continue; }
    const time = hhmm(r.st);
    const entry = side === 'dep'
      ? {a, n: m[2], o: 'ICN', d: r.airportcode, dep: time, depOff: 540, arr: null, arrOff: null, arrDay: 0, days, eq: null, from, to}
      : {a, n: m[2], o: r.airportcode, d: 'ICN', dep: null, depOff: null, arr: time, arrOff: 540, arrDay: 0, days, eq: null, from, to};
    flights.set(JSON.stringify(entry), entry);
    airlines[a] ??= r.airline || AIRLINE_KO[a] || a;
  }
}
for (const [a, ko] of Object.entries(airlines)) {
  if (config.airlines[a]) continue;
  if (!AIRLINE_EN[a]) throw Error('Add an English name for airline ' + a + ' (' + ko + ')');
  config.airlines[a] = [AIRLINE_EN[a], AIRLINE_KO[a] || ko];
}
const used = new Set([...flights.values()].flatMap(f => [f.o, f.d]));
for (const code of used) {
  if (config.airports[code]) continue;
  const info = AIRPORTS[code];
  if (!info) throw Error('Add a name and region for airport ' + code);
  config.airports[code] = [info[0], info[1]];
  const region = config.regions.find(r => r.id === info[2]);
  if (!region) throw Error('Unknown region ' + info[2]);
  if (!region.airports.includes(code)) region.airports.push(code);
}
config.airlines.ICN ??= ['INCHEON AIRPORT CORPORATION', '인천국제공항공사'];
const list = [...flights.values()].sort((x, y) => x.o.localeCompare(y.o) || (x.dep ?? x.arr).localeCompare(y.dep ?? y.arr) || x.a.localeCompare(y.a) || x.n.localeCompare(y.n) || x.from.localeCompare(y.from));
const icnAirlines = new Set(list.map(f => f.a));
const sources = config.timetable.sources.filter(s => s.airline !== 'ICN');
sources.push({airline: 'ICN', collectedAt: archive.collectedAt.slice(0, 10), url: 'https://www.data.go.kr/data/15114085/openapi.do',
  note: '인천국제공항공사 여객기 정기운항편(공공데이터포털) · 인천 출발·도착 시각만 · ' + icnAirlines.size + '개 항공사 국제선'});
const kept = config.timetable.flights.filter(f => !(f.o === 'ICN' && f.arr == null) && !(f.d === 'ICN' && f.dep == null));
config.timetable = {sources: sources.sort((x, y) => x.airline.localeCompare(y.airline)), flights: [...kept, ...list]};
writeFileSync(path, JSON.stringify(config, null, 1) + '\n');
console.log(JSON.stringify({archive: file, flights: list.length, skipped, airlines: icnAirlines.size, newAirports: [...used].filter(c => AIRPORTS[c]).length}));

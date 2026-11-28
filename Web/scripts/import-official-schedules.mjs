import {readFileSync, writeFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {resolve} from 'node:path';
import {gunzipSync} from 'node:zlib';

// Input: an archived response set from an airline's public timetable UI (see Web/sources/<airline>/README.md).
// Output: Shared/radar.json `timetable` — direct, own-operated flights with local times, operating days and validity.
// Usage: node Web/scripts/import-official-schedules.mjs Web/sources/korean-air/2026-10-28.json.gz
const root=fileURLToPath(new URL('../../',import.meta.url));
const file=process.argv[2];
const input=readFileSync(resolve(file));
const archive=JSON.parse((file.endsWith('.gz')?gunzipSync(input):input).toString('utf8'));
const airline='KE';
const dayIndex={monday:1,tuesday:2,wednesday:3,thursday:4,friday:5,saturday:6,sunday:7};
const offset=s=>{if(s.endsWith("Z"))return 0;const m=/([+-])(\d\d):(\d\d)$/.exec(s);if(!m)throw Error('Missing UTC offset: '+s);return (m[1]==='-'?-1:1)*(Number(m[2])*60+Number(m[3]))};
const dayDiff=(a,b)=>Math.round((Date.parse(b.slice(0,10))-Date.parse(a.slice(0,10)))/86400000);
const flights=new Map();let excluded=0;
for(const response of archive.responses){
 if(response.body.code==='DX.39360')continue; // Official "no flights for this route/date" response.
 if(!Array.isArray(response.body.data))throw Error('Missing timetable data: '+response.url);
 for(const itinerary of response.body.data){
  if(itinerary.connectedFlights?.length!==1){excluded++;continue}
  const segment=itinerary.connectedFlights[0],flight=segment.flight;
  if(flight.marketingAirlineCode!==airline||(flight.operatingAirlineCode&&flight.operatingAirlineCode!==airline)){excluded++;continue}
  const dep=flight.departure.dateTime,arr=flight.arrival.dateTime;
  // Without an explicit validity range, keep only the dated flight in the response.
  const from=(segment.validityPeriod?.start||dep).slice(0,10),to=(segment.validityPeriod?.end||dep).slice(0,10);
  const days=segment.operatingDays?.length?segment.operatingDays.map(d=>dayIndex[d]).sort().join(''):String(new Date(dep.slice(0,10)+'T00:00:00Z').getUTCDay()||7);
  if(!/^\d{4}-\d\d-\d\d$/.test(from)||to<from||!/^[1-7]+$/.test(days))throw Error('Invalid validity: '+response.url);
  const entry={a:airline,n:flight.marketingFlightNumber.padStart(3,'0'),o:flight.departure.locationCode,d:flight.arrival.locationCode,
   dep:dep.slice(11,16),depOff:offset(dep),arr:arr.slice(11,16),arrOff:offset(arr),arrDay:dayDiff(dep,arr),days,eq:flight.aircraftCode||null,from,to};
  flights.set(JSON.stringify(entry),entry);
 }
}
if(!flights.size)throw Error('No own-operated flights');
const list=[...flights.values()].sort((x,y)=>x.o.localeCompare(y.o)||x.dep.localeCompare(y.dep)||x.n.localeCompare(y.n)||x.from.localeCompare(y.from));
const path=resolve(root,'Shared/radar.json'),config=JSON.parse(readFileSync(path,'utf8'));
const missing=[...new Set(list.flatMap(f=>[f.o,f.d]))].filter(c=>!config.airports[c]);
if(missing.length)throw Error('Add city names to Shared/radar.json airports: '+missing.join(' '));
const sources=(config.timetable?.sources||[]).filter(s=>s.airline!==airline);
sources.push({airline,collectedAt:archive.collectedAt.slice(0,10),url:'https://www.koreanair.com/flight-status?hl=ko',note:'공식 시간표 조회분(30일 노선 · 대표 조회일 2개) · 시즌 전체 아님'});
const kept=(config.timetable?.flights||[]).filter(f=>f.a!==airline);
config.timetable={sources:sources.sort((x,y)=>x.airline.localeCompare(y.airline)),flights:[...kept,...list]};
writeFileSync(path,JSON.stringify(config,null,1)+'\n');
console.log(JSON.stringify({airline,responses:archive.responses.length,flights:list.length,excluded,airports:new Set(list.flatMap(f=>[f.o,f.d])).size}));

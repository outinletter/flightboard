import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import {fileURLToPath} from 'node:url';
// Verifies the web board: no network APIs, valid script, and timetable logic identical to KALRadar/Flight.swift tests.
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const html=fs.readFileSync(path.join(root,'src/index.html'),'utf8'),worker=fs.readFileSync(path.join(root,'src/worker.js'),'utf8');
const config=JSON.parse(fs.readFileSync(path.join(root,'shared/radar.json'),'utf8'));
const pass=m=>console.log('PASS '+m);

assert.ok(!/\/api\/|fetch\(|XMLHttpRequest|opensky|adsb/i.test(html),'page must not call network APIs');
assert.ok(!/\/api\//.test(worker),'worker must not expose API routes');
pass('no ADS-B or API calls in page and worker');

const script=html.slice(html.indexOf('<script>')+8,html.lastIndexOf('</script>')).replace('/*SHARED_CONFIG*/','{}');
new vm.Script(script);
pass('page script parses');

const logic=script.slice(script.indexOf('// ---- timetable logic'),script.indexOf('// ---- state ----'));
function load(flights){
 const ctx={CONFIG:{regions:[{id:'KR',name:'대한민국',airports:['ICN']},{id:'NEA',name:'동북아시아',airports:['NRT']},{id:'EU',name:'유럽',airports:['LHR']},{id:'ME',name:'중동/아프리카',airports:[]}],airlines:{KE:['KOREAN AIR','대한항공']},timetable:{flights,sources:[]},airports:{ICN:['SEOUL INCHEON','인천'],LHR:['LONDON','런던'],NRT:['TOKYO NARITA','도쿄 나리타']}},Date,Intl,Object,String};
 vm.createContext(ctx);const api=vm.runInContext('const T=CONFIG.timetable,AIRPORTS=CONFIG.airports;'+logic+';({board:(...a)=>JSON.stringify(board(...a)),flightNumbers:(...a)=>JSON.stringify(flightNumbers(...a)),entriesOf:(...a)=>JSON.stringify(entriesOf(...a)),durationMinutes:e=>durationMinutes(JSON.parse(e)),nextDeparture:(e,d)=>nextDeparture(JSON.parse(e),d),activeRegions:()=>JSON.stringify(activeRegions().map(r=>r.id)),seasonLabel:e=>seasonLabel(JSON.parse(e)),periodStatus:(e,t)=>periodStatus(JSON.parse(e),t),scheduleGaps:(e,t)=>JSON.stringify(scheduleGaps(JSON.parse(e),t)),flightTouches:(fn,id)=>flightTouches(fn,regionOf(id)),flightCountIn:id=>flightCountIn(regionOf(id)),aircraftName,aircraftShort,durationText,weeklySummary,timeDifference:e=>timeDifference(JSON.parse(e)),returnFlights:fn=>JSON.stringify(returnFlights(fn)),sameRoute:(fn,d)=>JSON.stringify(sameRouteFlights(fn,d).map(f=>f.a+f.n)),localDate,utcOffset,isoWeekday,airportCodes:JSON.stringify(airportCodes),midnight})',ctx);return {...api,activeRegions:()=>JSON.parse(api.activeRegions()),seasonLabel:e=>api.seasonLabel(JSON.stringify(e)),periodStatus:(e,t)=>api.periodStatus(JSON.stringify(e),t),scheduleGaps:(e,t)=>JSON.parse(api.scheduleGaps(JSON.stringify(e),t)),board:(...a)=>JSON.parse(api.board(...a)),flightNumbers:(...a)=>JSON.parse(api.flightNumbers(...a)),entriesOf:(...a)=>JSON.parse(api.entriesOf(...a)),durationMinutes:e=>api.durationMinutes(JSON.stringify(e)),nextDeparture:(e,d)=>api.nextDeparture(JSON.stringify(e),d),timeDifference:e=>api.timeDifference(JSON.stringify(e)),returnFlights:fn=>JSON.parse(api.returnFlights(fn)),sameRoute:(fn,d)=>JSON.parse(api.sameRoute(fn,d)),airportCodes:JSON.parse(api.airportCodes)}}
const monday={a:'KE',n:'703',o:'ICN',d:'NRT',dep:'09:00',depOff:540,arr:'11:20',arrOff:540,arrDay:0,days:'1',eq:'77W',from:'2026-11-01',to:'2026-12-31'};
const daily={a:'KE',n:'701',o:'ICN',d:'NRT',dep:'07:30',depOff:540,arr:'09:50',arrOff:540,arrDay:0,days:'1234567',eq:null,from:'2026-11-01',to:'2026-11-30'};
const overnight={a:'KE',n:'908',o:'LHR',d:'ICN',dep:'18:50',depOff:0,arr:'16:25',arrOff:540,arrDay:1,days:'1',eq:'77W',from:'2026-10-25',to:'2027-01-31'};

let t=load([monday,daily]);
assert.equal(t.isoWeekday('2026-11-30'),1);assert.equal(t.isoWeekday('2026-11-29'),7);
assert.deepEqual(t.board('ICN','dep','2026-11-30').map(r=>r.flight),['KE701','KE703']);
assert.deepEqual(t.board('ICN','dep','2026-11-29').map(r=>r.flight),['KE701']);
assert.deepEqual(t.board('ICN','dep','2026-12-07').map(r=>r.flight),['KE703']);
pass('departures respect operating days, validity and time order');
t=load([overnight]);
const arr=t.board('ICN','arr','2026-12-01');
assert.deepEqual(arr.map(r=>r.time),['16:25']);assert.equal(arr[0].shift,1);assert.equal(arr[0].other,'LHR');
assert.equal(t.board('ICN','arr','2026-11-30').length,0);
assert.equal(t.board('LHR','dep','2026-11-30')[0].at,t.midnight('2026-11-30')+(18*60+50)*60000);
assert.equal(t.utcOffset('LHR','2026-11-30'),0);
pass('overnight arrivals and UTC+0 airports');
t=load([monday]);
assert.equal(t.localDate('ICN',t.midnight('2026-11-29')+20*3600000),'2026-11-30');
assert.equal(load([monday,daily,overnight]).airportCodes[0],'ICN');
pass('airport local date and busiest-first ordering');
t=load([monday,daily,overnight]);
assert.deepEqual(t.flightNumbers('703'),['KE703']);assert.deepEqual(t.flightNumbers('ke 70'),['KE701','KE703']);
assert.deepEqual(t.flightNumbers('KE0908'),['KE908']);assert.deepEqual(t.flightNumbers('LONDON'),[]);assert.equal(t.entriesOf('KE908')[0].d,'ICN');
assert.equal(t.durationMinutes(monday),140);assert.equal(t.durationMinutes(overnight),755);
assert.equal(t.nextDeparture(monday,'2026-11-28'),'2026-11-30');assert.equal(t.nextDeparture(monday,'2027-01-05'),null);
pass('flight-number lookup, block time and next departure (same cases as Swift)');
const back={a:'KE',n:'704',o:'NRT',d:'ICN',dep:'13:30',depOff:540,arr:'16:00',arrOff:540,arrDay:0,days:'1',eq:'77W',from:'2026-11-01',to:'2026-12-31'};
const other={a:'OZ',n:'102',o:'ICN',d:'NRT',dep:'08:00',depOff:540,arr:'10:20',arrOff:540,arrDay:0,days:'135',eq:null,from:'2026-11-01',to:'2026-12-31'};
t=load([monday,daily,overnight,back,other]);
assert.equal(t.aircraftName('781'),'보잉 787-10');assert.equal(t.aircraftShort('77W'),'B777-300ER');assert.equal(t.aircraftShort('32Q'),'A321neo');assert.equal(t.durationText(140),'2시간20분');assert.equal(t.durationText(55),'55분');assert.equal(t.board('ICN','dep','2026-11-30')[0].dur,140);assert.equal(t.aircraftName(null),null);
assert.equal(t.weeklySummary('1234567'),'매일 (주 7회)');assert.equal(t.weeklySummary('135'),'주 3회 · 월·수·금');
assert.equal(t.timeDifference(overnight),'도착지가 9시간 빠름');assert.equal(t.timeDifference(monday),'시차 없음');
assert.deepEqual(t.returnFlights('KE703'),['KE704']);
assert.deepEqual(t.sameRoute('KE703','2026-12-05'),['OZ102']);assert.deepEqual(t.sameRoute('KE703','2026-11-28'),['KE701','OZ102']);
t=load([monday,overnight]);
assert.deepEqual(t.activeRegions(),['NEA','EU']);assert.equal(t.flightTouches('KE908','KR'),false);assert.equal(t.flightTouches('KE908','EU'),true);assert.equal(t.flightTouches('KE703','EU'),false);assert.equal(t.flightCountIn('EU'),1);
pass('region filter (same cases as Swift)');
{const depOnly={a:'OZ',n:'132',o:'ICN',d:'FUK',dep:'06:10',depOff:540,arr:null,arrOff:null,arrDay:0,days:'1234567',eq:null,from:'2026-10-25',to:'2027-03-27'};
 const arrOnly={a:'VN',n:'440',o:'CXR',d:'ICN',dep:null,depOff:null,arr:'04:25',arrOff:540,arrDay:0,days:'1',eq:null,from:'2026-10-25',to:'2027-03-27'};
 const u=load([depOnly,arrOnly]);
 assert.deepEqual(u.board('ICN','dep','2026-11-30').map(r=>r.flight),['OZ132']);assert.deepEqual(u.board('ICN','arr','2026-11-30').map(r=>r.flight),['VN440']);
 assert.equal(u.board('ICN','arr','2026-12-01').length,0);assert.equal(u.board('FUK','arr','2026-11-30').length,0);assert.equal(u.board('CXR','dep','2026-11-30').length,0);
 assert.equal(u.durationMinutes(depOnly),null);assert.equal(u.timeDifference(depOnly),'알 수 없음');assert.equal(u.utcOffset('ICN','2026-11-30'),540);
 pass('one-sided Incheon entries: only on the Incheon side (same cases as Swift)');}
{const w={...monday,n:'781',d:'NRT',days:'1234567',from:'2026-10-25',to:'2026-12-16'},s={...w,from:'2027-03-28',to:'2027-10-30'};
assert.equal(t.seasonLabel(w),'2026 동계');assert.equal(t.seasonLabel(s),'2027 하계');assert.equal(t.seasonLabel(daily),'2026 동계');
assert.equal(t.periodStatus(w,'2026-11-29'),'current');assert.equal(t.periodStatus(s,'2026-11-29'),'upcoming');assert.equal(t.periodStatus(w,'2027-01-05'),'ended');
assert.deepEqual(t.scheduleGaps([w,s],'2026-11-29'),[{from:'2026-12-17',to:'2027-03-27'}]);assert.deepEqual(t.scheduleGaps([w,s],'2027-04-01'),[]);
pass('schedule periods: season label, status and uncollected gaps (same cases as Swift)');}
pass('aircraft names, weekly frequency, time difference, return and same-route flights (same cases as Swift)');
assert.ok(/airlineName\(r\.airline\)/.test(script)&&/airline:f\.a/.test(script),'rows show and search airline names');
assert.ok(/openDetail\(/.test(script)&&/passedToggle/.test(script),'rows open flight detail; past flights collapse');
assert.ok(/optgroup/.test(script)&&/CONFIG\.regions/.test(script),'airport list is grouped by region');
pass('airline names on rows and airport list grouped by region');
assert.ok(/board\.style/.test(script)&&/classList\.toggle\('classic'/.test(script)&&/body\.classic/.test(html),'classic board style toggles and persists');
pass('classic board style (one-line rows, yellow destination)');
assert.ok(/airlineId/.test(script)&&/tabAirline/.test(html)&&/r\.airline===airlineId/.test(script),'board and lookup filter by airline');
pass('filter sheet with region and airline tabs');

const inRegion=new Set(config.regions.flatMap(r=>r.airports));assert.equal(Object.keys(config.airports).filter(a=>!inRegion.has(a)).length,0,'every airport needs a region');
const missing=config.timetable.flights.filter(f=>!config.airports[f.o]||!config.airports[f.d]);
assert.equal(missing.length,0,'every airport needs a city name');
pass('bundled timetable: '+config.timetable.flights.length+' flights, all airports named');

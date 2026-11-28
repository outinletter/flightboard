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
 const ctx={CONFIG:{timetable:{flights,sources:[]},airports:{ICN:['SEOUL INCHEON','인천'],LHR:['LONDON','런던'],NRT:['TOKYO NARITA','도쿄 나리타']}},Date,Intl,Object,String};
 vm.createContext(ctx);const api=vm.runInContext('const T=CONFIG.timetable,AIRPORTS=CONFIG.airports;'+logic+';({board:(...a)=>JSON.stringify(board(...a)),localDate,utcOffset,isoWeekday,airportCodes:JSON.stringify(airportCodes),midnight})',ctx);return {...api,board:(...a)=>JSON.parse(api.board(...a)),airportCodes:JSON.parse(api.airportCodes)}}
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
assert.ok(/airlineName\(r\.airline\)/.test(script)&&/airline:f\.a/.test(script),'rows show and search airline names');
assert.ok(/optgroup/.test(script)&&/'국내 공항'/.test(script),'airport list groups Korean airports');
pass('airline names on rows and grouped airport list');

const missing=config.timetable.flights.filter(f=>!config.airports[f.o]||!config.airports[f.d]);
assert.equal(missing.length,0,'every airport needs a city name');
pass('bundled timetable: '+config.timetable.flights.length+' flights, all airports named');

// Static host for the flight board. No API routes: the timetable is embedded in the page.
const html=/*HTML_DOCUMENT*/;
const appIcon='/*APP_ICON_BASE64*/';
const config=/*SHARED_CONFIG*/;
const security={'X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer','Permissions-Policy':'geolocation=(), camera=(), microphone=()'};
export default {async fetch(request){
 const url=new URL(request.url);
 if(request.method!=='GET'&&request.method!=='HEAD')return new Response('Method not allowed',{status:405});
 if(url.pathname==='/'||url.pathname==='/privacy')return new Response(html,{headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-cache',...security}});
 if(url.pathname==='/sw.js')return new Response(`const CACHE='kalradar-${config.version}-${config.build}';self.addEventListener('install',e=>e.waitUntil(caches.open(CACHE).then(c=>c.addAll(['/','/app-icon.png'])).then(()=>self.skipWaiting())));self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(n=>n!==CACHE).map(n=>caches.delete(n)))).then(()=>self.clients.claim())));self.addEventListener('fetch',e=>{if(e.request.method==='GET')e.respondWith(caches.match(e.request).then(r=>r||fetch(e.request)))});`,{headers:{'Content-Type':'text/javascript','Cache-Control':'no-cache',...security}});
 if(['/favicon.ico','/app-icon.png','/apple-touch-icon.png'].includes(url.pathname))return new Response(Uint8Array.from(atob(appIcon),c=>c.charCodeAt(0)),{headers:{'Content-Type':'image/png','Cache-Control':'public, max-age=86400'}});
 return new Response('Not found',{status:404});
}};

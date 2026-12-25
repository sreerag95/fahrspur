// Checks the junction help and the aerial photos on real city routes all over Germany.
import {chromium} from 'playwright-core';import http from 'http';import fs from 'fs';
const T={html:'text/html',js:'text/javascript',woff2:'font/woff2',png:'image/png'};
http.createServer((q,r)=>{const f='Fahrspur/web/'+(q.url.split('?')[0].slice(1)||'index.html');if(!fs.existsSync(f)){r.writeHead(404);return r.end()}r.writeHead(200,{'content-type':T[f.split('.').pop()]||'application/octet-stream'});r.end(fs.readFileSync(f))}).listen(8123);
const C={Frankfurt:[[8.6638,50.1068],[8.7010,50.1130]],Muenchen:[[11.5581,48.1405],[11.5880,48.1270]],Berlin:[[13.3695,52.5250],[13.4130,52.5010]],Koeln:[[6.9590,50.9430],[6.9390,50.9230]],Hamburg:[[10.0060,53.5530],[9.9650,53.5500]],Stuttgart:[[9.1810,48.7830],[9.1600,48.7690]],Leipzig:[[12.3820,51.3450],[12.3560,51.3300]],Nuernberg:[[11.0820,49.4460],[11.0600,49.4560]],Hannover:[[9.7420,52.3770],[9.7180,52.3660]],Dresden:[[13.7320,51.0400],[13.7560,51.0610]],Mannheim:[[8.4690,49.4790],[8.4870,49.4920]],Wuerzburg:[[9.9350,49.8010],[9.9200,49.7880]],Mainz:[[8.2590,50.0010],[8.2740,49.9930]],Erfurt:[[11.0380,50.9720],[11.0150,50.9830]],Magdeburg:[[11.6270,52.1300],[11.6400,52.1420]],Rostock:[[12.1310,54.0780],[12.1000,54.0880]],Saarbruecken:[[6.9910,49.2410],[7.0050,49.2300]]};
fs.mkdirSync('cities',{recursive:true});
const b=await chromium.launch({channel:'chrome',args:['--disable-web-security','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
const c=await b.newContext({viewport:{width:402,height:874},deviceScaleFactor:2,userAgent:'Fahrspur/2.7 (private navigation app, test)'}),g=await c.newPage();
g.on('pageerror',e=>console.log('PAGE ERROR',String(e).slice(0,300)));g.on('requestfailed',r=>/GetMap/.test(r.url())&&console.log('photo failed',r.url().split('?')[0],r.failure()?.errorText));g.on('response',async r=>{if(/GetMap/.test(r.url())&&!/image/.test(r.headers()['content-type']||''))console.log('photo answer',r.status(),r.url().split('?')[0],(await r.text().catch(()=>'')).slice(0,220).replace(/\s+/g,' '))});
await g.goto('http://localhost:8123/index.html');await g.waitForTimeout(4000);
const only=process.argv[2]?.split(',');
for(const[n,[a,z]]of Object.entries(C)){if(only&&!only.includes(n))continue;console.log('\n=== '+n);
 const o=await Promise.race([g.evaluate(async([n,a,z])=>{const F=__fs,W=t=>new Promise(r=>setTimeout(r,t)),o=[];
  const j=await(await fetch(`https://router.project-osrm.org/route/v1/driving/${a};${z}?steps=true&overview=false&geometries=polyline`)).json(),R=new F.Route({routes:[j.routes[0]]},n,z);
  try{R.attach(await F.tilePack(R,()=>{}))}catch(e){o.push('no pack '+e)}
  let ok;for(let i=0;i<3;i++){ok=await Promise.race([F.loadJ(R),W(60000).then(()=>'slow')]);if(R.jx?.length)break;await W(9000)}
  const k={};for(const x of R.jx||[])k[x.k]=(k[x.k]||0)+1;R.man.forEach(m=>{delete m._ji;delete m._arm;delete m._net});
  o.push(Math.round(R.len)+' m, '+JSON.stringify(k)+', tram tracks '+(R.trm||[]).length);
  const L=F.turnsOf(R).map(m=>[m,F.junc(R,m)]).sort((p,q)=>q[1].n-p[1].n);
  for(const[m,q]of L)o.push(`${q.hard?'HARD':'    '} ${Math.round(m.d)} ${m.type} ${m.mod||''} ${m.exit||''} [${q.n}] ${m.name||m.ref||''} | ${q.why.join('; ')} | ${q.go.join('. ')} | ${q.who.join('. ')} | ${q.then.join('. ')}${!F.lightAt(R,m)&&/turn|continue|end/.test(m.type)?' || lights '+(R.jx||[]).filter(x=>/^(sig|ped)$/.test(x.k)&&Math.abs(x.s-m.d)<95).map(x=>x.k+Math.round(x.s-m.d)).join(' '):''}`);
  const D=document.createElement('div');D.id='shots';D.style.cssText='position:fixed;inset:0;z-index:99;background:#fff;font:600 13px sans-serif;color:#000;padding:6px';document.body.append(D);
  for(const[m]of L.slice(0,3)){const t=performance.now(),e=await F.aeLoad(...F.aeAt(R,m));o.push(`photo ${Math.round(m.d)}: ${e?e.src:'none'} ${Math.round(performance.now()-t)} ms`);const c=document.createElement('canvas');c.style.cssText='width:388px;height:255px;display:block;margin:4px 0 10px';const l=document.createElement('div');l.textContent=n+' '+Math.round(m.d)+' '+m.type+' '+(m.mod||'')+' '+(m.name||'');D.append(l,c);F.drawJV(R,Math.max(0,m.d-60),m,performance.now(),c)}
  return o},[n,a,z]),new Promise(r=>setTimeout(()=>r(['TOO SLOW']),260000))]).catch(e=>['FAILED '+String(e).slice(0,400)]);
 console.log(o.join('\n'));await g.waitForTimeout(300);await g.screenshot({path:`cities/${n}.jpg`,type:'jpeg',quality:80}).catch(()=>{});await g.evaluate(()=>document.getElementById('shots')?.remove());await g.waitForTimeout(4000)}
await b.close();process.exit(0);

// The car has its own navigation: this app must say no turn, and show every direction of the next junction. Real map data, public places.
import {chromium} from 'playwright-core';import http from 'http';import fs from 'fs';
const T={html:'text/html',js:'text/javascript',woff2:'font/woff2',png:'image/png'};
http.createServer((q,r)=>{const f='Fahrspur/web/'+(q.url.split('?')[0].slice(1)||'index.html');if(!fs.existsSync(f)){r.writeHead(404);return r.end()}r.writeHead(200,{'content-type':T[f.split('.').pop()]||'application/octet-stream'});r.end(fs.readFileSync(f))}).listen(8123);
const C={FrankfurtCity:[13,[8.6638,50.1068],[8.6960,50.1160]],FrankfurtRing:[13,[8.7190,50.1135],[8.7400,50.1260]],Nordwestkreuz:[29,[8.5560,50.1290],[8.6130,50.1560]],HanauerKreuz:[27,[8.9790,50.1480],[8.9180,50.1660]],Langenselbold:[29,[9.0420,50.1420],[9.0200,50.1690]],Aschaffenburg:[13,[9.1430,49.9800],[9.1620,49.9640]],Berlin:[13,[13.3190,52.5170],[13.3410,52.5080]],Muenchen:[14,[11.5330,48.1480],[11.5581,48.1405]],Stuttgart:[13,[9.1810,48.7830],[9.1600,48.7690]],Koeln:[14,[6.9390,50.9430],[6.9590,50.9230]],Mannheim:[13,[8.4690,49.4790],[8.4870,49.4920]],Wuerzburg:[13,[9.9350,49.8010],[9.9200,49.7880]]};
fs.mkdirSync('guide',{recursive:true});
const b=await chromium.launch({channel:'chrome',args:['--disable-web-security','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
const only=process.argv[2]?.split(',').filter(Boolean),pics=(process.argv[3]||'Aschaffenburg,Nordwestkreuz,Muenchen').split(',');
async function run(n,three){const[v,a,z]=C[n],out=[];
 const c=await b.newContext({viewport:{width:393,height:852},deviceScaleFactor:three?2:1,userAgent:'Yatra/7.8 (private navigation app, test)'}),g=await c.newPage();g.setDefaultTimeout(120000);
 g.on('pageerror',e=>out.push('PAGE ERROR '+String(e).slice(0,300)));
 await g.addInitScript(()=>{window.__L=[];const k=console.info.bind(console);const G={w:null,watchPosition(ok){G.w=ok;return 1},clearWatch(){},getCurrentPosition(ok){ok({coords:G.c||{longitude:8.66,latitude:50.1,accuracy:5},timestamp:Date.now()})}};Object.defineProperty(navigator,'geolocation',{get:()=>G});window.__G=G});
 await g.goto('http://localhost:8123/index.html');await g.waitForTimeout(4000);
 const r=await g.evaluate(async([n,a,z,v,three])=>{const F=__fs,W=t=>new Promise(r=>setTimeout(r,t)),o=[];window.__o=o;
  const q=`https://router.project-osrm.org/route/v1/driving/${a};${z}?steps=true&overview=false&geometries=polyline`;let j;for(let i=0;i<4&&!j?.routes;i++){try{j=await(await fetch(q)).json()}catch{await W(3000)}}
  const R=window.__R=new F.Route({routes:[j.routes[0]]},n,z);if(!three)for(const k of['drive','free','quality'])M3[k]=()=>0;
  const p0=R.toLL(R.raw(0));__G.c={longitude:p0[0],latitude:p0[1],accuracy:5,speed:0,heading:null};F.cfg.gui='bmw';
  const H=window.webkit?.messageHandlers;window.__say=[];const sy=window.speechSynthesis;if(sy)sy.speak=u=>__say.push(u.text);
  F.begin(R,false);window.__s=5;window.__run=1;let lastK='';const t0=performance.now(),T=R.man.filter(m=>m.type!=='lane'&&m.type!=='arrive'&&m.d>30),seen=new Set();
  const txt=()=>{const e=document.getElementById('jn');if(e.hidden)return'(nothing)';return document.getElementById('jnh').innerText.replace(/\s+/g,' ')+' || '+[...document.querySelectorAll('#jnl .jr')].map(r=>(r.classList.contains('on')?'*':'')+[...r.querySelectorAll('i em')].map(x=>x.textContent).join()+[...r.querySelectorAll('i svg path')].map(x=>({'M21 29V19a':'L','M11 29V19a':'R','M16 29V5M9':'S','M20 29V19L':'l','M12 29V19L':'r','M22 29V9L9':'LL','M10 29V9l1':'RR'})[x.getAttribute('d').slice(0,10)]||'?').join('')+' '+r.querySelector('span').innerText.replace(/\s+/g,' ')+' '+[...r.querySelectorAll('s b')].map(x=>x.classList.contains('y')?'#':'-').join('')).join(' / ')};window.__txt=txt;
  const tick=()=>{if(!__run)return;const S=F.getS();if(!S){__run=0;o.push('drive ended');return}const s=__s,p=R.toLL(R.raw(Math.min(R.len,s))),h=(R.head(Math.min(R.len-1,s))*57.29578+360)%360;if(s>=R.len-5){__run=0;return}
   __G.w&&__G.w({coords:{longitude:p[0],latitude:p[1],accuracy:5,speed:v,heading:h},timestamp:Date.now()});
   for(const m of T){const d=m.d-s;if(!seen.has(m)&&d>0&&d<(v>20?420:75)){seen.add(m);o.push(`AT ${Math.round(s)} truth in ${Math.round(d)} m: ${m.type} ${m.mod||''} ${m.exit?'exit '+m.exit:''} ${m.name||''} ${m.ref||''} ${m.dest||''} ${m.lanes?m.lanes.map(l=>l.valid?'#':'-').join(''):''}\n      panel: ${txt()}`)}}
   try{const Q=F.route;if(Q?.free&&Q.pack)for(const J of F.jnList(Q)){if(J.k||J.mw||!J.big||J.d-S.s>160||J.d<S.s+15||seen.has(J.key))continue;if(!Q.jxr&&J.d-S.s>60)continue;seen.add(J.key);const A=F.stArms(Q,Q.toLL(Q.raw(J.d)),J.h,(J.de||J.d)-J.d),sl=F.stSlip(Q,J);o.push(`SIT ${J.key} ${J.sig?'lights':'-'} ${J.ex.map(x=>'?<^>'[x.side]+(x.lk?'link':'')+(x.nm||x.ref?.join()||'')).join(' / ')} | width ${Math.round((J.de||J.d)-J.d)} ${J.nd?J.nd.length+' crossings':''} | two roadways ${J.two?Math.round(J.two)+' m':'no'} | lane before the lights ${sl?(sl.give?'yes, give way':'yes'):'no'} | cars towards me ${A?A.some(q=>q.opp||q.inn&&Math.abs(q.a)<.85)?'yes':'NO':'?'} ${A?A.filter(q=>q.inn).map(q=>Math.round(q.a*57)).join(','):''}`)}}catch(e){if(!window.__se){window.__se=1;o.push('SIT error '+e.stack)}}
   const k=txt().replace(/^[^|]*/,'');if(k!==lastK){lastK=k;o.push(`   ${Math.round(s)} shows ${txt()}`)}
   __s+=v};
  window.__tm=setInterval(tick,1000);await W(900);return Math.round(R.len)},[n,a,z,v,three]).catch(e=>'FAILED '+String(e).slice(0,300));
 out.push('length '+r);const end=Date.now()+(three?150000:240000);let k0='',i=0;
 while(Date.now()<end){await g.waitForTimeout(three?700:2000);const q=await g.evaluate(()=>[__run,__txt(),__fs.JN?.k||'']).catch(()=>null);if(!q||!q[0])break;if(three&&i<22&&Date.now()-(globalThis.lp||0)>2600){globalThis.lp=Date.now();k0=q[2];if(k0){await g.waitForTimeout(600);await g.screenshot({path:`guide/${n}_${String(i++).padStart(2,'0')}.jpg`,type:'jpeg',quality:80}).catch(()=>{})}}}
 const f=await g.evaluate(()=>[__o,__say,__fs.route?.free,[...new Set([...(__fs.FR.W?.values()||[])].filter(e=>e.tags?.['turn:lanes']||e.tags?.['turn:lanes:forward']).map(e=>e.id))].length,__fs.FR.W?.size,[...(__fs.FR.W?.values()||[])].filter(e=>e.tags?.destination).length]).catch(e=>[['LOST '+e],[]]);
 await c.close();console.log('\n=== '+n+(three?' 3D':'')+'\n'+out.join('\n')+'\nfree '+f[2]+', ways '+f[4]+', with lanes '+f[3]+', with signs '+f[5]+'\n'+f[0].join('\n')+'\nSPOKEN: '+(f[1]||[]).join(' | '));
 const bad=(f[1]||[]).filter(x=>!/Your lane|Tap to go/.test(x)&&/\b(turn|keep|take|exit|merge|go) (left|right|straight|the|slightly)|make a u|finding a new/i.test(x));if(bad.length)console.log('FAILED: a turn was spoken: '+bad.join(' | '))}
const L=Object.keys(C).filter(n=>!only?.length||only.includes(n));
const Q=[...L];await Promise.all([0,1].map(async()=>{while(Q.length){const n=Q.shift();await run(n,false).catch(e=>console.log(n,'FAILED',String(e).slice(0,300)))}}));
for(const n of pics)if(C[n])await run(n,true).catch(e=>console.log(n,'FAILED',String(e).slice(0,300)));
await b.close();process.exit(0);

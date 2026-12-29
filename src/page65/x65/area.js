/* ---------- the map around home stays on the phone: all roads, places and simple houses up to 100 km and more ---------- */
const HA={on:false,st:'',i:0,n:0,mb:0,stop:0,net:null};
/* the phone says whether it is on Wi-Fi; mobile data is only used after a tap */
window.fsNet=(up,dear)=>{const o=HA.net;HA.net=[!!up,!!dear];if(HA.on&&dear&&!HA.tap)HA.stop=1;if(!o||o[0]!==!!up||o[1]!==!!dear){haShow();if(up&&!dear)setTimeout(homeArea,1500)}};
const haFree=()=>HA.net?HA.net[0]&&!HA.net[1]:!NAT;
const haAt=()=>cfg.home?.ll||store.get('area2',null)?.ll||here;
const haKm=n=>n<.95?Math.round(n*1000)+' MB':n.toFixed(1)+' GB';
function haShow(){const b=$('arst');if(!b)return;const m=store.get('area2',null),r=+cfg.area||0,p=HA.on?HA.i/Math.max(1,HA.n):m&&m.r===r&&m.n?m.i/m.n:0,done=!!(m&&m.r===r&&m.ok),part=!done&&p>0;
 $('arb').hidden=!r||done&&!HA.on;$('arb').firstChild.style.width=(p*100).toFixed(1)+'%';$('arh').hidden=!r;
 $('arh').textContent=HA.on?HA.st||'Starting':done?`${r} km around ${cfg.home?.ll?'home':'you'} are on this phone`:part?`${Math.floor(p*100)} % saved, paused`:'Not downloaded yet';
 b.textContent=!r?'Off. Without internet, only saved trips have a map.':HA.on?`${haKm(HA.mb/1000)} so far. Keep Yatra open. It pauses while you drive and goes on later.`:done?`${haKm(m.mb/1000)}, saved on ${new Date(m.done).toLocaleDateString('en-GB',{day:'numeric',month:'long'})}. It renews itself every two months on Wi-Fi.`:HA.err||(NAT&&HA.net&&HA.net[1]?'You are on mobile data. It starts by itself on Wi-Fi, or tap the button.':!navigator.onLine?'No internet now. It starts by itself on Wi-Fi.':!haAt()?'Yatra needs your position or your home address first.':'It starts by itself on Wi-Fi when Yatra is open.');
 const g=$('argo');g.hidden=!r||done&&!HA.on;g.textContent=HA.on?'Pause':part?'Continue now':'Download now';const q=$('arq');if(q)q.hidden=!(HA.on&&mode==='home');if(q&&HA.on)q.textContent=`Saving the offline map, ${Math.floor(p*100)} %`}
async function homeArea(force){const r=+cfg.area||0;if(!r||HA.on||!window.M3?.area||!navigator.onLine||mode==='drive')return;if(!force&&(window.__noArea||mode!=='home'||document.hidden||!haFree()||HA.hold))return;
 let m=store.get('area2',null);const h=haAt();if(!h)return haShow();
 if(!m||m.r!==r||km(m.ll,h)>4000)m={r,ll:h,i:0,n:0,mb:0,t:Date.now(),ok:0};else if(m.ok){if(!force&&Date.now()-m.done<60*864e5)return;if(Date.now()-m.done>=60*864e5)m={...m,i:0,mb:0,t:Date.now(),ok:0};else return haShow()}
 HA.on=true;HA.stop=0;HA.err='';HA.tap=!!force;HA.hold=0;HA.i=m.i;HA.n=m.n;HA.mb=m.mb;HA.st='Starting';haShow();if(NAT&&window.FSN>12)nat('awake',{on:true});else keepOn();logx('offline map',r,'km, from',m.i);
 try{const e=await navigator.storage?.estimate?.().catch(()=>null);if(e?.quota&&e.quota-e.usage<r*r*6e4-m.mb*1e6)throw new Error('space');try{navigator.storage?.persist?.()}catch{}
  const q=await M3.area(m.ll,r,{i:m.i,t:m.t,stop:()=>HA.stop||mode==='drive'||+cfg.area!==r,tell:(i,n,mb)=>{HA.i=i;HA.n=n+n*.04;HA.mb=m.mb+mb;HA.st=`Roads and places, ${Math.floor(i/HA.n*100)} %`;if(performance.now()-(HA.sa||0)>1500){HA.sa=performance.now();store.set('area2',{...m,i,n:HA.n,mb:HA.mb});haShow()}}});
  m.i=q.i;m.n=q.n*1.04;m.mb+=q.mb;store.set('area2',m);
  if(q.end){/* real roof shapes near home; farther away the map's own houses, and the real ones along the routes */
   const R=Math.min(r,12),P=[],la=m.ll[1]*RAD;for(let a=-R;a<=R;a+=.9)for(let b=-R;b<=R;b+=.9)if(Math.hypot(a,b)<=R)P.push([m.ll[0]+a/(111.32*Math.cos(la)),m.ll[1]+b/111.2]);P.sort((a,b)=>km(a,m.ll)-km(b,m.ll));
   const st=()=>HA.stop||mode==='drive'||+cfg.area!==r;await M3.save3(P,700,(n,t)=>{HA.st=`Real houses near home, ${Math.floor(96+n/t*4)} %`;HA.i=HA.n*(.96+.04*n/t);if(n%8===0)haShow()},st);
   if(!st()){m.i=m.n;m.ok=1;m.done=Date.now();logx('offline map ready',Math.round(m.mb),'MB')}store.set('area2',m)}
  else if(q.err)throw new Error(q.err)}
 catch(e){const x=String(e&&e.message||e);logx('offline map stops',x);HA.err=/space|quota/i.test(x)?'Not enough free space on the phone. Free some space, or choose a smaller area.':'The map server did not answer. It tries again later.';HA.hold=performance.now()}
 HA.on=false;if(NAT&&window.FSN>12)nat('awake',{on:false});haShow()}
setInterval(()=>{if(HA.hold&&performance.now()-HA.hold>6e5)HA.hold=0;if(NAT&&window.FSN>12&&mode!=='drive'&&!HA.net)nat('net');homeArea()},20000);
/* without internet: a way through the saved map. Far from both ends only the bigger roads are needed */
async function areaRoute(from,to,hd){const d=km(from,to);if(!window.M3?.peek||d>140000)return null;const N=16384,k=Math.cos(from[1]*RAD),f=p=>[(p[0]+180)/360*N,(1-Math.asinh(Math.tan(p[1]*RAD))/Math.PI)/2*N],a=f(from),b=f(to),u=40075017*k/N,W=Math.min(12000,Math.max(3500,d*.2))/u,near=3500/u,L=[],dx=b[0]-a[0],dy=b[1]-a[1],l2=dx*dx+dy*dy||1;
 for(let x=Math.floor(Math.min(a[0],b[0])-W);x<=Math.max(a[0],b[0])+W;x++)for(let y=Math.floor(Math.min(a[1],b[1])-W);y<=Math.max(a[1],b[1])+W;y++){const X=x+.5,Y=y+.5,t=Math.max(0,Math.min(1,((X-a[0])*dx+(Y-a[1])*dy)/l2));if(Math.hypot(a[0]+dx*t-X,a[1]+dy*t-Y)<=W+.7)L.push([x,y,Math.min(Math.hypot(X-a[0],Y-a[1]),Math.hypot(X-b[0],Y-b[1]))])}
 const T=[];let miss=0,i=0;await Promise.all([0,1,2,3].map(async()=>{while(i<L.length){const[x,y,e]=L[i++],q=await M3.peek(14,x,y).catch(()=>null);if(!q){miss++;continue}if(!q.byteLength)continue;const m=mvt(q);if(e>near+.7){const big=o=>/^(motorway|trunk|primary|secondary|tertiary)/.test(o.q.class);m.transportation=(m.transportation||[]).filter(big);m.transportation_name=(m.transportation_name||[]).filter(big)}T.push([x,y,{transportation:m.transportation,transportation_name:m.transportation_name}])}}));
 if(!T.length||miss>L.length*.25){logx('no saved map for this way',miss,L.length);return null}const P=Pack.tiles(T),j=P.route(from,to,hd??null);logx('way from the saved map',Math.round(d),T.length,j?.routes?.length||0);return j}

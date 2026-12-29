/* ---------- speed limits of the map: a small question of its own, so that they are there also when the big map is not saved yet, and after every new route ---------- */
const LMQ={busy:null,mem:new Map()};
const lmNum=x=>x==='none'?999:/walk|living/.test(x||'')?7:/^\d+$/.test(String(x||'').trim())?+x:0;
/* "50 @ (22:00-06:00)": a limit for some hours */
function lmNow(t,dir){const q=t['maxspeed:'+dir+':conditional']||t['maxspeed:conditional'];if(q){const m=/(\d+|none)\s*@\s*\(?\s*(\d\d):(\d\d)\s*-\s*(\d\d):(\d\d)\s*\)?\s*$/.exec(q);if(m){const d=new Date,n=d.getHours()*60+d.getMinutes(),a=+m[2]*60+ +m[3],b=+m[4]*60+ +m[5];if(a<b?n>=a&&n<b:n>=a||n<b)return lmNum(m[1])}}return lmNum(t['maxspeed:'+dir]||t.maxspeed)||lmType(t)}
/* the kind of limit is written down, but not the number */
function lmType(t){const x=[t['maxspeed:type'],t['source:maxspeed'],t['zone:maxspeed'],t['zone:traffic'],t.maxspeed].filter(Boolean).join(' ').toLowerCase();return/zone:?30|de:30/.test(x)?30:/zone:?20/.test(x)?20:/bicycle_road/.test(x)?30:/urban/.test(x)?50:/rural/.test(x)?100:/motorway/.test(x)?999:t.highway==='living_street'?7:t.bicycle_road==='yes'?30:0}
/* nothing is written down: the general German rule. Shown in grey, never said */
function lmRule(t){const h=t.highway||'';if(/^motorway$/.test(h))return 999;if(/_link$|service|track|path|footway|cycleway|pedestrian|steps|construction/.test(h))return 0;const town=t.lit==='yes'||/^(both|left|right|yes|separate)$/.test(t.sidewalk||t['sidewalk:both']||'')||/residential/.test(h);return town?50:/primary|secondary|tertiary|trunk/.test(h)?100:0}
function lmPut(R,W){const G=new Map(),C=30,key=(x,y)=>Math.floor(x/C)+','+Math.floor(y/C);for(const e of W){const t=e.tags||{};if(!e.geometry||e.geometry.length<2)continue;const p=e.geometry.map(q=>R.toXY([q.lon,q.lat])),one=t.oneway==='yes'||t.oneway==='1'||/motorway/.test(t.highway)&&t.oneway!=='no'||t.junction==='roundabout',f=lmNow(t,'forward'),b=one?0:lmNow(t,'backward');
  for(let i=1;i<p.length;i++){const a=p[i-1],c=p[i],l=Math.hypot(c[0]-a[0],c[1]-a[1]);if(l<.2)continue;const q={a,c,l,h:Math.atan2(c[0]-a[0],c[1]-a[1]),f,b,one,g:f||b?0:lmRule(t)},n=Math.ceil(l/(C*.7));for(let k=0;k<=n;k++){const u=key(a[0]+(c[0]-a[0])*k/n,a[1]+(c[1]-a[1])*k/n);let z=G.get(u);if(!z)G.set(u,z=new Set);z.add(q)}}}
 const N=Math.ceil(R.len/10)+1,L=new Int16Array(N),GL=new Int16Array(N);let has=0;for(let i=0;i<N;i++){const s=Math.min(R.len,i*10),r=R.raw(s),h=R.head(s),gx=Math.floor(r[0]/C),gy=Math.floor(r[1]/C);let bd=15,v=0,gg=0;for(let x=-1;x<2;x++)for(let y=-1;y<2;y++)for(const q of G.get((gx+x)+','+(gy+y))||[]){const d=norm(q.h-h),fw=Math.abs(d)<.6,bw=!q.one&&Math.abs(d)>2.54;if(!fw&&!bw)continue;const k=Math.max(0,Math.min(1,((r[0]-q.a[0])*(q.c[0]-q.a[0])+(r[1]-q.a[1])*(q.c[1]-q.a[1]))/q.l/q.l)),D=Math.hypot(q.a[0]+(q.c[0]-q.a[0])*k-r[0],q.a[1]+(q.c[1]-q.a[1])*k-r[1])+Math.abs(fw?d:Math.PI-Math.abs(d))*4;if(D<bd){bd=D;v=fw?q.f:q.b;gg=v?0:q.g}}L[i]=v;GL[i]=gg;if(v)has++}
 /* a short hole between two equal limits is a hole in the drawing */
 for(let i=1;i<N;i++)if(!L[i]&&L[i-1]){let j=i;while(j<N&&!L[j]&&j-i<8)j++;if(j<N&&L[j]===L[i-1])for(;i<j;i++)L[i]=L[i-1];else i=j}
 R.vmx=L;R.vmg=GL;return has/N}
async function limits(R){if(!R||R.vmx||R.vmb||R.len>4e5||!navigator.onLine)return;R.vmb=true;const from=Math.max(0,(route===R&&S?.s)||0),W=new Map,t0=performance.now();let ok=true;
 for(let a=from;a<R.len&&ok;a+=30000){const b=Math.min(R.len,a+30000),pts=[];let ls=-1e9;for(let s=a;;s=Math.min(b,s+40)){if(s-ls>700||s===a||s===b||Math.abs(norm(R.head(s)-R.head(Math.max(0,ls))))>.25){const p=R.toLL(R.raw(s));pts.push(p[1].toFixed(5)+','+p[0].toFixed(5));ls=s}if(s>=b)break}
  const q=`[out:json][timeout:25];way(around:25,${pts.join(',')})[highway][highway!~"^(footway|path|steps|cycleway|pedestrian|track)$"];out tags geom;`;let j=null;for(const u of OVER){try{const x=await timed(u,14000,{method:'POST',body:new URLSearchParams({data:q})});if(!x.ok)continue;const k=await x.json();if(!/error/i.test(k.remark||'')){j=k;break}}catch{}}if(!j){ok=false;break}for(const e of j.elements||[])W.set(e.id,e);if(R.free){FR.W||=new Map;for(const[k,e]of W)FR.W.set(k,e);while(FR.W.size>2500)FR.W.delete(FR.W.keys().next().value)}if(route===R||mode!=='drive')lmPut(R,W.values());lims=''}
 R.vmb=false;if(!R.vmx||!ok){R.vmx=W.size?R.vmx:null;R.vmt=performance.now();logx('speed limits did not come',W.size)}else{let n=0;for(const v of R.vmx)if(v)n++;logx('speed limits from the map',Math.round(n/R.vmx.length*100)+' %',Math.round(performance.now()-t0)+' ms')}}
setInterval(()=>{const R=route;if(R&&(mode==='plan'||mode==='drive')&&!R.vmx&&!R.vmb&&!(S&&S.sim&&R===demoRoute)&&performance.now()-(R.vmt||-1e9)>30000)limits(R).catch(e=>{R.vmb=false;R.vmt=performance.now();logx('limits',e.message)});
 /* the rich map came while driving: take it at a calm moment */
 if(R&&R.pk1&&(mode!=='drive'||!S||(S.nextD??0)>250||(S.gpsV||0)<1.5)){const P=R.pk1;R.pk1=null;try{R.attach(P);R.rich=true;lims='';logx('map with lanes and limits taken while driving')}catch(e){logx('map not taken',e.message)}}},1200);

/* ---------- roadworks: here the map is wrong, and only the signs count ---------- */
const WZ={on:false,s:0,last:0,by:'',k:'',t:{}},wzNo=/^(123|121-10|121-20|264|283|250|254|276|sup|udetour|detour|274-[4-9]0|274-60|274-80|274-100)$/;
function wzSign(c,s){const strong=c==='123';if(strong&&!WZ.on||strong&&WZ.on&&WZ.by==='map'){if(!WZ.on){WZ.on=true;WZ.s=s;logx('roadworks begin, sign')}WZ.by='sign'}if(WZ.on&&wzNo.test(c))WZ.last=s;if(WZ.on&&/^(282|278-\d+)$/.test(c)&&s>WZ.s+60){WZ.on=false;WZ.off=s;logx('roadworks end, sign',c)}}
function works(R,s,v,now){const B=$('wz');if(S.s0r!==R){if(S.s0r){WZ.on=false;WZ.off=-1e9}S.s0r=R;WZ.last=s}
 const mw=R.base(s).mw,e=(R.ev||[]).find(e=>e.k==='works'&&e.b>s&&e.a<s+1300&&e.b-e.a>250);
 if(e&&mw){const d=e.a-s;if(d>200&&d<1200&&!WZ.t[Math.round(e.a)]&&cfg.warn&&cfg.lang!=='de'){if(aside(`Roadworks in ${spokenD(d)}. Look for the limit signs.`,'wz'+Math.round(e.a),1e9))WZ.t[Math.round(e.a)]=1}if(d<=0&&!WZ.on&&s>(WZ.off??-1e9)+400){WZ.on=true;WZ.s=e.a;WZ.last=s;WZ.by='map';logx('roadworks begin, traffic data')}}
 if(WZ.on&&(WZ.by==='map'?!e||e.a>s:s-WZ.last>(mw?3500:900))){WZ.on=false;WZ.off=s;logx('roadworks end')}
 const L=SG.lim,known=L&&L.s>WZ.s-900&&L.v>0&&L.v<900,k=WZ.on?known?L.v+'|'+(v>.5?Math.round((s-L.s)/100):0):'?':'';if(k!==WZ.k){if((k==='?')!==(WZ.k==='?')||!k!==!WZ.k)lims='';WZ.k=k;B.hidden=!k;if(k){B.querySelector('i').textContent=known?L.v:'?';B.querySelector('small').textContent=known?(s-L.s<80?'limit from the sign':`sign seen ${Math.max(1,Math.round((s-L.s)/100))*100} m ago`):'Look for the limit sign'}}
 return WZ.on&&!known}
/* a new limit is said once, not only drawn */
const LS={v:0,at:-1e9,q:null};
function limSay(v,t,old){if(!cfg.warn||cfg.lang==='de'||S?.sim)return;const now=performance.now();if(v===LS.v&&now-LS.at<90000)return;if(!WZ.on&&!(v<900&&(!old||v<old)))return;LS.v=v;LS.at=now;LS.q={x:v>=900?'No speed limit now.':`${WZ.on?'Roadworks. ':''}Limit ${v}${(t.sup||0)>1.5?', but look at the small sign below it':''}.`,at:now}}
function limTick(v,now){const q=LS.q;if(!q)return;if(now-q.at>7000){LS.q=null;return}if(now-(S.spoke||-1e9)<2300||(S.nextD??1e9)<v*3.5&&(S.nextD??0)>0)return;LS.q=null;say(q.x)}
/* signs that were seen but not read with certainty: for the log, so that they can be learned */
function unread(b){if(b.sure||b.told||b.n<3||!(b.h>17)||poor0())return;const V=Object.entries(b.vote).sort((a,c)=>c[1]-a[1]).slice(0,2).map(([k,v])=>SC[k]+' '+v.toFixed(1)).join(', ');logx('sign not read for sure:',V,b.n+' looks',Math.round(b.h)+' px')}
const poor0=()=>EV.blk>0;

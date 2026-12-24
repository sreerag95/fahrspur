/* ---------- street pictures: how the next turns really look ---------- */
const ST=new Map(),stOn=()=>NAT&&!!cfg.street&&navigator.onLine;
function stAsk(R,d,W=320,H=200){const k=R.len.toFixed(0)+'|'+Math.round(d);if(ST.has(k))return ST.get(k);if(!stOn())return null;const f=x=>R.toLL(R.at(Math.min(R.len,Math.max(0,d+x)))),a=f(0),o={k,ll:a,img:null,at:performance.now()};ST.set(k,o);if(ST.size>70)ST.delete(ST.keys().next().value);nat('street',{k,at:R.len-d<10?[a]:[-35,-12,-60].map(f),w:W,h:H});return o}
window.fsStreet=(k,b)=>{const o=ST.get(k);if(!o)return;o.done=true;o.img=b?'data:image/jpeg;base64,'+b:null;if(!b)logx('no street picture',k);if(mode==='plan')picStrip()};
window.fsNoStreet=()=>mode==='plan'?flash0('Apple has no street picture there.'):flash('No street picture there');
const turns=R=>R.man.filter(m=>!/^(depart|lane|merge)$/.test(m.type)&&(m.type==='arrive'||!/^(new name|notification|continue)$/.test(m.type)||m.mod!=='straight'));
let picK='';function streets(R,s,m,v){const P=$('pic');if(!NAT||!cfg.street){P.hidden=true;return}
 let n=0;for(const q of turns(R)){if(q.d<s)continue;if(n&&q.d-s>7000||n>=3)break;stAsk(R,q.type==='arrive'?R.len-4:q.d);n++}
 const t=turns(R).find(q=>q.d>s+15),d=t?t.d-s:1e9,o=t&&ST.get(R.len.toFixed(0)+'|'+Math.round(t.type==='arrive'?R.len-4:t.d)),show1=!!(o?.img&&!S.cv0&&d<Math.max(420,v*16)&&!AI.on),k=show1?o.k:'';if(k===picK)return;picK=k;P.hidden=!show1;if(show1){P.firstChild.src=o.img;P.lastChild.textContent=t.type==='arrive'?'Your destination':'Around your turn'}}
/* before the trip: every turn as a picture */
function picStrip(){const B=$('strip'),R=route;if(!B)return;const on=NAT&&!!cfg.street&&R&&B.dataset.r===String(R.len);$('stb').hidden=!NAT||!cfg.street||on;B.hidden=!on;if(!on)return;const L=turns(R).slice(0,24).map(m=>({m,o:ST.get(R.len.toFixed(0)+'|'+Math.round(m.type==='arrive'?R.len-4:m.d))})).filter(q=>q.o&&(!q.o.done||q.o.img));
 B.innerHTML=L.length?L.map(({m,o})=>`<button data-k="${o.k}">${o.img?`<img src="${o.img}" alt="">`:'<i></i>'}<b>${esc(m.type==='arrive'?'Destination':sentence(m))}</b><small>${esc(m.type==='arrive'?R.title:plain(target(m)||'')||show(m.d))}</small></button>`).join(''):'<p>Apple has no street pictures on this route.</p>';
 B.onclick=e=>{const b=e.target.closest('button'),o=b&&ST.get(b.dataset.k);if(o)nat('streetOpen',{lat:o.ll[1],lon:o.ll[0]})}}
$('stb').onclick=()=>{if(!navigator.onLine)return flash0('Street pictures need internet.');const R=route;$('strip').dataset.r=String(R.len);turns(R).slice(0,24).forEach(m=>stAsk(R,m.type==='arrive'?R.len-4:m.d));picStrip()};

/* ---------- how well the camera sees ---------- */
const EV={fog:0,dark:0,glare:0,sharp:3,since:0,said:-1e9,was:''};
const poor=()=>seen()&&(EV.fog>.45||EV.dark>.65||EV.sharp<.55);
function envIn(e,dt){if(!e)return;const k=Math.min(1,dt*1.5);for(const q of['fog','dark','glare','sharp'])EV[q]+=((e[q]??EV[q])-EV[q])*k;EV.clear=e.clear}
function sight(v){const now=performance.now(),st=!seen()?'':EV.fog>.8?'fog':EV.sharp<.45&&EV.dark<.5||EV.fog>.62?'poor':'';if(st!==EV.was){EV.was=st;EV.since=now}
 const c=st==='fog'?'Thick fog':st==='poor'?'Camera sees poorly':poor()&&EV.dark>.65?'Night mode':EV.clear&&S?.cv0?'Clear view':'';const B=$('sight');if(B.textContent!==c){B.textContent=c;B.hidden=!c;B.className=st?'w':''}
 if(st&&now-EV.since>6000&&now-EV.said>6e5&&v>5){EV.said=now;logx('sight',st,EV.fog.toFixed(2),EV.dark.toFixed(2),EV.sharp.toFixed(2));if(st==='fog'){say('Thick fog. Please slow down and keep more distance.');tip('Thick fog','If you can see less than 50 metres, the limit is 50 km/h.','',null,12000)}else flash('The camera sees poorly. Is the windscreen clean?')}}

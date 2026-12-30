/* ---------- the small white plate below a sign: read on the phone, turned into what it means for me now ---------- */
const PLQ={last:null};
function plateMeans(raw,d=new Date){const x=' '+String(raw||'').toLowerCase().replace(/ß/g,'ss').replace(/[|_]/g,' ').replace(/\s+/g,' ')+' ',o={raw,cond:[],now:true,say:'',show:''};
 const free=/ fre[il1]\b/.test(x)||/frei/.test(x);
 if(/anl[il]eg|anwohn|bewohn/.test(x)&&free){o.k='res';o.show='Only residents and visitors';o.say='Only residents and visitors may drive in.'}
 else if(/lieferverk|l[ie]{2}ferv/.test(x)){o.k='del';o.show='Only for deliveries';o.say='Only for deliveries.'}
 else if(/forstw|landw|land- ?u/.test(x)){o.k='farm';o.show='Only for farm vehicles';o.say='Only for farm vehicles.'}
 else if(/(rad|mofa|fahrr)[a-zäöü]*.*frei/.test(x)){o.k='bike';o.show='Only bicycles may';o.say='Only bicycles are allowed.'}
 else if(/(linien|busse|bus|taxi).*frei/.test(x)){o.k='bus';o.show='Only buses may';o.say='Only buses are allowed.'}
 if(/n[aä]sse/.test(x)){o.wet=true;o.cond.push('when the road is wet')}
 if(/(^| )(lkw|lastkraft|kfz.*zul)|\d[.,]\d ?t\b/.test(x)&&!/pkw/.test(x)){o.lorry=true;o.cond.push('for lorries')}
 let m=/(\d{1,2})(?:[:.](\d\d))? ?(?:h|uhr)? ?(?:-|–|—|bis) ?(\d{1,2})(?:[:.](\d\d))? ?(h|uhr)\b/.exec(x);
 if(m&&+m[1]<=24&&+m[3]<=24){const a=+m[1]*60+ +(m[2]||0),b=+m[3]*60+ +(m[4]||0),n=d.getHours()*60+d.getMinutes(),f=q=>`${Math.floor(q/60)}${q%60?' '+String(q%60).padStart(2,'0'):''}`;o.time=[a,b];if(!(a<b?n>=a&&n<b:n>=a||n<b))o.now=false;o.cond.push(`from ${f(a)} to ${f(b)} o'clock`)}
 const D={so:0,mo:1,di:2,mi:3,do:4,fr:5,sa:6};m=/\b(mo|di|mi|do|fr|sa|so)\.? ?(?:-|–|bis|\+|,|u\.) ?(mo|di|mi|do|fr|sa|so)\b/.exec(x);const w=d.getDay(),N=['Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday'],hol=typeof holiday==='function'&&!!holiday(d);
 if(m){const a=D[m[1]],b=D[m[2]],rng=/-|–|bis/.test(m[0]);if(!(rng?(a<=b?w>=a&&w<=b:w>=a||w<=b):w===a||w===b)||hol)o.now=false;o.cond.push(`${N[a]} ${rng?'to':'and'} ${N[b]}`)}
 else if(/werktag/.test(x)){if(w===0||hol)o.now=false;o.cond.push('on working days, Monday to Saturday')}
 else if(/schultag/.test(x)){if(w===0||w===6||hol)o.now=false;o.cond.push('on school days')}
 m=/(\d{1,2}(?:[.,]\d)?) ?km\b/.exec(x);if(m)o.len=parseFloat(m[1].replace(',','.'))*1000;else if(m=/(\d{2,4}) ?m\b/.exec(x))o.len=+m[1];
 const W=[[/schule|schul(?!tag)/,'because of a school'],[/kinder/,'because of children'],[/l[aä]rm/,'because of the noise'],[/rollspl/,'because of loose stones on the road'],[/strassensch|fahrbahnsch|schlagl/,'because of a damaged road'],[/stau/,'because of traffic jams'],[/baustell|ausfahrt/,'because of a building site'],[/unebenh/,'because of a bumpy road'],[/nebel/,'when there is fog'],[/seitenstr/,'on the hard shoulder'],[/unfall/,'because of accidents']].find(q=>q[0].test(x));if(W)o.why=W[1];
 o.ok=!!(o.k||o.wet||o.lorry||o.time||o.cond.length||o.len||o.why);return o}
/* is the sign above it meant for me at this moment? */
const plateNow=p=>!p||p.now&&!p.lorry&&!(p.wet&&!(route?.wx?.wet||EV.wet));
window.fsPlate=m=>{if(!S||!S.sim&&mode!=='drive')return;const now=performance.now();let b=null,bd=1e9;for(const t of SG.t){if(t.code==='sup')continue;const dx=Math.abs(m.x-t.x),dy=m.y-t.y;if(dx>Math.max(t.w,m.w)*.8||dy<t.h*.3||dy>t.h*2.6)continue;const d=dx+Math.abs(dy-t.h);if(d<bd){bd=d;b=t}}
 const p=plateMeans(m.t);if(!p.ok){logx('plate not understood',String(m.t).slice(0,60));return}
 if(!b)return;/* the same words twice, or something that can hardly be a mistake */const key=(p.k||'')+p.cond.join()+(p.why||'')+(p.len||'');b.pv=b.pv||{};b.pv[key]=(b.pv[key]||0)+1;if(b.pv[key]<2&&b.h<34)return;if(b.pl&&b.pk===key)return;b.pl=p;b.pk=key;b.plAt=now;PLQ.last={code:b.code,p,at:now};logx('plate',b.code,p.raw,'means',p.say||p.show||'',p.cond.join(', '),p.why||'',plateNow(p)?'counts now':'not now');
 if(cfg.lang==='de'||!cfg.warn)return;const c=b.code;
 if(p.k&&/^(250|251|260|267|357)/.test(c)&&forMe(c,b))PLQ.q={x:signName(c)+'. '+p.say,at:now};
 else if(/^274-/.test(c)&&!plateNow(p)&&SG.lim&&SG.lim.v===+c.slice(4)&&now-SG.lim.at<9000){SG.lim=null;lims=''}};
/* the words for a limit with a plate */
function plateLim(v,t){const p=t.pl;if(!p)return null;if(p.lorry)return'';if(!plateNow(p))return p.wet&&p.now?`Limit ${v} only when the road is wet.`:'';return`Limit ${v}${p.cond.length&&!p.wet?' '+p.cond[0]:p.why?' '+p.why:''}.`}

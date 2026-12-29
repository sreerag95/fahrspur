/* ---------- the car is saved by itself, and what Siri or a notification wants ---------- */
const N12=()=>NAT&&window.FSN>11;
function parkCfg(ask){if(N12())nat('parkCfg',{on:cfg.pauto!=='',ask:!!ask,quiet:[cfg.home,cfg.work].filter(p=>p?.ll).map(p=>[+p.ll[0],+p.ll[1]])})}
/* a stop for fuel is no parking: only near the destination, or without one, the end of the connection is the end of the trip */
function parkMid(on){if(parkMid.k===on)return;parkMid.k=on;if(N12())nat('parkMid',{on})}
const toHome=()=>{if(mode==='plan')$('back1').onclick()};
function signNow(){if(N12())nat('parkAsked');const p=cfg.parked;$('tip').hidden=true;for(const i of['plan','opts','done0'])$(i).hidden=true;if(mode==='plan')toHome();pkOpen(p?.ll||here,'')}
window.fsParked=(j,late)=>{if(cfg.pauto===''||!j?.ll)return;const o=cfg.parked;if(o&&o.until>Date.now()&&km(o.ll,j.ll)<120)return;const R=route,D=mode==='drive'&&S&&!S.sim,last=D&&(R.free||R.len-(S.s||0)<600);
 cfg.parked={ll:j.ll,at:j.at||Date.now(),until:0,near:!!j.near,auto:1};save();logx('car saved by itself',D?(last?'end of the trip':'in the middle of a trip'):'',j.near?'near':'');if(last){S.sum=S.sum||[S.st,R];end()}if(mode==='drive')return;chips();homeMap(0);
 if(j.ask&&(late||!document.hidden)){signNow();flash0(j.near?'Your car is saved, at the last place with a signal. Now check the sign.':'Your car is saved. Now check the parking sign.')}};
window.fsErrand=async e=>{logx('errand',e?.k);const k=e?.k;if(!k)return;if(k==='sign')return signNow();if(mode!=='drive'&&!$('opts').hidden)$('opts').hidden=true;if(!$('pks').hidden)$('pks').hidden=true;$('tip').hidden=true;
 if(k==='place')return e.t&&answer('take me to '+e.t);const p=k==='car'?cfg.parked&&{name:'Your parked car',sub:'',ll:cfg.parked.ll}:cfg[k];
 if(!p){if(k==='car')return flash0('Your car is not saved. Yatra saves it when the phone disconnects from the car.');if(mode==='drive')return;toHome();pend=k;$('q').placeholder=k==='home'?'Your home address':'Your work address';flash0(`Your ${k} is not set yet. Type the address once, then Siri can take you there.`);return}
 pend=null;if(mode==='drive')return travel(p);
 /* asked by voice, hands on the wheel: it starts at once */
 if(!here)here=await pos(9000).catch(()=>null);if(!here)return say('There is no GPS position yet. Please try again in a moment.',true,true);start0=null;pend=null;await choose(p);if(mode!=='plan')return say('I could not find a route.',true,true);const R=route;begin(R,false);say(`${k==='home'?'Going home':k==='work'?'Going to work':'Going to your car'}. ${dist(R.len)}, ${mins(R.dur+Math.min(R.delay(),7200))}.`,true,true)};
$('psc').onclick=()=>nat('shortcuts');

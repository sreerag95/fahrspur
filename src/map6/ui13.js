/* ---------- city help: trams, bicycles, people, buses ---------- */
const CG={at:-1e9,t:{},k:'',show:0};
/* a person on a bicycle: the network sees two things that belong together */
function rider(o){if(o.k!==1)return false;for(const p of A.obj.values())if(p.k===0&&Math.abs(p.bx-o.bx)<o.bw*.55&&p.by<o.by&&p.by+p.bh/2>o.by-o.bh*.6&&p.bh>o.bh*.6)return true;return false}
const ridden=p=>{for(const o of A.obj.values())if(o.k===1&&Math.abs(p.bx-o.bx)<o.bw*.55&&p.by<o.by&&p.by+p.bh/2>o.by-o.bh*.6)return true;return false};
/* tracks beside or under me, from the map */
function rails(R,s,r=9){const T=R.trm;if(!T?.length)return false;const k=Math.round(s/15);R._ra??=new Map();if(R._ra.has(k))return R._ra.get(k);const p=R.at(s);let y=false;for(const l of T){for(const q of l)if(Math.abs(q[0]-p[0])<r&&Math.abs(q[1]-p[1])<r&&Math.hypot(q[0]-p[0],q[1]-p[1])<r){y=true;break}if(y)break}R._ra.set(k,y);return y}
/* the camera sometimes calls a tram a bus; on tracks it is a tram */
const tramlike=(R,s,o)=>o.k===8||o.k===4&&rails(R,s+Math.min(o.z,60),7);
function cgSay(k,x,gap,now,loud){if(now-(CG.t[k]??-1e9)<gap)return false;if(!loud&&(now-CG.at<7000||now-(S.spoke||-1e9)<2500||(S.nextD??1e9)<S.v*4&&(S.nextD??0)>0))return false;CG.t[k]=now;CG.at=now;logx('city',k);if(loud){beep(1250,3);say(x,true)}else say(x);return true}
function cgShow(x,side,red,now){CG.show=now;const k=x+side+red;if(k===CG.k)return;CG.k=k;const B=$('hz');B.textContent=x;B.className=(side<0?'l':side>0?'r':'m')+(red?' red':'');B.hidden=false}
/* what to watch now. Moving things are judged against my own path; nothing here ever says that the way is free */
function cityHelp(R,s,m,dt,now){const B=$('hz');if(!cfg.city||cfg.lang==='de'||!seen()||R.base(s).mw){if(!B.hidden)B.hidden=true;CG.k='';return}
 const v=S.sim?S.v:S.gpsV||0,d=m?m.d-s:1e9,L=/left/.test(m?.mod||''),Rt=/right/.test(m?.mod||''),turning=Math.abs(GY.r||0)>.1||d<8||Math.abs(norm(R.head(Math.min(R.len,s+18))-R.head(s)))>.3;let hit=null;
 for(const o of A.obj.values()){if(o.y==null)continue;{/* sideways speed from the last second, not from one picture to the next */let q=o.hy;if(!q||q.length&&Math.abs(o.y-q.at(-1)[1])>.9)q=o.hy=[];if(!q.length||now-q.at(-1)[0]>45)q.push([now,o.y]);while(q.length>2&&now-q[0][0]>850)q.shift();const n=q.length,sp=now-q[0][0];if(sp>480&&n>5){let a=0,b=0,c=0,d=0;for(const[t,y]of q){const u=(t-now)/1000;a+=u;b+=y;c+=u*u;d+=u*y}o.vy=(n*d-a*b)/(n*c-a*a||1)}else o.vy=0}
  if(now-o.s>450||o.age<5)continue;const ped=o.k===0&&!ridden(o),cyc=o.k===1&&rider(o)||o.k===0&&ridden(o);
  /* somebody walks or rides into my way */
  if((ped||cyc)&&v>1.5&&!turning&&!S.ph&&o.z>2&&o.z<Math.min(50,v*3.2+6)){const t=o.z/Math.max(3,v),y1=o.y+(o.vy||0)*t;const cross=Math.abs(o.y)>1&&o.y*(o.vy||0)<0&&Math.abs(o.vy||0)>.7&&(Math.abs(y1)<1.5||y1*o.y<0),inway=ped&&Math.abs(o.y)<1.2&&o.z<v*2.6;o.cr=cross?o.cr||now:0;o.iw=inway?o.iw||now:0;if((o.cr&&now-o.cr>220||o.iw&&now-o.iw>220)&&(!hit||o.z<hit.o.z))hit={o,cyc,inway}}}
 if(hit){const side=hit.inway?0:Math.sign(hit.o.y),x=(hit.cyc?'Cyclist':'Person')+(side<0?' from the left':side>0?' from the right':' ahead');cgShow(x,side,true,now);if(cfg.warn)cgSay('cross',x+'!',5000,now,true);return}
 const all=[...A.obj.values()].filter(o=>o.y!=null&&now-o.s<450&&o.age>(S.ph?0:6)),far=q=>all.filter(q).sort((a,b)=>a.z-b.z)[0];
 /* turning: who is beside me and who comes towards me */
 if(m&&/^(turn|end of road|roundabout|rotary)$/.test(m.type)&&d<Math.max(40,v*4)&&d>-6){const id=Math.round(m.d);
  if(Rt){const c=far(o=>(rider(o)||o.k===0&&ridden(o))&&o.y>.8&&o.y<8&&o.z<35);if(c){cgShow('Cyclist on the right: let them pass',1,false,now);cgSay('cr'+id,'Cyclist on the right. Let them pass first.',6e5,now);return}}
  const p=far(o=>o.k===0&&!ridden(o)&&o.z>d-4&&o.z<d+22&&(Rt?o.y>0&&o.y<14:L?o.y<0&&o.y>-16:false));if(p){cgShow(`People at the crossing on the ${Rt?'right':'left'}`,Rt?1:-1,false,now);cgSay('pc'+id,'People at the crossing. They go first.',6e5,now);return}
  if(L){const c=far(o=>o.k>=2&&(o.k<=5||o.k===8)&&o.oncoming&&o.y<-1&&o.z<70);if(c){cgShow('Oncoming traffic: wait',-1,false,now);return}}}
 /* tram */
 const t=far(o=>tramlike(R,s,o)&&o.z<75&&Math.abs(o.y)<14);
 if(t){const still=!S.ph&&v>1&&Math.abs(v+(t.vz||0))<1.2||!S.ph&&v<=1&&Math.abs(t.vz||0)<.6,stop=(R.jx||[]).some(q=>q.k==='tstop'&&Math.abs(q.s-(s+t.z))<45),near=t.z<35;
  if(stop&&still&&near&&t.y>-1){cgShow('Tram at the stop: watch the people',t.y<0?-1:1,false,now);cgSay('tstop','Tram at the stop. If people cross the road to it, stop and wait.',45000,now);return}
  cgShow(t.k===8?'Tram':'Tram or bus',t.y<-1?-1:t.y>1?1:0,false,now);if(v>2||S.ph)cgSay('tram',Math.abs(t.y)<2?'Tram ahead of you. Keep your distance.':'Tram on the '+(t.y<0?'left':'right')+'. It needs a long way to stop.',90000,now);return}
 /* passing a bicycle, a bus at its stop */
 const c=far(o=>(rider(o)||o.k===0&&ridden(o))&&o.y>.2&&o.y<3&&o.z<28&&(S.ph||v+(o.vz||0)>1.2));if(c&&v>3){cgShow('Cyclist: keep 1.5 m away',1,false,now);cgSay('cyc','Cyclist ahead on the right. Leave one and a half metres, or stay behind.',60000,now);return}
 const b=far(o=>o.k===4&&o.y>.5&&o.y<6&&o.z<38&&!S.ph&&v>3&&Math.abs(v+(o.vz||0))<1);if(b){cgShow('Bus at the stop: let it pull out',1,false,now);cgSay('bus','Bus at the stop. Let it pull out if it signals, and watch for people.',60000,now);return}
 if(now-CG.show>1500&&!B.hidden){B.hidden=true;CG.k=''}}
/* the kind of street, from the map: said once when it begins */
function streetKind(R,s,v){if(!cfg.city||cfg.lang==='de'||R.base(s).mw||v<2&&!S.ph)return;const r=rails(R,s+25)&&rails(R,s+70)&&rails(R,s+115);if(r&&!S.ra)aside('Trams share this road. Do not stop on the tracks.','rails',24e4)&&(S.ra=true);else if(!r&&!rails(R,s))S.ra=false;const b=(R.jx||[]).find(q=>q.k==='bikest'&&q.s>s-5&&q.s<s+50);if(b)aside('Bicycle street. Cyclists go first here. The limit is 30.','bikest',3e5)}

/* ---------- what the others will do next: a small neural network, learned from the paths of 3300 real cars ----------
 It sees how a car in the lane beside me has moved in its lane during the last 1.4 seconds, and gives the chance that it comes into my lane within 2.5 seconds */
const CNET=/*CUTNET*/null,CUTS={at:-1e9,n:0};
function cutNet(o,v,gap,dv,acc){const H=8,x=[...o,v,gap,dv,acc].map((q,i)=>(q-CNET.mu[i])/CNET.sd[i]);x.push((o[7]-o[0])/.4,(o[7]-o[4])/.3);let a=x;CNET.w.forEach((W,l)=>{a=W.map((r,i)=>{let s=CNET.b[l][i];for(let j=0;j<r.length;j++)s+=r[j]*a[j];return l<CNET.w.length-1?Math.max(0,s):s})});return a.map(q=>1/(1+Math.exp(-q)))}
function cutTick(now){if(!S||!route||!CNET)return;const R=route,s=S.s||0,v=S.sim?S.v:S.gpsV||0,l=A.lane,base=R.base(s);if(!laneOn()||v<4||S.offR){for(const o of A.obj.values())o.cu=0;return}
 const wd=Math.max(2.9,Math.min(3.9,l.r-l.l)),all=[...A.obj.values()].filter(o=>o.k>1&&o.k<6&&o.k!==3&&!o.oncoming&&now-o.s<450&&o.y!=null&&o.uz!=null);let hit=null;
 for(const o of all){const h=o.ch||(o.ch=[]);if(h.length&&now-h.at(-1)[0]<190)continue;if(h.length&&now-h.at(-1)[0]>520)h.length=0;h.push([now,o.y,o.uz]);if(h.length>8)h.shift();
  const ay=Math.abs(o.y),side=Math.sign(o.y);
  if(h.length<8||ay<wd*.42||ay>wd*1.55||o.z<3||o.z>v*1.9+9||o.uz<2.5||(o.age||0)<14||Math.abs(l.k)>.004){o.cu=(o.cu||0)*.6;continue}
  // how far it has left the middle of its own lane towards mine
  const off=h.map(q=>wd-Math.abs(q[1]));if(off[0]>1.15||off.some((q,i)=>i&&Math.abs(q-off[i-1])>.9))continue;
  const lead=all.filter(q=>q!==o&&Math.sign(q.y)===side&&Math.abs(Math.abs(q.y)-wd)<1.4&&q.z>o.z+3).sort((a,b)=>a.z-b.z)[0],gap=lead?Math.min(80,lead.z-o.z):80,p=cutNet(off,o.uz,gap,lead?lead.uz-o.uz:0,(o.uz-h[0][2])/1.4);
  let q=p[1];if(o.bl===(side>0?1:2))q=1-(1-q)*.35;o.cu=(o.cu||0)*.45+q*.55;o.cn=o.cu>.2?(o.cn||0)+1:0;if(o.cn>=2&&o.cu>.42&&(!hit||o.z<hit.z))hit=o}
 if(hit&&cfg.warn&&now-CUTS.at>14000&&hit.z<v*1.5+8){CUTS.at=now;CUTS.n++;const side=hit.y<0?'left':'right';logx('will change into my lane',side,Math.round(hit.z)+' m',hit.cu.toFixed(2));cgShow(`Car on the ${side} moves into your lane`,hit.y<0?-1:1,false,now);if(now-(S.spoke||-1e9)>1200)say(`Careful. The ${hit.k===5?'lorry':'car'} on the ${side} is moving into your lane.`)}}
/* ---------- something without a name on my way: found by the depth network ---------- */
const BLKS={L:[],at:-1e9,on:null};
function blkIn(B,now){const v=S?.gpsV||S?.v||0,dt=Math.min(3,(now-(BLKS.t||now))/1000);BLKS.t=now;for(const q of BLKS.L)q.z-=v*dt;if(!S||!route||S.offR||S.s==null){BLKS.L=[];return}
 const R=route,s=S.s,cars=[...A.obj.values()].filter(o=>now-o.s<700);
 for(const[x,z,w,h,a]of B){const y=side({x,z}),bend=Math.abs(norm(R.head(Math.min(R.len,s+z+4))-R.head(s)));if(Math.abs(y)>1.15||bend>.16||z>30||w<.25)continue;if((R.rbs||[]).some(o=>s+z>o.a-12&&s<o.b+8))continue;if(cars.some(o=>Math.abs(o.z-z)<4+z*.2&&Math.abs(o.x-x)<2.2))continue;
  const q=BLKS.L.find(q=>Math.abs(q.z-z)<2+z*.14&&Math.abs(q.x-x)<1.3);if(q){q.z+=(z-q.z)*.6;q.x+=(x-q.x)*.6;q.w=w;q.h=h;q.n++;q.t=now}else BLKS.L.push({x,z,w,h,n:1,t:now,id:'bk'+(BLKS.i=(BLKS.i||0)+1)})}
 BLKS.L=BLKS.L.filter(q=>now-q.t<1500&&q.z>1.5);const b=BLKS.L.filter(q=>q.n>=3).sort((a,b)=>a.z-b.z)[0];BLKS.on=b||null;
 if(b&&v>2.2&&cfg.warn&&now-BLKS.at>9000&&!(A.lead&&A.lead.z<b.z+3)){BLKS.at=now;logx('something on my way',b.z.toFixed(0)+' m',b.w.toFixed(1)+' wide',b.h.toFixed(1)+' high');cgShow('Something is on the road ahead',0,true,now);beep(980,2);if(cfg.lang!=='de')say('Careful. Something is on the road ahead.',true);keepIt('something on my way',1)}}

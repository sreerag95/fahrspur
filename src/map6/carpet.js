/* ---------- live view and 3D map in one picture ---------- */
/* TRU: can the camera picture be believed? Only a fixed phone that sees the road may paint on the road and warn */
const TRU={cam:true,sure:true,why:'',at:0,bad:0,good:0,nr:0};
function trust(now){const e=EV,v=S?.gpsV||0,sim=!S||S.sim||PH.on||e.hand==null;if(sim){TRU.cam=TRU.sure=true;TRU.why='';return}
 if(roadOn()||laneOn()||v<4)TRU.nr=now;const why=e.blk===2?'away':e.blk?'dark':e.hand?'hand':now-TRU.nr>10000?'road':'';
 if(why){TRU.good=0;TRU.bad||=now;if(TRU.cam&&(why!=='hand'||now-TRU.bad>700)){TRU.cam=false;TRU.at=now;TRU.why=why;logx('camera not used:',why)}else if(!TRU.cam)TRU.why=why}
 else{TRU.bad=0;TRU.good||=now;if(!TRU.cam&&now-TRU.good>1500){TRU.cam=true;TRU.at=now;TRU.why='';logx('camera used again')}}
 const l=laneOn()&&A.lane.conf>.55;TRU.ln=l?TRU.ln||now:0;const sure=TRU.cam&&!why&&(RD.cal>=2||TRU.ln&&now-TRU.ln>2500);if(sure!==TRU.sure){TRU.sure=sure;logx(sure?'lanes on the picture, calibration '+RD.cal:'no lanes on the picture')}}
const CV=()=>cfg.view==='camera'&&seen()&&TRU.cam;
const TRW={hand:'Phone is not fixed. Cars and people around you are not shown',dark:'The camera sees nothing. Cars and people around you are not shown',away:'The camera does not point at the road. Cars and people around you are not shown',road:'The camera does not see the road'};
/* little movements of the phone between two looks */
const BP={p:0,at:0};window.fsBump=p=>{BP.p=p;BP.at=performance.now()};const bump=()=>{const d=performance.now()-BP.at;return d<900?BP.p*Math.exp(-Math.max(0,d-60)/300):0};
/* lit windows, signs and reflections are taken for people at night. Who stands on the road has the feet where the road is */
function ghost(o,m){if(o.k>5&&o.k!==8||o.z<=0)return false;const ft=o.by+o.bh/2;if(ft>m.h-8)return false;const hz=m.h/2+m.f*Math.tan(m.pitch),fall=cfg.hgt*m.f/o.z,tol=Math.max((RD.cal>=2?.028:.034)*m.f,fall*.4)+Math.abs(Math.sin(m.roll||0)*(o.bx-m.w/2));return ft<hz+fall-tol}
function footRoad(o){if(!roadOn()||!A.w)return true;const n=RD.t.length,f=(o.by+o.bh/2)/A.h,a=Math.max(0,Math.floor((o.bx-o.bw-A.w*.07)/A.w*n)),b=Math.min(n-1,Math.floor((o.bx+o.bw+A.w*.07)/A.w*n));for(let i=a;i<=b;i++)if(RD.t[i]<1&&f>RD.t[i]-.03)return true;return false}
/* all lanes at the distance z: [offset from my lane, allowed?, signs on it] */
function lanesAt(R,s,o,wd){const b=R.road(s),L=[],sh=A.shift||0;if(o&&s<o.d){const zone=s>=o.a;for(let i=0;i<o.N;i++){if((i<o.xl||i>=o.N-o.xr)&&!(zone&&b.full))continue;const l=o.m.lanes[i];L.push([(i-o.c-sh)*wd,l.valid?1:0,l.indications])}}else for(let i=0;i<b.n;i++)L.push([(i-b.c-sh)*wd,-1,null]);return [L,b]}
function ownLane(R,s){const m=laneOn(),P=camPath(R,s,Math.min(R.len,s+75),()=>A.base);if(!P)return null;const a=P[0],Q=[];for(const z of[1.1,1.8,2.7,3.6]){const k=z-a.z;Q.push({x:a.x+Math.sin(a.h)*k,y:a.y+Math.cos(a.h)*k,z,h:a.h})}return{P:Q.concat(P),wd:m?Math.max(2.9,Math.min(3.9,A.lane.r-A.lane.l)):3.3}}
const ARO={s:[[-.16,0],[.16,0],[.16,2.7],[.52,2.7],[0,4.3],[-.52,2.7],[-.16,2.7]],r:[[-.16,0],[.16,0],[.16,2.3],[.55,2.3],[.55,1.6],[1.2,2.7],[.55,3.8],[.55,3.1],[-.16,3.1]]};
function kinds(l){const o=new Set();for(const x of l||[])o.add(/left|uturn/.test(x)?'l':/right/.test(x)?'r':'s');return[...o]}
function carpet(R,s,now,under){const G=ownLane(R,s);if(!G)return;const{P,wd}=G,o=R.lm().find(o=>o.d>s+3&&o.d-s<450),k=Math.max(W/A.w,H/A.h),bon=EV.bon||1,yb=(bon-.5)*A.h*k+H/2,low=bon<.985&&yb<H-40;
 if(!TRU.sure||RD.bad)return;const top=skyLine(),off=(p,x,f=0)=>pj(p.x+Math.cos(p.h)*x+Math.sin(p.h)*f,p.y-Math.sin(p.h)*x+Math.cos(p.h)*f,0),D=P.map(p=>[p,...lanesAt(R,s+p.z,o,wd)]),at=z=>{let i=1;while(i<P.length-1&&P[i].z<z)i++;const a=P[i-1],b=P[i],q=Math.max(0,Math.min(1,(z-a.z)/(b.z-a.z||1)));return{x:a.x+(b.x-a.x)*q,y:a.y+(b.y-a.y)*q,h:a.h+norm(b.h-a.h)*q}},near=o?o.d-s:1e9;
 const me0=o&&near<600?lanesAt(R,s+9,o,wd)[0].find(l=>Math.abs(l[0])<wd*.4):null,wrong=TRU.wrong=!!me0&&me0[1]===0;
 const bands=()=>{for(let i=1;i<D.length;i++){const[p,L,b]=D[i-1],[q,M]=D[i];for(const l of L){const n=M.find(e=>Math.abs(e[0]-l[0])<wd*.4);if(!n)continue;const V=[off(p,l[0]-wd/2),off(p,l[0]+wd/2),off(q,l[0]+wd/2),off(q,l[0]-wd/2)];if(!V.every(Boolean))continue;const mine=Math.abs(l[0])<wd*.4,far=Math.max(0,1-q.z/80);
   if(l[1]===1)fill(V,`rgba(46,130,255,${(wrong?.46:.22)*far})`);else if(l[1]===0)fill(V,`rgba(6,10,18,${.44*far})`)}}};
 const lines=al=>{for(let i=1;i<D.length;i++){const[p,L]=D[i-1],[q]=D[i];if(!L.length)continue;const w=(x,c)=>{const V=[off(p,x-.07),off(p,x+.07),off(q,x+.07),off(q,x-.07)];if(V.every(Boolean))fill(V,c)};w(L[0][0]-wd/2,`rgba(255,255,255,${al})`);w(L.at(-1)[0]+wd/2,`rgba(255,255,255,${al})`)}
  const st=D[0][2].mw?18:9;for(let a=Math.ceil((s+1)/st)*st-st;a-s<62;a+=st){const z0=Math.max(1.2,a-s),z1=a-s+st*.45;if(z1<1.6)continue;const L=lanesAt(R,s+z1,o,wd)[0];for(let i=1;i<L.length;i++){const x=(L[i][0]+L[i-1][0])/2,u=at(z0),v=at(z1),V=[off(u,x-.075),off(u,x+.075),off(v,x+.075),off(v,x-.075)];if(V.every(Boolean))fill(V,`rgba(255,255,255,${al})`)}}};
 const marksOn=()=>{if(!o)return;for(let a=o.d-14;a>s+1.5;a-=22){const z=a-s;if(z>62)continue;const u=at(z);for(const[x,ok,ind]of lanesAt(R,a,o,wd)[0]){if(!wrong&&Math.abs(x)<wd*.4)continue;const K=kinds(ind);for(const c of K){const V=ARO[c==='s'?'s':'r'].map(([e,f])=>off(u,x+(c==='l'?-e:e)*(K.length>1&&c!=='s'?1.05:1),f*1.25));if(V.every(Boolean))fill(V,ok?'#ffffff':'#ffffff66')}}}};
 /* change lanes: arrows that run from my lane to the right one */
 const move=()=>{if(!o||near>600||near<12)return;const L=lanesAt(R,s+9,o,wd)[0],me=L.find(l=>Math.abs(l[0])<wd*.4);if(!me||me[1]!==0)return;const T=L.filter(l=>l[1]===1).sort((a,b)=>Math.abs(a[0])-Math.abs(b[0]))[0];if(!T)return;const d=Math.sign(T[0]),n=Math.max(3,Math.round(Math.abs(T[0])/1.3));for(let i=0;i<n;i++){const t=((i+now/700)%n)/n,x=T[0]*t,u=at(9.5),V=[[0,-1],[.6,0],[0,1],[.4,1],[1,0],[.4,-1]].map(([e,f])=>off(u,x+d*e,t*2+f*1.7));if(V.every(Boolean)){g.globalAlpha=Math.min(1,3*t+.25,3*(1-t)+.25);fill(V,'#ffc400');g.strokeStyle='#000a';g.lineWidth=2;g.stroke();g.globalAlpha=1}}};
 {g.save();g.beginPath();g.rect(0,top,W,(low?yb-8:H)-top);g.clip();bands();lines(.75);marksOn();g.restore()}
 move()}


/* ---------- where things really are, now ----------
   The camera tells where something WAS a moment ago. Here every thing seen gets its place on the road, its own speed and its size,
   worked out from its outline, my speed and my turning; and from that the place where it is at this moment. */
const TK={M:new Map(),H:[],AG:.11,RH:[1.7,1.6,1.5,1.6,3.1,3.3,.9,.7,3.5,1],SH:[.2,.17,.16,.17,.3,.75,.15,.1,.3,.3],SU:[1.4,5,14,12,11,12,.01,.01,9,2],QA:[1.3,1.6,3,3,2,2,.01,.01,1.5,2.5]};
const tkGrp=k=>k===6||k===7?'l':k===0||k===9?'p':k===1||k===3?'b':'v';
/* how the car turns: the gyroscope knows it exactly. The bends of the map are only a makeshift. A change of the source makes no jump */
function tkTurn(tn){const now=tn*1000,g=GY.h!=null&&now-GY.t<700,h=g?GY.h+(GY.r||0)*Math.min(.3,(now-GY.t)/1000):S.gy??(laneOn()&&route&&S.s!=null?route.head(S.s+4)-A.lane.th:S.hd??0),l=TK.H.at(-1);if(TK.src!==g){TK.o=l&&tn-l[0]<1?norm(l[1]-h):0;TK.src=g}TK.H.push([tn,h+(TK.o||0)])}
function tkHead(t){const H=TK.H;if(!H.length)return 0;let i=H.length-1;if(t>=H[i][0]){if(i<1)return H[i][1];const a=H[i-1],b=H[i],r=norm(b[1]-a[1])/Math.max(.004,b[0]-a[0]);return b[1]+Math.max(-1,Math.min(1,r))*Math.min(.12,t-b[0])}while(i>0&&H[i-1][0]>t)i--;const b=H[i],a=H[Math.max(0,i-1)],k=b[0]>a[0]?Math.max(0,Math.min(1,(t-a[0])/(b[0]-a[0]))):0;return a[1]+norm(b[1]-a[1])*k}
/* the same thing some moments later: [right, ahead, own speed right, own speed ahead] */
function tkAt(q,t){const d=Math.max(0,Math.min(1.2,t-q.t)),v=S?.v||0,a=norm(tkHead(t)-q.h),c=Math.cos(a),s=Math.sin(a),x=q.x+q.ux*d,z=q.z+(q.uz-v)*d;return[x*c-z*s,x*s+z*c,q.ux*c-q.uz*s,q.ux*s+q.uz*c]}
function tkStep(q,t){const d=Math.max(0,Math.min(1.2,t-q.t)),[x,z,ux,uz]=tkAt(q,t),k=q.k,A=TK.QA[k]**2*(q.wild||1),P=q.P;q.x=x;q.z=Math.max(1,z);q.ux=ux;q.uz=uz;q.h=tkHead(t);q.t=t;
 // spread of [z,uz,H], and of [x,ux]
 const[a,b,c,e,f,g]=P;P[0]=a+2*d*b+d*d*e+A*d**4/4;P[1]=b+d*e+A*d**3/2;P[2]=c+d*f;P[3]=e+A*d*d;P[4]=f;P[5]=g+1e-6;const X=q.X,B=(k===0||k===9?1.6:1.1)**2;X[0]+=2*d*X[1]+d*d*X[2]+B*d**4/4;X[1]+=d*X[2]+B*d**3/2;X[2]+=B*d*d}
/* one measured number y = f(z,H), with its slopes and its spread */
function tkFit(q,r,hz,hh,s2){const P=q.P,[a,b,c,e,f,g]=P,u=a*hz+c*hh,v=b*hz+f*hh,w=c*hz+g*hh,S0=u*hz+w*hh+s2,n=r*r/S0;if(n>12){q.odd=(q.odd||0)+1;if(q.odd<4)return false;s2*=n/6;P[3]+=30}else q.odd=Math.max(0,(q.odd||0)-.5);const S1=u*hz+w*hh+s2,k1=u/S1,k2=v/S1,k3=w/S1;q.z=Math.max(1.2,Math.min(200,q.z+k1*r));q.uz=Math.max(-65,Math.min(65,q.uz+k2*r));q.H=Math.max(.5,Math.min(5,q.H+k3*r));P[0]=a-k1*u;P[1]=b-k1*v;P[2]=c-k1*w;P[3]=e-k2*v;P[4]=f-k2*w;P[5]=g-k3*w;return true}
/* first guess of its speed, from the side of the road where it is. The camera corrects it within a second */
function tkGuess(q,m){const v=S?.v||0,R=route;if(!R||S?.s==null)return;const l=m.lane,y=q.z<28&&l?.on&&l.conf>.35?q.x-l.th*q.z-l.k*q.z*q.z/2-(l.l+l.r)/2:(()=>{const h=S.gy??S.hd??tkHead(q.t),c=Math.cos(h),n=Math.sin(h),p=R.at(S.s),X=q.x*c+q.z*n,Y=q.z*c-q.x*n;let bd=1e9,o=0;for(let a=S.s+q.z*.6;a<=S.s+q.z*1.35+4;a+=4){const e=R.at(Math.min(R.len,a)),dx=p[0]+X-e[0],dy=p[1]+Y-e[1],d=dx*dx+dy*dy;if(d<bd){bd=d;const H=R.head(Math.min(R.len,a));o=dx*Math.cos(H)-dy*Math.sin(H)}}return o})(),b=R.road(Math.min(R.len,S.s+q.z)),mw=R.base(S.s).mw;let u=0,e=8;if(Math.abs(y)<1.8){u=v*.6;e=8}else if(y<0&&!mw&&(b.nb||b.n<2)&&y>-9){u=-Math.max(v,7)*.85;e=9}else if(mw||y>0&&b.n>1){u=v*.9;e=8}q.uz=u;q.P[3]=e*e}
function tkIn(m,now){if(!S||PH?.cur&&S.ph&&S?.ph){TK.M.clear();return}const t=now/1000-(m.ag>0&&m.ag<.6?m.ag:TK.AG),seen_=new Set(m.obj.map(o=>o.id)),cr=Math.cos(m.roll||0),sr=Math.sin(m.roll||0),cam=cfg.hgt||1.25;
 for(const o of m.obj){const k=o.k;if(k>9||!(o.z>0))continue;let id=TK.al?.get(o.id)??o.id,q=TK.M.get(id);
  // the camera sometimes gives the same thing a new number
  if(!q){let bd=1;for(const[i,e]of TK.M){if(seen_.has(i)||[...(TK.al||[])].some(([a,b])=>b===i&&seen_.has(a))||tkGrp(e.k)!==tkGrp(k)||t-e.t>1)continue;const[x,z]=tkAt(e,t),d=Math.max(Math.abs(z-o.z)/(2+o.z*.16),Math.abs(x-o.x)/(1+o.z*.02));if(d<bd){bd=d;q=e;id=i}}if(q){(TK.al||=new Map).set(o.id,id);if(TK.al.size>80)TK.al.delete(TK.al.keys().next().value)}}
  const u=o.bx-m.w/2,vb=o.by+o.bh/2-m.h/2,u2=u*cr+vb*sr,v2=-u*sr+vb*cr,be=Math.tan(Math.atan(v2/m.f)-(m.pitch||0)),low=o.by+o.bh/2>m.h-6,side_=Math.abs(u)+o.bw/2>m.w/2-6,top=o.by-o.bh/2<4,air=k===6||k===7,H0=TK.RH[k]??1.5;
  let raw=1/Math.max(1/160,Math.min(.5,air||be/cam<1/150?o.bh/m.f/H0:be/cam));
  if(!q){q={k,x:o.x,z:o.z,ux:0,uz:0,H:H0,t,h:tkHead(t),age:-1,P:[(o.z*.25)**2,0,o.z*.25*TK.SH[k]*.8,TK.SU[k]**2,0,(TK.SH[k]??.2)**2],X:[1,0,k===0?1:.6],nat:Math.abs(raw/o.z-1)>(o.age<4?.35:.6),n:0};if(!q.nat)q.z=raw;if(tkGrp(k)==='v')tkGuess(q,m);TK.M.set(id,q)}
  else if(o.age===q.age&&o.age<30&&o.bx===q.bx&&o.by===q.by){o.id=id;tkOut(o,q,t,m);continue} // not seen again since: only carried on
  else{if(k!==q.k){if(tkGrp(k)!==tkGrp(q.k)||q.kn===k&&++q.kc>3){q.H=H0;q.P[5]=TK.SH[k]**2;q.P[2]=q.P[4]=0;q.k=k;q.kc=0}else if(q.kn!==k){q.kn=k;q.kc=0}}tkStep(q,t)}
  q.age=o.age;q.bx=o.bx;q.by=o.by;q.n++;
  const z0=q.z;if(q.nat){const s=(o.z*.05+.2)**2;tkFit(q,o.z-q.z,1,0,s)}
  else{const good=RD.cal>=3?.0045:RD.cal>=2?.007:.014;
   if(!air&&!low&&be/cam>1/150){const y=be/cam,s=Math.hypot(good,1.2/m.f,.015*o.bh/m.f)/cam*1.5;tkFit(q,y-1/q.z,-1/q.z/q.z,0,s*s)}
   if(!low&&!top&&!(side_&&k!==0)){const y=o.bh/m.f,s=Math.hypot(.9,.026*o.bh)/m.f;tkFit(q,y-q.H/q.z,-q.H/q.z/q.z,1/q.z,s*s)}
   else if(low&&q.n<2)q.z=o.z}
  q.x*=q.z/z0; // a corrected distance is no step to the side
  {const x=q.nat?o.x:(u2/m.f+(m.yaw||0))*q.z,X=q.X,s=(q.z*.0045+.05+(side_?.5:0))**2,r=x-q.x,S0=X[0]+s,w=r*r/S0>16?.35:1,a=X[0]/S0*w,b=X[1]/S0*w;q.x+=a*r;q.ux=Math.max(-12,Math.min(12,q.ux+b*r));const p=X[0],c=X[1];X[0]-=a*p;X[1]-=a*c;X[2]-=b*c}
  o.id=id;tkOut(o,q,t,m)}
 for(const[i,q]of TK.M)if(now/1000-q.t>1.3)TK.M.delete(i)}
function tkOut(o,q,t,m){const p=tkAt(q,t);o.x=p[0];o.z=Math.max(1,p[1]);o.vz=q.uz-(S?.v||0);o.tk=q}
/* somebody comes into my way only if both ways of measuring say so. Who runs is believed sooner */
const vyOf=(a,b)=>{const m=(a+b)/2;return Math.abs(b)>1.7&&a*b>=0&&Math.abs(m)>.85?(Math.abs(m)>1.25?m:b*.75):a*b<=0?0:Math.abs(a)<Math.abs(b)?a:b};

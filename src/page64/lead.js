/* ---------- the lead car ----------
 A yellow car drives ahead on my route, like the follow-me car at an airport. It shows lane, indicator and speed.
 It never shows that the way is free: at lights, give way, stop, zebra and rail crossings and before turning left it waits at the line,
 and fades away when I come close. What happens there is my decision. Behind the line it goes on ahead of me. */
const LC={R:null,s:0,v:0,a:0,x:0,o:null,hold:null,past:-1,bk:0,bl:0,blT:0},CL_=4.7;
function lcHolds(R){const k=(R.jx||[]).length+'|'+R.man.length+'|'+(R.trm||[]).length;if(R._lc&&R._lc.k===k)return R._lc.l;const l=[];
 for(const q of R.jx||[]){if(!/^(sig|ped|stop|give|zebra|rail)$/.test(q.k))continue;if(R.base(q.s).mw)continue;const at=q.s-(q.k==='sig'?5:3),p=l.at(-1);if(p&&at-p.s<(q.k==='zebra'||p.k==='zebra'?14:28))continue;l.push({s:at,k:q.k})}
 for(const m of R.man){const rb=/^(roundabout|rotary)$/.test(m.type),lf=/^(turn|end of road|continue)$/.test(m.type)&&/left|uturn/.test(m.mod||'')&&!/slight/.test(m.mod||''),er=m.type==='end of road';if(!rb&&!lf&&!er||R.base(Math.max(0,m.d-15)).mw)continue;if(l.some(q=>q.s>m.d-50&&q.s<m.d+4))continue;l.push({s:Math.max(6,m.d-(rb?5:8)),k:rb?'give':'turn'})}
 l.push({s:R.len,k:'end'});l.sort((a,b)=>a.s-b.s);R._lc={k,l};return l}
/* the speed a careful driver has at this point: bends and turns by their radius, and the limit */
function lcV(R,s){const h=Math.abs(norm(R.head(Math.min(R.len,s+8))-R.head(Math.max(0,s-8))))/16;return Math.max(3.5,Math.sqrt(3/Math.max(h,.0012)))}
function lcTurn(R,s,v){let b=0,why='';const mw=R.base(s).mw,m=R.man.find(m=>m.d>s-(/^(turn|end of road)$/.test(m.type)?13:7)&&!/^(depart|arrive|new name|notification)$/.test(m.type));
 if(m){const d=m.d-s,md=m.mod||'',L=/left|uturn/.test(md)?-1:/right/.test(md)?1:0,sl=/slight/.test(md);
  if(/^(turn|end of road)$/.test(m.type)||m.type==='continue'&&!sl){if(L&&d<Math.max(42,v*4.5)){b=L;why='turn'}}
  else if(/ramp/.test(m.type)){if(L&&d<(mw?320:Math.max(60,v*5))){b=L;why='exit'}}
  else if(m.type==='merge'){if(L&&d<170){b=L;why='join'}}
  else if(/^(exit roundabout|rb exit)$/.test(m.type)){const e=(R.rbs||[]).find(e=>m.d>e.a&&m.d<=e.b+12);if(d<22&&(!e||s>e.a+4)){b=1;why='out'}}}
 if(!b){const e=(R.rbs||[]).find(e=>s>e.a+6&&s<e.b+3);if(e&&e.b-s<Math.max(16,v*2.2)){b=1;why='out'}else if(e)return[0,'']}
 /* only a real change into the lane for the next turn. Behind a turn the line drifts back to the middle: that is no signal */
 const o=R.lm().find(o=>s>=o.a-Math.max(30,v*2.6)&&s<o.d-4);if(!b&&o&&!(R.lm().some(q=>q!==o&&s>=q.d-4&&s<q.d+62)))for(const z of[8,20,Math.max(30,v*2.6)]){const dx=R.lat(Math.min(o.d-5,s+z))-R.lat(s);if(Math.abs(dx)>.55){b=Math.sign(dx);why='lane';break}}
 return[b,why]}
function lcStep(R,s,dt,now){
 const off=cfg.lead===''||R.free||S.offR||!S.sim&&(S.acc>45||now-(S.lastFix||0)>5000)||R.len<60,v=S.sim?S.v:Math.max(0,S.v||0);
 if(LC.R!==R||s<LC.my-40||s>LC.my+150){LC.R=R;LC.new=true;LC.a=0;LC.past=-1}LC.my=s;
 if(off){LC.a=Math.max(0,LC.a-dt*3);if(LC.a<=0){LC.new=true;LC.o=null;return}}
 /* the next line, until I have driven over it myself */
 const H=lcHolds(R);let h=null;for(const q of H){if(q.s<=LC.past)continue;if(s+CL_>q.s+(v>1?1.5:12)&&q.k!=='end'){LC.past=q.s;LC.go=now;LC.s=Math.max(LC.s,s+1);LC.v=Math.max(LC.v,v+7);continue}h=q;break}
 let gap=Math.max(15,Math.min(60,9+v*1.65));const ld=!S.sim&&A.lead&&A.lead.z<gap+7&&v>1?A.lead.z:0;if(ld)gap=Math.max(gap,ld+CL_+6);
 /* what comes: bends and lower limits, seen from where the lead car is */
 let slow=false,lim=0;for(let d=0;d<=70;d+=7){const q=Math.min(R.len,LC.s+d);if(Math.sqrt(lcV(R,q)**2+3.4*d)<v-1.4){slow=true;break}}
 {const l0=limit(R,s),l=LC.s+12<R.len?mapLim(R,LC.s+12):0;if(l&&l<900&&(!l0.v||l<l0.v)&&!l0.cam){lim=l;if(v>l/3.6+.8)slow=true}}
 if(slow&&v>4)gap*=.8;
 const stop=h?h.s-CL_:1e9;
 /* a line comes: it drives there early and waits, so that I see from far where the line is */
 if(h&&h.k!=='end'&&stop-s<Math.min(95,gap*2.3))gap=Math.max(gap,Math.min(95,gap*2.3));
 if(LC.new){LC.new=false;LC.s=Math.max(s,Math.min(s+gap,stop,R.len-.6));LC.v=v;LC.x=R.lat(LC.s)}const room=stop-LC.s;let want=v+(s+gap-LC.s)*.75;want=Math.max(0,Math.min(want,v+(now-(LC.go||-1e9)<3000?16:12)));if(room<120)want=Math.min(want,Math.sqrt(Math.max(0,2*4.5*room)));
 LC.v+=Math.max(-9*dt,Math.min((now-(LC.go||-1e9)<3000?16:7)*dt,want-LC.v));if(room<=.15&&room>-3)LC.v=0;LC.s=Math.min(R.len,LC.s+LC.v*dt);if(room>0&&LC.s>stop)LC.s=stop;if(LC.s<s)LC.s=s;
 const wv=Math.min(LC.v,v+3),wait=!!h&&room<Math.max(3,wv*wv/5.2+4),pk=CO.pick?.t,green=wait&&h.k==='sig'&&pk&&pk.light===3&&Math.abs(s+pk.z-h.s)<20;
 let br=wait&&!green||slow&&v>3||v<.4;if(br)LC.bk=now;else if(now-LC.bk<450)br=true;
 const c=LC.s-s-CL_,al=off?0:sm((c-1)/5)*(LC.s>=R.len-.5?0:1);LC.a+=Math.max(-dt*4,Math.min(dt*2.6,al-LC.a));
 let[b,why]=lcTurn(R,LC.s,Math.max(v,LC.v));if(b!==LC.bl){if(b||now-LC.blT>900){LC.bl=b;LC.blT=now;LC.why=why}else b=LC.bl}else if(b){LC.why=why}
 let x=R.lat(LC.s);if(laneOn()){const k=sm((LC.s-s-3)/34);x=A.base+(x-A.base)*k}LC.x+=(x-LC.x)*Math.min(1,dt*5);const x2=R.lat(Math.min(R.len,LC.s+6)),yaw=Math.atan2(x2-R.lat(LC.s),6);
 const rl=R.head(Math.min(R.len,LC.s+CL_)),bd=wait&&!green&&h.k!=='end'?h.k==='zebra'?'Look':h.k==='turn'?LC.bl<0?'\u2190 Wait':'Wait':'Wait':lim?String(lim):LC.bl?LC.bl<0?'\u2190':'\u2192':'\u2191';
 LC.o={s:LC.s,x:LC.x,yaw,h:rl,a:LC.a,brake:br,blink:LC.bl&&(now-LC.blT)%700<390?LC.bl:0,side:LC.bl,board:bd,wait,lim:!!lim&&!wait,hold:h&&room<60?h.s:null,k:h?.k,v:LC.v}}
/* the same car in the live camera picture: photographed from the 3D model, 11 angles, with every state of its lamps */
const LCI=new Image();LCI.src='lead.webp';const lcSeen=()=>CV()&&LC.o&&LC.o.a>.25&&LC.shown;
function lcCam(R,s){const o=LC.o;LC.shown=false;if(!o||o.a<.03||o.s-s<8||!TRU.sure||!LCI.naturalWidth||!S.sim&&A.lead&&A.lead.z<o.s-s+2)return;const h=R.head(Math.min(R.len,o.s+2)),h0=R.head(o.s),X=R.at(o.s)[0]+Math.cos(h0)*o.x,Y=R.at(o.s)[1]-Math.sin(h0)*o.x,p=pj(X,Y,0),q=pj(X,Y,1);if(!p||!q)return;const u=p[1]-q[1];if(u<4||p[0]<-u*3||p[0]>W+u*3)return;LC.shown=true;
 const e=[X-E[0],Y-E[1]],a=-norm(h+o.yaw*.7-Math.atan2(e[0],e[1])),i=Math.max(0,Math.min(10,Math.round(a/(12*RAD))+5)),r=(o.brake?3:0)+(o.blink<0?1:o.blink>0?2:0),k=u/68.3,al=o.a;
 g.save();g.globalAlpha=al*.45;g.fillStyle='#000';g.beginPath();g.ellipse(p[0],p[1]-u*.03,u*1.12,u*.13,0,0,7);g.fill();g.globalAlpha=al;g.drawImage(LCI,i*372,r*130,372,130,p[0]-186*k,p[1]-121*k,372*k,130*k);
 /* the board on the roof: never too small to read */
 const bh=Math.max(26,u*.8),bw=bh*(o.wait&&o.board.length>4?3.1:2.3),bx=p[0]-bw/2,by=p[1]-u*1.55-bh;g.fillStyle='#0c0e10';g.beginPath();g.roundRect(bx,by,bw,bh,bh*.14);g.fill();g.fillRect(p[0]-bw*.3,by+bh,bh*.09,u*.14);g.fillRect(p[0]+bw*.3-bh*.09,by+bh,bh*.09,u*.14);g.strokeStyle='#ffffff50';g.lineWidth=1.5;g.beginPath();g.roundRect(bx,by,bw,bh,bh*.14);g.stroke();
 const cx1=p[0],cy1=by+bh/2;g.strokeStyle=g.fillStyle=o.wait?'#ff5a4a':'#ffc21a';if(/^[\u2190-\u2192]$/.test(o.board)){const d=o.board==='\u2190'?-1:o.board==='\u2192'?1:0,z=bh*.3;g.lineWidth=bh*.15;g.lineCap=g.lineJoin='round';g.beginPath();if(d){g.moveTo(cx1-d*z*1.7,cy1);g.lineTo(cx1+d*z*1.6,cy1);g.moveTo(cx1+d*z*.75,cy1-z);g.lineTo(cx1+d*z*1.7,cy1);g.lineTo(cx1+d*z*.75,cy1+z)}else{g.moveTo(cx1,cy1+z);g.lineTo(cx1,cy1-z);g.moveTo(cx1-z,cy1-z*.1);g.lineTo(cx1,cy1-z*1.05);g.lineTo(cx1+z,cy1-z*.1)}g.stroke()}
 else{if(o.lim){g.fillStyle='#fff';g.beginPath();g.arc(cx1,cy1,bh*.43,0,7);g.fill();g.strokeStyle='#e01b22';g.lineWidth=bh*.1;g.stroke();g.fillStyle='#111'}g.font=`700 ${bh*(o.lim?.42:.62)}px -apple-system,system-ui`;g.textAlign='center';g.textBaseline='middle';g.fillText(o.board,cx1,cy1+bh*.03)}g.restore()}

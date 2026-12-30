/* ---------- who goes first, at every junction, also where I only drive straight on ----------
 The camera has the last word, then signs that were read on earlier drives, then the map, then the rule. What is only guessed is never said as "you go first". */
const PR={R:null,k:'',J:[],sg:null,told:new Map(),st:'',stS:-1e9,zone:0,at:0,cur:null,x:{t:0,n:0},n:0};
const PRW={residential:1,living_street:0,unclassified:1,road:1,tertiary:2,tertiary_link:2,secondary:3,secondary_link:3,primary:4,primary_link:4,trunk:5,trunk_link:5};
/* signs that the camera has read are remembered with their place: the next drive knows them before they can be seen */
const SM={L:null,all(){return this.L||=store.get('sgm',[])},add(c,t){if(!S||S.sim||!S.ll||!route||!/^(20[56]|30[1678]|274-|274\.|325\.|310|311)/.test(c)||!TRU.cam)return;const R=route,s=(S.s||0)+Math.max(0,t.z||0),ll=R.toLL(R.raw(Math.min(R.len,s))).map(v=>+v.toFixed(5)),h=+R.head(Math.min(R.len,s)).toFixed(2),L=this.all(),o=L.find(q=>km(q.ll,ll)<26&&Math.abs(norm(q.h-h))<.6&&(q.c===c||/^274/.test(q.c)&&/^274/.test(c)||/^(20[56]|30[167])/.test(q.c)&&/^(20[56]|30[167])/.test(c)));if(o){o.n=o.c===c?(o.n||1)+1:1;o.c=c;o.t=Date.now()}else L.push({c,ll,h,n:1,t:Date.now()});if(L.length>2500)L.splice(0,L.length-2500);store.set('sgm',L);if(route)route._sm=null},
 on(R){if(R._sm&&R._smn===this.all().length)return R._sm;const o=[];if(this.all().length){const a=R.toLL(R.at(0));for(const q of this.all()){if(km(a,q.ll)>R.len+3000)continue;const n=R.near(q.ll);if(n.d<16&&Math.abs(norm(R.head(n.s)-q.h))<.6)o.push({c:q.c,s:n.s,n:q.n})}}R._smn=this.all().length;return R._sm=o.sort((x,y)=>x.s-y.s)}};
/* the tags of the road that I am on */
function prOwn(R,s){const p=R.raw(s),h=R.head(s);let b=null,bd=8;for(const e of WY.W.values()){const t=e.tags||{};if(!(t.highway in PRW))continue;const g=e.geometry;if(!g)continue;const P=e.xy&&e.xyR===R?e.xy:(e.xyR=R,e.xy=g.map(q=>R.toXY([q.lon,q.lat])));for(let i=1;i<P.length;i++){const a=P[i-1],c=P[i],l=Math.hypot(c[0]-a[0],c[1]-a[1]);if(l<.5||Math.abs(p[0]-a[0])>l+9||Math.abs(p[1]-a[1])>l+9)continue;const d=Math.abs(norm(Math.atan2(c[0]-a[0],c[1]-a[1])-h));if(d>.5&&d<2.64)continue;const k=Math.max(0,Math.min(1,((p[0]-a[0])*(c[0]-a[0])+(p[1]-a[1])*(c[1]-a[1]))/l/l)),D=Math.hypot(a[0]+(c[0]-a[0])*k-p[0],a[1]+(c[1]-a[1])*k-p[1]);if(D<bd){bd=D;b=t}}}return b}
/* all streets that meet mine between a and b, put together to junctions */
function prList(R,a,b){const M=mouths(R,a,b).filter(e=>e.t&&e.t.highway in PRW),G=[];for(const e of M){const g=G.at(-1);if(g&&e.s-g.s0<17)g.M.push(e),g.s=(g.s+e.s)/2;else G.push({s0:e.s,s:e.s,M:[e]})}
 const N=[];for(const[k,p]of R.jxr||[])if(k==='give'||k==='stop')N.push([k,R.toXY(p)]);
 return G.filter(g=>!(R.rbs||[]).some(o=>g.s>o.a-14&&g.s<o.b+14)&&!isMw(R,g.s)).map(g=>{const s=g.s,o=prOwn(R,Math.max(0,s-14))||{},base=R.base(Math.max(0,s-14)),rank=PRW[o.highway]??(base.ms&&base.ms<=30?1:2),ms=lmNow(o,'forward')||R.vmx?.[Math.round(s/10)]||base.ms||0,r=R.at(s),h=R.head(s),man=R.man.find(m=>Math.abs(m.d-s)<17&&!/^(lane|rb exit|arrive|depart)$/.test(m.type));
  // a give way or stop sign that stands at the end of the other street: that street waits
  const arms=g.M.map(e=>{const w=N.some(([,p])=>{const x=p[0]-r[0],y=p[1]-r[1],side=x*Math.cos(h)-y*Math.sin(h),f=x*Math.sin(h)+y*Math.cos(h);return side*e.side>2.5&&Math.abs(side)<30&&Math.abs(f)<16});return{side:e.side,from:e.from!==false,rank:PRW[e.t.highway],wait:w||e.t.highway==='living_street',q:e.q,name:e.nm}});
  const at=(k,x,y)=>jxAt(R,k,s-x,s+y).length>0;let st='',sure=0;
  if(at('sig',45,28))st='sig';else if(jxAt(R,'stop',s-32,s-1).length)st='stop',sure=1;else if(jxAt(R,'give',s-32,s-1).length)st='give',sure=1;
  else{const come=arms.filter(q=>q.from),right=come.filter(q=>q.side>0&&!q.wait),left=come.filter(q=>q.side<0&&!q.wait);if(o.highway==='living_street'&&come.some(q=>q.rank>0))st='give',sure=.6;else if(/^(designated|yes)/.test(o.priority_road||''))st='main',sure=1;else if(!come.length||!right.length&&!left.length)st=come.length?'main':'',sure=come.length?.7:0;
   else if(rank<=1&&(!ms||ms<=30)&&Math.max(...come.map(q=>q.rank))<=1)st=right.length?'right':'left',sure=.6;else if(rank>=2&&Math.max(...come.map(q=>q.rank))<rank)st='look';else st=rank<=1&&Math.max(...come.map(q=>q.rank))>=2?'look':'look'}
  return{s,st,sure,arms,man,rank,ms}}).filter(j=>j.st)}
/* what the camera, or an earlier drive, says about the next junction */
function prFix(R,J,s){const c=PR.sg,use=(q,mem)=>{if(q.c==='206')return'stop';if(q.c==='205')return'give';return'main'};
 if(c&&c.R===R){const between=PR.J.filter(j=>j.s>c.s+3&&j.s<J.s-3).length,turned=R.man.some(m=>m.d>c.s+4&&m.d<J.s-18&&/left|right|round/.test((m.mod||'')+m.type)&&!/fork|lane/.test(m.type));if(!turned&&(c.c==='306'?J.s-c.s<900:!between&&J.s>c.s-6&&J.s-c.s<75))return[use(c),1]}
 const m=SM.on(R).filter(q=>/^(20[56]|30[1267])/.test(q.c)&&q.s<J.s+4&&q.s>J.s-(q.c==='306'?500:60)).at(-1);if(m&&m.c!=='307'&&!(m.c!=='306'&&PR.J.some(j=>j.s>m.s+3&&j.s<J.s-3)))return[use(m),.9];return null}
function prSign(c,t){if(/^(20[56]|30[167])$/.test(c)&&route&&S){const o=PR.sg;PR.sg=c==='307'?null:{c,s:(S.s||0)+Math.max(0,t.z||0)-(c==='306'?2:0),R:route};if(!o||o.c!==c)logx('priority sign',c);PR.n++}if(c==='274.1')PR.zone=1;else if(/^(274\.2|310|311)$/.test(c))PR.zone=0;SM.add(c,t)}
const PRT={right:['Give way to the right','red'],left:['Left waits for you','ok'],main:['You go first','ok'],give:['Give way','red'],stop:['Stop at the line','red'],look:['Look for the sign','q'],sig:['Traffic light','q']};
/* what to do, in the words of the driver's own manoeuvre */
function prSay(J,first){const m=J.man,L=m&&/left/.test(m.mod||''),k=J.st;
 if(k==='stop')return L?'Stop sign ahead. Stop at the line, then let both sides and oncoming cars go first.':'Stop sign ahead. Stop at the line, then give way to both sides.';
 if(k==='give')return L?'You must give way there, also to oncoming cars.':'You must give way there.';
 if(k==='right')return L?'No priority there. Cars from the right and oncoming cars go first.':first?'Right before left. If there is no sign, cars from the right go first.':'Give way to the right.';
 if(k==='left')return L?'Wait for oncoming cars there. The left street must wait for you.':first?'Street on the left. If there is no sign, you go first.':'Left street. You go first.';
 if(k==='main'&&J.sure<.9)return L?'The side street must wait there. Oncoming cars go first.':'You go first here. The side street must wait.';if(k==='main')return L?'You are on the priority road. Oncoming cars still go first.':'You are on the priority road. Side streets must wait.';return''}
function prTick(){const now=performance.now(),B=$('prio');if(mode!=='drive'||!S||!route||S.offR||cfg.lang==='de'||!cfg.pri){if(!B.hidden){B.hidden=true;document.body.classList.remove('prion')}PR.cur=null;return}
 const R=route,s=S.s||0,v=S.sim?S.v:S.gpsV||0,k=Math.floor(s/150)+'|'+WY.n+'|'+(R.jx?1:0)+'|'+(R.jxr?.length||0)+'|'+(R.vmx?1:0)+PR.n;
 if(PR.R!==R){PR.R=R;PR.sg=null;PR.told.clear();PR.stS=-1e9;PR.st='';PR.k=''}
 if(k!==PR.k){PR.k=k;try{PR.J=prList(R,Math.max(0,s-25),Math.min(R.len,s+520));for(const j of PR.J){const f=prFix(R,j,s);if(f&&j.st!=='sig'){j.map=j.st;j.st=f[0];j.sure=f[1]}}}catch(e){if(!PR.er)logx('priority',String(e.stack||e).slice(0,200));PR.er=1;PR.J=[]}}
 const J=PR.cur=PR.J.find(j=>j.s>s-3&&j.s-s<Math.max(75,v*9)),d=J?J.s-s:1e9;
 // a lit traffic light overrules every sign
 const lit=CO.pick?.t&&now-CO.pick.t.s<900&&CO.pick.t.z<d+30,q=J&&(lit?'sig':J.st),show_=q&&q!=='sig'&&d<Math.max(60,v*8);
 if(B.hidden===!!show_){B.hidden=!show_;document.body.classList.toggle('prion',!!show_)}if(show_){const[T,c]=PRT[q],key=Math.round(J.s)+q;if(B.dataset.k!==key){B.dataset.k=key;B.className=c;B.querySelector('b').textContent=q==='main'&&J.man&&/left/.test(J.man.mod||'')?'Priority, but oncoming first':T;prDraw(B.querySelector('svg'),R,J,q)}const z=d<22?'now':'in '+Math.round(d/10)*10+' m';if(B.querySelector('small').textContent!==z)B.querySelector('small').textContent=z}
 if(!J||lit||cfg.mute)return prCross(R,J,d,v,now,q);
 // the voice: at a turn well before the turn itself is said, otherwise about five seconds before
 const id=Math.round(J.s/10),nd=S.nextD??1e9,nn=Math.max(28,v*4.5),mine=!!J.man,win=mine?d<nn+v*6+14&&d>nn+v*2.4+3:d<v*5.5+14&&d>v*1.6+5&&!(nd>nn-3&&nd<nn+v*(/right|give|stop/.test(J.st)?1.2:3))&&!(nd>0&&nd<nn&&now-(S.spoke||-1e9)<4200);
 const must=/right|give|stop/.test(J.st);if(win&&v>1.5&&J.sure>=.6&&!PR.told.has(id)&&now-(S.spoke||-1e9)>2300){const first=!PR.told.has(J.st),same=J.st==='main'&&PR.st==='main'&&s-PR.stS<900&&!mine||J.st==='left'&&PR.st==='left'&&s-PR.stS<120;if(!same&&(must||cfg.pri==='1')){const x=prSay(J,first);if(x){PR.told.set(id,now);PR.told.set(J.st,now);PR.st=J.st;PR.stS=s;logx('priority',J.st,Math.round(d)+' m',J.map&&J.map!==J.st?'sign instead of '+J.map:'',J.sure);sayT(x)}}}
 prCross(R,J,d,v,now,q)}
/* somebody really comes from the right while I have to let him go: the camera sees it */
function prCross(R,J,d,v,now,q){PR.x.on=false;if(!J||!/^(right|give|stop)$/.test(q||'')||d>48||!seen()||!TRU.cam)return;const o=[...A.obj.values()].find(o=>(o.k>1&&o.k<6||o.k===1)&&now-o.s<350&&(o.age||0)>4&&(o.y??0)>3.2&&o.y<32&&o.z>Math.max(4,d-9)&&o.z<d+20&&(o.ux??0)<-1.3&&Math.abs(o.uz??0)<7);
 if(o)PR.x.n++;else PR.x.n=Math.max(0,PR.x.n-1);if(PR.x.n<3)return;PR.x.on=true;ONE.pr=now;if(now-PR.x.t>9000){PR.x.t=now;logx('car from the right',Math.round(o?.z||0)+' m');beep(760,1);sayT(o&&o.k===1?'Cyclist from the right.':'Car from the right.',true)}}
/* a small picture of the junction as I see it: red arms go first, grey arms wait */
function prDraw(E,R,J,q){const r=R.at(J.s),h=R.head(Math.max(0,J.s-14)),me=J.man?norm(R.head(Math.min(R.len,J.s+22))-h):0,pt=(a,l)=>`${(32+Math.sin(a)*l).toFixed(1)} ${(34-Math.cos(a)*l).toFixed(1)}`,seg=(a,c,w)=>`<path d="M32 34L${pt(a,27)}" stroke="${c}" stroke-width="${w}"/>`,ang=e=>{const x=e.q[0]-r[0],y=e.q[1]-r[1];return Math.atan2(x*Math.cos(h)-y*Math.sin(h),x*Math.sin(h)+y*Math.cos(h))};
 const first=e=>e.from&&(q==='give'||q==='stop'||q==='right'&&e.side>0&&!e.wait),cr=J.arms.some(e=>e.side>0)&&J.arms.some(e=>e.side<0);let o=seg(Math.PI,'#fff3',11);if(!J.man||cr||Math.abs(me)<.4)o+=seg(0,'#fff3',11);for(const e of J.arms)o+=seg(ang(e),first(e)?'#ff4a3d':'#fff3',11);
 for(const e of J.arms)if(first(e)){const a=ang(e),p=pt(a,12),u=pt(a+.42,21),w=pt(a-.42,21);o+=`<path d="M${p}L${u}L${w}Z" fill="#fff" stroke="none"/>`}
 o+=`<path d="M32 62L32 38Q32 34 ${pt(me,6)}L${pt(me,21)}" stroke="#3b8bff" stroke-width="6"/><path d="M${pt(me,29)}L${pt(me+.38,18)}L${pt(me-.38,18)}Z" fill="#3b8bff" stroke="none"/>`;if(q==='give'||q==='stop'||q==='right')o+='<path d="M24 47H40" stroke="#fff" stroke-width="3" stroke-dasharray="'+(q==='stop'?'none':'4 2.500')+'"/>';E.innerHTML=o}
/* for the 3D map: where to wait and who comes first */
function prMap(R,s){const J=PR.cur;if(!J||B0(J.st))return null;const q=J.st;return{s:J.s,st:q,arms:J.arms.map(e=>({side:e.side,q:e.q,first:e.from&&(q==='give'||q==='stop'||q==='right'&&e.side>0&&!e.wait)}))}}
const B0=k=>k==='sig'||k==='look';

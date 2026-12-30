# 6.9: no card, only words, and only when I must wait. Nothing is drawn or said that was not really read, seen or mapped
import re
s=open('app_ios.html').read()
def r(a,b,n=1):
    global s
    assert s.count(a)==n,(s.count(a),a[:140]);s=s.replace(a,b)
# --- the card is gone
i=s.index("q=J&&(lit?'sig':J.st),show_=");j=s.index("\n if(!J||lit||cfg.mute)return prCross",i)
s=s[:i]+"q=J&&(lit?'sig':J.st);"+s[j:]
r("const now=performance.now(),B=$('prio');if(mode!=='drive'||!S||!route||S.offR||cfg.lang==='de'||!cfg.pri){if(!B.hidden){B.hidden=true;document.body.classList.remove('prion')}PR.cur=null;return}","const now=performance.now();if(mode!=='drive'||!S||!route||S.offR||cfg.lang==='de'||!cfg.pri){PR.cur=null;PR.qx=null;return}\n if(PR.qx){if(now-PR.qx.at>4500)PR.qx=null;else if(now-(S.spoke||-1e9)>1700){const x=PR.qx.x;PR.qx=null;sayT(x)}}")
r("if(/^(20[56]|30[16])$/.test(e.c)&&!$('prio').hidden)continue;","if(/^(20[56]|30[16]|274\\.1)$/.test(e.c)&&cfg.pri)continue;")
r("how:'1',pri:'1'","how:'1',pri:'must'")
r("if(!cfg.v68){","if(!cfg.v69){cfg.v69=1;cfg.pri='must';save()}if(!cfg.v68){")
r('<option value="1">Say it at every junction</option><option value="must">Say it only if I must wait</option>','<option value="must">Say it only if I must wait</option><option value="1">Say it at every junction</option>')
r(",$('prio').hidden].join()","].join()")
# --- a sign that the camera reads is said at once, also at a place that the map does not know
r("PR.n++}if(c==='274.1')PR.zone=1;","PR.n++;prHear(c)}if(c==='274.1'){if(!PR.zone||performance.now()-(PR.zt||-1e9)>3e5){PR.zt=performance.now();PR.qx={x:'30 zone. Without signs, cars from the right go first.',at:PR.zt};PR.told.set('right',PR.zt)}PR.zone=1}")
r("function prSign(c,t){","""function prHear(c){if(!cfg.pri||cfg.lang==='de'||S?.sim&&!window.__testing)return;const now=performance.now(),s=S.s||0;if(c==='307'){PR.qx={x:'Your priority ends here.',at:now};return}if(c!=='205'&&c!=='206')return;
 if(CO.pick?.t&&now-CO.pick.t.s<1200)return;const J=PR.J.find(j=>j.s>s&&j.s-s<75),id=J&&Math.round(J.s/10);if(J&&PR.told.has(id)&&now-PR.told.get(id)<12000||now-(PR.ht||-1e9)<7000)return;PR.ht=now;if(J)PR.told.set(id,now);
 const ring=SG.seen.some(e=>e.c==='215'&&now-e.at<9000)||SG.t.some(q=>q.code==='215'&&q.n>1)||route.man.some(m=>/^(roundabout|rotary)$/.test(m.type)&&m.d>s-4&&m.d-s<75),L=J?.man&&/left/.test(J.man.mod||'');logx('priority sign said',c,ring?'roundabout':'');
 PR.qx={x:c==='206'?'Stop sign. Stop at the line.':ring?'Give way. Cars in the roundabout go first.':L?'Give way, also to oncoming cars.':'Give way.',at:now}}
function prSign(c,t){""")
# --- the corner that I cannot look around: houses of the map against the line of sight
r("/* what to do, in the words of the driver's own manoeuvre */","""/* how far can I look into the street on the right before I am there? The houses of the map know it */
async function prSight(R,J){const C=R._si||=new Map,key=Math.round(J.s/6);if(J.si!==undefined||!window.M3?.sight||!MP())return;if(C.has(key)){J.si=C.get(key);return}J.si=null;const a=J.arms.find(e=>e.side>0&&e.from);if(!a){J.si=1;return}const r=R.at(J.s),e=R.at(Math.max(0,J.s-9)),h=R.head(Math.max(0,J.s-9)),k=R.lat(Math.max(0,J.s-9))||0,eye=[e[0]+Math.cos(h)*k,e[1]-Math.sin(h)*k],dx=a.q[0]-r[0],dy=a.q[1]-r[1],l=Math.hypot(dx,dy)||1,T=[14,20,26,32].map(d=>[r[0]+dx/l*d,r[1]+dy/l*d]);try{const v=await M3.sight(R.toLL(eye),T.map(p=>R.toLL(p)));J.si=v;C.set(key,v);if(v<.3)logx('blind corner',Math.round(J.s),v)}catch{J.si=1}}
/* what to do, in the words of the driver's own manoeuvre */""")
r("if(k==='right')return L?","if(k==='right'&&J.si!=null&&J.si<.3)return L?'Blind corner on the right. Go very slowly. Cars from the right and oncoming cars go first.':'Blind corner on the right. Go very slowly. Cars from the right go first.';if(k==='right')return L?")
r("q=J&&(lit?'sig':J.st);","q=J&&(lit?'sig':J.st);for(const j of PR.J)if(j.st==='right'&&j.s>s&&j.s-s<260&&j.si===undefined){const w=!(R._si?.has(Math.round(j.s/6)));prSight(R,j);if(w)break}")
# --- places where I had to brake hard are remembered
r("prCross(R,J,d,v,now,q)}\n/* somebody","prCross(R,J,d,v,now,q)}\n"+"""const BR={h:[],at:-1e9,said:new Map()};
function brakeMem(){if(mode!=='drive'||!S||S.sim||!route||S.offR||!S.ll)return;const now=performance.now(),v=S.gpsV||0,s=S.s||0;if(S.lastFix!==BR.lf){BR.lf=S.lastFix;BR.h.push([now,v]);while(BR.h.length&&now-BR.h[0][0]>2300)BR.h.shift();const o=BR.h[0];if(BR.h.length>1&&o[1]>8&&o[1]-v>5.2*(now-o[0])/1000&&o[1]-v>6&&(S.acc||99)<15&&now-BR.at>20000){BR.at=now;hardAdd(route.toLL(route.at(Math.min(route.len,s))),'brake',S.road||'');logx('hard braking remembered',Math.round(o[1]*3.6),'to',Math.round(v*3.6))}}
 if(cfg.lang==='de'||v<5||now-(S.spoke||-1e9)<3500)return;const w=Math.max(60,v*7),p=route.at(Math.min(route.len,s+w));for(const x of HARD()){if(x.why!=='brake'||Date.now()-x.at<6e5)continue;const q=route.toXY(x.ll),k=x.ll.join();if(Math.hypot(q[0]-p[0],q[1]-p[1])>22||now-(BR.said.get(k)??-1e9)<6e5)continue;BR.said.set(k,now);logx('hard braking place');sayT('Careful ahead. You had to brake hard here before.');return}}
/* somebody""")
r("try{prTick()}catch(e)","try{prTick();brakeMem()}catch(e)")
r("why.unshift(od.why==='wrong'?","why.unshift(od.why==='brake'?'you had to brake hard here before':od.why==='wrong'?")
# --- leaving a roundabout
r("'Take this exit';if(k==='depart')","'Signal right and take this exit';if(k==='depart')")
# --- nothing false in the 3D map: a tram only on tracks, people only when they are on the road or move, signs only when they were read
r("m.obj=m.obj.filter(o=>!ghost(o,m));","m.obj=m.obj.filter(o=>!ghost(o,m)&&!(o.k===8&&!(route?.jx&&S?.s!=null&&rails(route,S.s+Math.min(o.z,60),9))));")
r("if(soft)ok=y>left-(b.nb||b.n<2?7:4)&&y<right+4;","if(soft)ok=(o.age||0)>=8&&(y>left-(b.nb||b.n<2?4:.5)&&y<right+.8||sp>.7&&sp<9&&y>left-7&&y<right+5&&(o.age||0)>=12);")
r("if(ok&&old)o.vt=now;","if(ok&&old&&(o.p==null||o.p>.42||o.vis))o.vt=now;")
r("...waySigns(R,s,A.y||0)]","...oldSigns(R,s,A.y||0)]")
i=s.index("function waySigns(R,s,ego){");j=s.index("\n",i)
s=s[:i]+"function oldSigns(R,s,ego){const o=[];if(!S||S.sim)return o;for(const e of SM.on(R)){const z=e.s-s;if(z<4||z>130||(e.n||1)<2||SG.t.some(q=>q.sure&&q.code===e.c&&Math.abs(q.z-z)<25))continue;const g=R.road(Math.min(R.len,e.s));o.push({id:'sm'+Math.round(e.s)+e.c,code:e.c,z,X:g.r+2.2-ego,up:2.1});if(o.length>7)break}return o}"+s[j:]
r("(A.lt+=dt)>2.5&&","(A.lt+=dt)>4&&l.conf>.7&&")
s=s.replace("Yatra version 6.8","Yatra version 6.9")
r("window.__fs={seen2:","window.__fs={prSight,prSay,prHear,BR,brakeMem,oldSigns,hardAdd,HARD,SG,seen2:")
open('app_ios.html','w').write(s)

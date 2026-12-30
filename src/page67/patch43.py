# 6.7: what the first drive with the phone in the holder has shown
import re
s=open('app_ios.html').read()
def r(a,b,n=1):
    global s
    assert s.count(a)==n,(s.count(a),a[:140]);s=s.replace(a,b)
# a small roundabout came as "slight left"
r("type:ty==='roundabout turn'?'turn':dull?'lane':ty","type:ty==='roundabout turn'?'roundabout':dull?'lane':ty,rt:ty==='roundabout turn'?mod:''")
r("' exit':'At the roundabout, go straight'):L.rb(m.exit,mod)","' exit':/left/.test(m.rt||'')?'At the roundabout, turn left':/right/.test(m.rt||'')?'At the roundabout, turn right':'At the roundabout, go straight'):L.rb(m.exit,mod)")
# the general rule for a road without a written limit: grey, and never a red warning. Only close to a slower stretch it stays slow
r("for(let k=1;k<=45;k++)for(const j of[i-k,i+k])","for(let k=1;k<=15;k++)for(const j of[i-k,i+k])")
r("toggle('fast',!!l&&!q.unk&&","toggle('fast',!!l&&!q.unk&&!q.gs&&")
# signs for another street are not read out; yellow direction signs were taken for diversions; a red lamp is no round red sign
r("if(k==='a'&&v>2&&!(c==='205'","if(k==='a'&&v>2&&forMe(c,t)&&!(c==='205'")
r("&&!lit(t):t.X>(route","&&!lit(t)&&!notSure(t):t.X>(route");r("?-.5:.6)&&!lit(t);","?-.5:.6)&&!lit(t)&&!notSure(t);")
r("function forMe(c,t){","const notSure=t=>/detour/.test(t.code)||/^(250|259|26\\d|27[4678]|282)/.test(t.code)&&[...A.obj.values()].some(o=>o.k===6&&o.light===1&&Math.abs(o.z-t.z)<12&&Math.abs(o.x-t.X)<3);\nfunction forMe(c,t){")
# describing the scene took 10 to 16 seconds of full power for one useless sentence: voice and map need that power
r("if(!cfg.co||!LK.ok||","if(!window.__testing||!cfg.co||!LK.ok||")
# calibration is only worth a word while no angle is known
r("else if(RD.cal<3){t=v<6?RD.cal?","else if(RD.cal<2){t=v<6?RD.cal?")
# leaving a roundabout: other things matter than when entering
r("function jline(R,s,m,v){","function jline(R,s,m,v){if(m.type==='rb exit')return'Signal right. People on the crossing go first';")
# ramps have one-way neighbours everywhere: no words about them
r("if(T&&e.side===ts&&T.d-e.s>14&&e.k!=='res')","if(T&&T.type!=='merge'&&!/ramp|fork/.test(T.type)&&!isMw(R,T.d)&&T.d-s<120&&e.side===ts&&T.d-e.s>14&&e.k!=='res')")
# clouds: grey light instead of a pink morning
r("wet:!!R.wx?.wet,","wet:!!R.wx?.wet,cloud:R.wx?R.wx.cloud??.7:.7,")
r("R.wx={bad,","R.wx={cloud:(c=>c===0?0:c===1?.25:c===2?.6:1)(w[0].c),bad,")
# warm phone: a steady 25 pictures, not 20
r("(HT>1?48:HT||seen()","(HT>2?48:HT>1?38:HT||seen()")
# the satellite photo stays also on the motorway
r("return !isMw(R,s)||!!m&&m.d-s<1300}","return true}")
r("if(!isMw(R,s)||T.some(m=>m.d>s-100&&m.d-s<1300))for","for")
# my own dashboard: something at the lower edge of the picture that never moved in from farther away
r("function ownCar(o,m){if(o.k>5&&o.k!==8||!(o.z>0))return false;","""const DASH=new Map();function dash(o,m){if(o.by+o.bh/2<m.h-12||o.z>7)return false;const q=DASH.get(o.id)||{x:o.bx,y:o.by,w:o.bw,far:0};if(!DASH.has(o.id)){DASH.set(o.id,q);if(DASH.size>60)DASH.delete(DASH.keys().next().value)}if(Math.hypot(o.bx-q.x,o.by-q.y)>Math.max(60,q.w*.3))q.far=1;return !q.far}
function ownCar(o,m){if(o.k>5&&o.k!==8||!(o.z>0))return false;if(dash(o,m))return true;""")
# only what is on the road or really moves is drawn
r("/* sideways place of an object measured","""/* Drawn is only what matters: moving things, and standing ones that are on my own lanes. Parked cars are left out */
function onWay(o,now){const R=route,S0=S;if(!R||S0?.s==null||o.k===6||o.k===7)return true;const soft=o.k===0||o.k===1||o.k===9,y=o.y??0,b=R.road(Math.min(R.len,S0.s+o.z)),wd=3.4,right=(b.n-1-b.c+.5)*wd,left=-(b.c+.5)*wd,uz=o.uz??((S0.v||0)+(o.vz||0)),ux=o.ux||0,sp=Math.hypot(uz,ux);
 o.mv=(o.mv||0)+((sp>Math.max(1.9,o.z*.05)?1:0)-(o.mv||0))*.12;const mov=o.mv>(o.vis?.4:.7),old=(o.age||0)>=5||o.vis;let ok;
 if(soft)ok=y>left-(b.nb||b.n<2?7:4)&&y<right+4;
 else if(mov)ok=y>left-(R.base(S0.s).mw?9:8)&&y<right+(o.z<60?5:3);
 else ok=y>left+.2&&y<right-.1&&(Math.abs(y)<1.5||b.n>1);
 if(ok&&old)o.vt=now;o.vis=!!o.vt&&now-o.vt<450;return o.vis}
/* sideways place of an object measured""")
r("objs:[...A.obj.values()],LN:A.LN","objs:S.sim?[...A.obj.values()]:[...A.obj.values()].filter(o=>onWay(o,nw)),LN:A.LN")
# how high the camera sits: motorway lanes are 3.75 m wide, so the picture says it
r("window.fsSee=m=>{lanePl(m.lane);","""const HG={L:[],at:0};function highBy(l){const R=route,n=performance.now();if(!S||S.sim||!l?.on||!R||S.s==null||(S.gpsV||0)<22||!R.base(S.s).mw||WZ.on||l.conf<.6||Math.abs(l.th)>.05||Math.abs(l.k)>.0008||n-HG.at<400||RD.cal<2||/link/.test(R.base(S.s).cl||''))return;HG.at=n;HG.L.push(l.r-l.l);if(HG.L.length<50)return;const q=HG.L.sort((a,b)=>a-b),m=q[25],sp=q[37]-q[12];HG.L=[];if(sp>.45||m<3||m>4.7)return;const h=Math.max(.8,Math.min(1.9,cfg.hgt*3.7/m)),nh=cfg.hgt+Math.max(-.15,Math.min(.15,h-cfg.hgt));if(Math.abs(nh-cfg.hgt)>.02){logx('camera height from the lane',m.toFixed(2)+' m wide',cfg.hgt,'->',nh.toFixed(2));cfg.hgt=Math.round(nh*100)/100;save();nat('height',{hgt:cfg.hgt})}}
window.fsSee=m=>{lanePl(m.lane);highBy(m.lane);""")
# voice: round distances that are known before the drive, so every sentence of the trip can be ready
r("function tripWords(R){const o=[];try{let q=0;for(","const std=x=>[150,200,250,300,400,500,600,800].reduce((a,b)=>Math.abs(b-x)<Math.abs(a-x)?b:a);\nfunction tripWords(R){const o=[];try{let q=route===R&&S?.s>0?S.s:0;for(")
r("+(ln?'. '+ln:''))}q=m.d+1}}","+(ln?'. '+ln:''));{const v0=Math.max(3,R.segAt(Math.max(0,m.d-200)).v),lt=laneTip(R,m,false),x=m.type==='arrive'?(cfg.lang==='de'?'erreichen Sie Ihr Ziel':'you will reach your destination'):low(body),at=(D,w)=>t().in(spoken(D))+x+(w&&lt?'. '+lt:'');if(m.type!=='rb exit'){const D=std(Math.max(170,v0*15));o.push(at(D,1));if(v0>22)o.push(at(2000))}}}q=m.d+12}}")
r("const P=tripWords(R).flatMap(x=>parts(pieces(x)));","const W0=[...new Set(tripWords(R))];R.tset=new Set(W0);const P=W0.flatMap(x=>parts(pieces(x)));")
r("p[k]=x;p[k+'t']=performance.now();","p[k]=x;p[k+'t']=R.tset?.has(x)?-1e9:performance.now();")
r("p.M=nice(mid);if(p.F","p.M=std(mid);if(p.F")
r("else if(d<=p.M&&d>near*1.4&&st<2){","else if(d<=p.M&&d>near*1.4&&st<2){if(performance.now()-(S.pw||-1e9)<9000){S.said[id]=2;return}")
r("logx('prepared words',Math.round(d)+' m',P.say);","S.pw=performance.now();logx('prepared words',Math.round(d)+' m',P.say);")
r("if(!cfg.v67){cfg.v67=1;cfg.voice='0';","if(!cfg.v67){cfg.v67=1;cfg.voice='0';if(cfg.hgt===1.25)cfg.hgt=1.1;")
r("setInterval(look,60000);","setInterval(look,60000);setInterval(()=>{if(mode==='drive'&&route&&S)tripVoice(route)},1500);")
r("window.__fs={","window.__fs={onWay,dash,isMw,limit,")
open('app_ios.html','w').write(s)

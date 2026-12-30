# 7.0: night eyes, depth, what others will do next, plates and the whole situation. All of it on the phone; Gemini only adds
import re
s=open('app_ios.html').read()
def r(a,b,n=1):
    global s
    assert s.count(a)==n,(s.count(a),a[:140]);s=s.replace(a,b)
js=open('x70/plate.js').read()+open('x70/cut.js').read().replace('/*CUTNET*/null',open('/home/claude/nv/cutnet.json').read())+open('x70/sit.js').read()
r('/* the road that I am on, a little further: does it become forbidden? */',js+'\n/* the road that I am on, a little further: does it become forbidden? */')
r("try{prTick();brakeMem()}catch(e)","try{prTick();brakeMem();sitTick()}catch(e)")
# depth: one more, very different way of measuring how far a thing is
r("raw=1/Math.max(1/160,Math.min(.5,air||be/cam<1/150?o.bh/m.f/H0:be/cam));","raw=1/Math.max(1/160,Math.min(.5,air||be/cam<1/150?o.bh/m.f/H0:be/cam));if(o.zd>0&&!air&&(raw>o.zd*1.5||raw<o.zd*.6))raw=o.zd;")
r("  const z0=q.z;if(q.nat){","  const z0=q.z;if(o.zd>0&&!air&&o.zd<60){const c=o.zd;/* the foot of the car says something else than the depth: a slope, or the foot is hidden */const e=be/cam>1/150?Math.abs(Math.log(c*be/cam)):1;q.dz=(q.dz||0)*.6+e*.4;const w=.13/c;tkFit(q,1/c-1/q.z,-1/q.z/q.z,0,w*w)}if(q.nat){")
r("const y=be/cam,s=Math.hypot(good,","const y=be/cam,s=(q.dz>.45?4:1)*Math.hypot(good,")
r("window.fsSee=m=>{lanePl(m.lane);highBy(m.lane);","window.fsSee=m=>{lanePl(m.lane);highBy(m.lane);if(m.blk2&&!m.env?.hand&&!m.env?.blk)try{blkIn(m.blk2,performance.now())}catch(e){logx('blocks',e.message)}")
r("function moveObj(dt){A.lead=null;","function moveObj(dt){try{cutTick(performance.now())}catch(e){if(!CUTS.er){CUTS.er=1;logx('cut',String(e.stack||e).slice(0,200))}}A.lead=null;")
r("if(!cfg.city||cfg.lang==='de'||!seen()||R.base(s).mw){","if(now<(CG.hold||0))return;if(!cfg.city||cfg.lang==='de'||!seen()||R.base(s).mw){")
r("cgShow(`Car on the ${side} moves","CG.hold=now+3200;cgShow(`Car on the ${side} moves")
r("cgShow('Something is on the road ahead',0,true,now);","CG.hold=now+3000;cgShow('Something is on the road ahead',0,true,now);")
# things without a name stand on the 3D map as a plain block
r("LN:A.LN,signs:[","blocks:S.sim?[]:BLKS.L.filter(q=>q.n>=3).map(q=>({id:q.id,x:q.x,z:q.z,w:q.w,h:q.h})),LN:A.LN,signs:[")
# limits with a plate
r("function setLim(v,t){","function setLim(v,t){if(t.pl&&!plateNow(t.pl)){const x=plateLim(v,t);if(x&&cfg.warn&&cfg.lang!=='de')LS.q={x,at:performance.now()};logx('limit',v,'does not count now:',t.pl.raw);return}")
r("LS.q={x:v>=900?'No speed limit now.':","LS.q={x:t.pl&&plateLim(v,t)?plateLim(v,t):v>=900?'No speed limit now.':")
r(", but look at the small sign below it","")
# what Gemini may see by itself is written where the key is
r("Only when you ask something, your recording, one picture with blurred heads and number plates, your route and your position go to Google.","When you ask something, and by itself before difficult junctions, one picture with blurred heads and number plates, your route and your position go to Google. Your recording goes only when you ask.")
r("<span>Advice at junctions and in jams</span>","<span>Advice at junctions and in jams<small>The phone reads lights, signs and plates. Gemini adds what is missing</small></span>")
r("if(!cfg.v69){","if(!cfg.v70){cfg.v70=1;save()}if(!cfg.v69){")
s=s.replace("Yatra version 6.9","Yatra version 7.0")
r("window.__fs={prSight,","window.__fs={plateMeans,plateNow,plateLim,PLQ,cutNet,CNET,CUTS,cutTick,BLKS,blkIn,SITU,sitTick,sitOwn,prSight,")
open('app_ios.html','w').write(s)

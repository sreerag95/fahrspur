# 6.4: the lead car, the parked car by itself, Siri
import re
s=open('app_ios.html').read()
def r(a,b,n=1):
    global s
    assert s.count(a)==n,(s.count(a),a[:110]);s=s.replace(a,b)
r("/* what happens on every picture of a drive */",open('x64/lead.js').read()+"\n/* what happens on every picture of a drive */")
r("cfg=Object.assign({","cfg=Object.assign({lead:'1',")
r("M3.drive({foc:A.f,","M3.drive({pilot:mini?null:LC.o,foc:A.f,")
r("  const p=R.at(s),h=R.head(s),hs=R.head(s+4);let far=1;","  try{lcStep(R,s,dt,now)}catch(e){LC.o=null;if((S.le=(S.le||0)+1)<3)logx('LEAD ERROR',String(e&&e.stack||e).slice(0,300))}\n  const p=R.at(s),h=R.head(s),hs=R.head(s+4);let far=1;")
r("  if(cam)marks();else if(","  if(cam){lcCam(R,s);marks()}else if(")
r("Yatra version 6.3","Yatra version 6.4")
r('window.__fs={','window.__fs={LC,lcStep,lcHolds,')
exec(open('patch37b.py').read()) if __import__('os').path.exists('patch37b.py') else None
open('app_ios.html','w').write(s)

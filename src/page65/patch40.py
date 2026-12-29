# 6.5: what the second drive with the holder showed (29 Dec 2026, evening)
import re
s=open('app_ios.html').read()
def r(a,b,n=1):
    global s
    assert s.count(a)==n,(s.count(a),a[:110]);s=s.replace(a,b)
# --- my own bonnet and the holder are no road users
r("function ghost(o,m){","""/* the camera stands two metres behind the front bumper. What seems to be nearer than that is my own car, the holder or a mirror picture in the paint */
const OWNC={m:new Map(),n:0};
function ownCar(o,m){if(o.k>5&&o.k!==8||!(o.z>0))return false;const v=S?.sim?S.v:S?.gpsV||0,q=OWNC.m.get(o.id)||{z:0};if(o.z>q.z)q.z=o.z;q.t=performance.now();OWNC.m.set(o.id,q);if(OWNC.m.size>160)for(const[k,x]of OWNC.m)if(q.t-x.t>4000)OWNC.m.delete(k);
 if(o.bw>m.w*.5&&(v>1.5||o.by>m.h*.56))return true;if(v>2.5&&o.z<3.3)return true;return v>5&&o.z<4.8&&Math.abs(o.x)<1.7&&q.z<o.z+2.5}
function ghost(o,m){if(ownCar(o,m))return true;""")
# --- the red alarm: only for what is really in my lane, and for a moment longer than one look
r("Math.abs(o.y)<(o.k?1.45:1.1)&&(!A.lead||o.z<A.lead.z)","Math.abs(o.y)<(o.oncoming||o.oc>.35?.7:o.k?1.45:1.1)&&(!A.lead||o.z<A.lead.z)")
r("bad=ttc<2.3&&L.z<70&&L.age>5;","{const on=v+L.vz<-1.5||L.oncoming||L.oc>.35,y=Math.abs(L.y??L.x),ok=on?y<.7&&L.age>12&&(S.sim||RD.cal>=2):y<1.25&&(S.sim||RD.cal>=2||y<.8);A.bd=ttc<2.3&&L.z<70&&L.age>5&&ok?(A.bd||0)+dt:0;bad=A.bd>.16}")
r("if(L&&L.k&&v>4){","if(!(L&&L.k&&v>4))A.bd=0;if(L&&L.k&&v>4){")
# --- two blue arrows, one left and one right: say what to do, not two opposite things
r("for(const e of SG.seen){const x=MEAN[e.c],a=now-e.at;","const gate=SG.seen.some(e=>e.c==='222'&&now-e.at<6000)&&SG.seen.some(e=>e.c==='222-10'&&now-e.at<6000);if(en)for(const e of SG.seen){const x=gate&&/^222/.test(e.c)?'Drive between the two blue arrows':e.c==='209-30'&&(S.nextD??1e9)>60?'':MEAN[e.c],a=now-e.at;")
r("C.push(WY.msg);if(en)const gate","C.push(WY.msg);const gate")
r("'222':'Keep to the right of it','222-10':'Keep to the left of it'","'222':'Pass the blue arrow on its right side','222-10':'Pass the blue arrow on its left side'")
# --- the turning of the car moves me along the road by at most what GPS can be wrong
r("S.sb=Math.max(-35,Math.min(35,o+m))","{const L=S.sim?35:Math.max(12,Math.min(30,(S.acc||10)*1.6));S.sb=Math.max(-L,Math.min(L,o+m))}")
# --- the street picture at a turn: only when it shows a street, with sky above. A wall helps nobody
r("const t=turns(R).find(q=>q.d>s+15&&q.type==='arrive'&&q.d-s<300),d=","const t=turns(R).find(q=>q.d>s+15),d=")
r(" if(!R.free&&R.len-s<7000)stAsk(R,R.len-4);"," let n=0;for(const q of turns(R)){if(q.d<s)continue;if(n&&q.d-s>7000||n>=3)break;stAsk(R,q.type==='arrive'?R.len-4:q.d);n++}")
r("o.img=b?'data:image/jpeg;base64,'+b:null;","o.img=b?'data:image/jpeg;base64,'+b:null;if(b)skyIn(o);")
r("window.fsStreet=(k,b)=>{","""function skyIn(o){o.sky=null;const i=new Image;i.onload=()=>{try{const c=document.createElement('canvas');c.width=32;c.height=20;const x=c.getContext('2d',{willReadFrequently:true});x.drawImage(i,0,0,32,20);const d=x.getImageData(0,0,32,7).data;let n=0;for(let p=0;p<d.length;p+=4)if(d[p]+d[p+1]+d[p+2]>400&&d[p+2]>d[p]-12)n++;o.sky=n/224}catch{o.sky=1}};i.onerror=()=>o.sky=0;i.src=o.img}
window.fsStreet=(k,b)=>{""")
r("show1=!!(o?.img&&","show1=!!(o?.img&&(t.type==='arrive'||o.sky>.5)&&")
# --- the phone saves power, or is nearly empty
r("function covIn(v){","""let PWs=null;window.fsPower=(low,lev,chg)=>{logx('battery',lev+' %',chg?'charging':'',low?'low power mode':'');if(mode!=='drive'||!S||S.sim||PWs===S||chg)return;if(low||lev>=0&&lev<=20){PWs=S;tip(low?'Low power mode slows Yatra down':`Battery ${lev} %`,low?'The picture is less smooth and the camera looks less often. Connect the charging cable.':'Yatra needs much power. Connect the charging cable.','',null,12000)}};
function covIn(v){""")
r("window.__fs={","window.__fs={ownCar,skyIn,ST,")
open('app_ios.html','w').write(s)

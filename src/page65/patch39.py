# 6.5: what the first drive with the holder showed (29 Dec 2026)
import re
s=open('app_ios.html').read()
def r(a,b,n=1):
    global s
    assert s.count(a)==n,(s.count(a),a[:110]);s=s.replace(a,b)
# --- "satellite mode" was understood as "mute", and the whole drive stayed silent
r("function ecmd3(H){","""/* silence and the end of the navigation are only believed when a word for it was really heard */
const HARDW={mute:/\\b(mute|quiet|silen\\w*|shut up|voice|sound|(stop|not|don.?t|no) (talk|speak)\\w*)\\b/i,'stop navigation':/\\b(stop|end|cancel|quit|finish|exit|close|not want)\\b/i};
function hardOk(c,...T){const h=HARDW[c];return !h||T.some(t=>h.test(t||''))}
function ecmd3(H){const c=ecmd4(H);return hardOk(c,H.y?.t)?c:''}
function ecmd4(H){""")
r("const J=intent(c);return {I:J,x:J.k==='how'&&t?t:c,say:t,nav:false,cmd:1}","const J0=intent(c),Q=[t,x].map(q=>[q,q?intent(q):{k:''}]),S0=Q.find(q=>/^(view|satv|list|mode)$/.test(q[1].k))||Q.find(q=>q[1].k===J0.k),J=S0?S0[1]:J0;return {I:J,x:S0?S0[0]:J.k==='how'&&t?t:c,say:t,nav:false,cmd:1}")
r("if(c&&c!=='hey yatra'){const J0","if(/^(satv|mode|look|list)$/.test(I.k)||I.k==='view'&&!c)return {I,x,nav:false,cmd:1};if(c&&c!=='hey yatra'){const J0")
# a place with its name is not "any restaurant"
r("const said=nav&&nav[1].split(' ').length>4&&!/ near(est|by)? /.test(s);","const said=nav&&!/ near(est|by)? | next | closest /.test(s)&&(nav[1].split(' ').length>4||nav[1].replace(p[0],' ').split(' ').some(w=>w.length>2&&!/^(the|any|some|good|nice|best|cheap|open|restaurants?|food|place|places|station|stations|stop|shop|area|car|park|around|here|there|for|and|eat|with|way|now|please|my|our)$/.test(w)));")
# view and satellite by voice
r(" if(has(/ (camera) /)&&has("," if(has(/ (satt?ell?i[td]e?|sad ?light|aerial) /)&&!has(/ (navigate|take me|drive) /))return {k:'satv',on:!/ (off|without|no|hide|close|remove|disable) /.test(s)};\n if(has(/ (switch|change|toggle|other|next) (the |to (the )?|over (the )?)?(mode|view|screen|display) /))return {k:'mode'};\n if(has(/ (day|light|bright) (mode|colou?rs|map|theme) /))return {k:'look',v:'day'};if(has(/ (night|dark) (mode|colou?rs|map|theme) /))return {k:'look',v:'night'};\n if(has(/ (list|show|tell|give|read) (me )?(all|them|the (list|others|rest|results)|everything|all of them|the options)( .{0,30})? /)&&(AI.LR?.length&&performance.now()-AI.LRt<18e4)&&!POI.some(p=>p[0].test(s)))return {k:'list'};\n if(has(/ (camera) /)&&has(")
r(" case 'view':cfg.view=I.v;"," case 'satv':{cfg.air=I.on?'1':'';save();$('air').value=cfg.air;swSync?.();if(I.on&&cfg.view==='camera'){cfg.view='road';save();$('view').value='road'}return reply(I.on?'The satellite photo is on the map.':'The map is without the satellite photo now.')}\n case 'mode':{const v=cfg.view==='camera'?'road':'camera';cfg.view=v;save();$('view').value=v;return reply(v==='camera'?'Showing the camera.':'Showing the 3D map.')}\n case 'look':cfg.look=I.v;save();$('look').value=I.v;dark=null;look();return reply(I.v==='day'?'Light colours.':'Dark colours.');\n case 'list':{const L=AI.LR||[];if(!L.length)return reply('There is no list now.');if(!drive)offerRows(L);return reply(L.slice(0,4).map((q,i)=>`${['One','Two','Three','Four'][i]}: ${de(q.name)}${spot()&&q.ll?', '+dist(km(spot(),q.ll)):''}`).join('. ')+'. Which number?',{free:1,yes:()=>travel(L[0],AI.LRs),no:()=>reply('Okay.'),pick:n=>L[n]?travel(L[n],AI.LRs):reply('That number is not in the list.')})}\n case 'view':cfg.view=I.v;")
r("function offerPlace(L,i,stop){","function offerPlace(L,i,stop){AI.LR=L;AI.LRs=stop;AI.LRt=performance.now();")
# a silence by voice ends with the drive; and it says how to end it
r("case 'mute':cfg.mute=I.on;save();","case 'mute':cfg.mute=I.on;cfg.mutev=I.on?1:0;save();")
r("'Okay, I will be quiet. Warnings still beep.'","'Okay, I will be quiet until the next drive. Say speak again, to hear me.'")
r("function begin(r,sim){","function begin(r,sim){if(cfg.mute&&cfg.mutev){cfg.mute=false;cfg.mutev=0;save();muteIcon()}else if(cfg.mute&&!sim)setTimeout(()=>mode==='drive'&&flash('The voice is off. Turn it on with the loudspeaker button.'),2500);logx('settings',JSON.stringify({view:cfg.view,look:cfg.look,scr:cfg.scr,gfx:cfg.gfx,air:cfg.air,mute:!!cfg.mute,hgt:cfg.hgt}));")
# --- the kind of kitchen counts
r(" [/indian (food|restaurant)|biryani|dosa|curry/,'Indian restaurant','\"amenity\"~\"restaurant|fast_food\"][\"cuisine\"~\"indian\"'],",""" ...[[/indian (food|restaurants?|place|kitchen)|biryani|dosa|curry|masala/,'Indian restaurant','indian'],[/chinese|chines\\b|chinies|china restaurant|noodles?\\b/,'Chinese restaurant','chinese'],[/italian|pizz|pasta\\b/,'Italian restaurant','italian|pizza'],[/japanese|sushi|ramen/,'Japanese restaurant','japanese|sushi|ramen'],[/\\bthai\\b/,'Thai restaurant','thai'],[/vietnam/,'Vietnamese restaurant','vietnamese'],[/korean/,'Korean restaurant','korean'],[/turkish|kebab|kebap|d[oö]ner/,'Turkish restaurant','turkish|kebab'],[/greek/,'Greek restaurant','greek'],[/mexican|tacos?\\b|burrito/,'Mexican restaurant','mexican|tex-mex'],[/arabic|lebanese|syrian|shawarma|falafel/,'Arabic restaurant','arab|lebanese|syrian|falafel'],[/asian (food|restaurants?)/,'Asian restaurant','asian|chinese|vietnamese|thai|japanese|korean'],[/german (food|restaurants?)/,'German restaurant','german|regional|bavarian'],[/burgers?\\b|mcdonald|burger king/,'burger place','burger'],[/vegetarian|vegan/,'vegetarian restaurant','vegetarian|vegan']].map(q=>[q[0],q[1],'\"amenity\"~\"restaurant|fast_food\"][\"cuisine\"~\"'+q[2]+'\"',q[2]]),""")
r("|breakfast|mcdonald|burger/,'place to eat'","|breakfast/,'place to eat'")
r("async function nearby(n,f){","""const KIT=n=>POI.find(p=>p[1]===n)?.[3];
/* a certain kitchen: from the open map, up to 25 km. When none is there, that is said, and not another restaurant offered */
const an=n=>(/^[aeiou]/i.test(n)?'an ':'a ')+n;
async function nearby(n,f){""")
r("o=await over(`6000,${at[1].toFixed(5)},${at[0].toFixed(5)}`)||o;","{for(const rad of KIT(n)?[8000,25000]:[6000]){o=await over(`${rad},${at[1].toFixed(5)},${at[0].toFixed(5)}`)||o;if(o?.length)break}}")
r("return reply(`I found no ${n} near here.`)","return reply(KIT(n)?`I found no ${n} within 25 kilometres.`:`I found no ${n} near here.`)")
r(".slice(0,3).map(e=>({...e,name:e.name||'',own:!e.name}));offerPlace(L,0,drive?true:false)}",".slice(0,KIT(n)?6:4).map(e=>({...e,name:e.name||'',own:!e.name}));if(KIT(n)&&L.length>1&&!drive){AI.LR=L;AI.LRs=false;AI.LRt=performance.now();offerRows(L);return reply(`I found ${L.length} ${n}s. The nearest is ${full(L[0])}, ${dist(km(at,L[0].ll))} away. Shall we go there?`,{yes:()=>travel(L[0],false),no:()=>offerPlace(L,1,false),pick:n=>L[n]?travel(L[n],false):travel(L[0],false)})}offerPlace(L,0,drive?true:false)}")
r("reply(`I need internet to look for a ${n}.`)","reply(`I need internet to look for ${an(n)}.`)");r("`Looking for a ${n}`","`Looking for ${an(n)}`")
# --- no 100 in the middle of a town: a guess never goes against the signs right before or behind it
r(" R.vmx=L;R.vmg=GL;"," for(let i=0;i<N;i++)if(GL[i]>=70){let n=999;for(let k=1;k<=45;k++)for(const j of[i-k,i+k]){const v=j>=0&&j<N?L[j]||(GL[j]&&GL[j]<70?GL[j]:0):0;if(v)n=Math.min(n,v)}if(n<=60)GL[i]=n<30?0:50}\n R.vmx=L;R.vmg=GL;")
# --- the street picture while driving: only for the destination. At a turn it often showed just a wall
r("const t=turns(R).find(q=>q.d>s+15),d=t?t.d-s:1e9,o=t&&ST.get(","const t=turns(R).find(q=>q.d>s+15&&q.type==='arrive'&&q.d-s<300),d=t?t.d-s:1e9,o=t&&ST.get(")
r(" let n=0;for(const q of turns(R)){if(q.d<s)continue;if(n&&q.d-s>7000||n>=3)break;stAsk(R,q.type==='arrive'?R.len-4:q.d);n++}"," if(!R.free&&R.len-s<7000)stAsk(R,R.len-4);")
# --- something stands in front of the lens
r("if(e.hand!=null){EV.hand=e.hand;","if(e.cov!=null)covIn(e.cov);if(e.hand!=null){EV.hand=e.hand;")
r("function envIn(e,dt){","""const COV={v:0,at:0,said:null};
function covIn(v){const now=performance.now();if(v!==COV.v){COV.v=v;COV.at=now}if(!v||!S||mode!=='drive'||S.sim||COV.said===S||now-COV.at<3000||(S.gpsV||0)<1)return;const d=v===2?'right':'left';if(COV.tip!==S){COV.tip=S;logx('camera covered',d);tip(`Something covers the camera on the ${d}`,'Probably the holder. When you have stopped, move the phone so that the lens is free.','',null,14000)}if(aside(`Something covers the ${d} side of the camera, probably the holder. When you have stopped, move the phone.`,'cov',1))COV.said=S}
function envIn(e,dt){""")
# --- colours follow the sun also during a long drive, and once after this update
r("if(!cfg.a65){cfg.a65=1;","setInterval(look,60000);if(!cfg.a65){cfg.a65=1;cfg.mute=false;if(cfg.look==='day')cfg.look='';")
r("window.__fs={","window.__fs={covIn,COV,ownMeaning,lmRule,")
open('app_ios.html','w').write(s)

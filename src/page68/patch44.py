# 6.8: who goes first at every junction, settings that stay where they are, remembered signs
import re
s=open('app_ios.html').read()
def r(a,b,n=1):
    global s
    assert s.count(a)==n,(s.count(a),a[:140]);s=s.replace(a,b)
css=open('x68/prio.css').read();js=open('x68/prio.js').read()
i=s.index('#one{display:flex');s=s[:i]+css+s[i:]
r('<div id="one" role="status" hidden><i></i><span></span></div>','<div id="one" role="status" hidden><i></i><span></span></div><div id="prio" role="status" hidden><svg viewBox="0 0 64 64" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"></svg><div><b></b><small></small></div></div>')
r('/* the road that I am on, a little further: does it become forbidden? */',js+'\n/* the road that I am on, a little further: does it become forbidden? */')
# the streets beside my way now also say what they are and whether anybody can come out of them
r("add=(s,p,q,k,nm)=>{","add=(s,p,q,k,nm,t,from)=>{")
r("const e={s,side:side>0?1:-1,k,nm};","const e={s,side:side>0?1:-1,k,nm,t,from,q};")
r("if(o){if(o.k&&!k)o.k=''}else O.push(e)","if(o){if(o.k&&!k)o.k='';if(from&&!o.from){o.from=true;o.t=t;o.q=q}}else O.push(e)")
r("add(m.s,p,q,wayNo(t,st),t.name||'')","add(m.s,p,q,wayNo(t,st),t.name||'',t,!/^(one|shut|ped)$/.test(wayNo(t,-st)))")
r("add(o.s,o.p[0],q,o.out?'':'one','')","add(o.s,o.p[0],q,o.out?'':'one','',{highway:o.c},true)")
r("||t.n<3)return;const c=t.code;if(/^274-/","||t.n<3)return;const c=t.code;if(!t.pr){t.pr=1;prSign(c,t)}if(/^274-/")
r("function limit(R,s){const r0=limit0(R,s);if(r0.v||r0.end)return r0;","function limit(R,s){const r0=limit0(R,s);if(r0.v||r0.end)return r0;{const L=SM.on(R).filter(q=>/^(274|278|282|310|311)/.test(q.c)&&q.s<=s&&q.s>s-1500).at(-1);if(L&&/^274[-.][1-9]/.test(L.c)&&L.c!=='274.2'&&!R.man.some(m=>m.d>L.s+5&&m.d<s-15&&!/lane|fork/.test(m.type)&&m.mod!=='straight'))return{v:L.c==='274.1'?30:+L.c.slice(4),gs:true}}")
r("M3.drive({pilot:mini?null:LC.o,","M3.drive({pri:mini?null:prMap(R,s),pilot:mini?null:LC.o,")
r("setInterval(look,60000);setInterval(()=>{","setInterval(look,60000);setInterval(()=>{try{prTick()}catch(e){if(!PR.er2){PR.er2=1;logx('priority',String(e.stack||e).slice(0,200))}}},250);setInterval(()=>{")
# the car made of light is gone: arrows at the junction say more
r('<label><span>Lead car<small>Your own car made of light, some seconds ahead. Follow its lane and its signals</small></span><select id="lead"><option value="1">On</option><option value="">Off</option></select></label>','<label><span>Who goes first<small>Priority, give way, right before left</small></span><select id="pri"><option value="1">Say it at every junction</option><option value="must">Say it only if I must wait</option><option value="">Off</option></select></label>')
s=s.replace("$('lead').value=cfg.lead??'1';","$('pri').value=cfg.pri;")
r("for(const k of['lead','pauto'","for(const k of['pri','pauto'",2)
r("how:'1',calm","how:'1',pri:'1',lead:'',calm")
r("continue;C.push([MFIRST","continue;if(/^(20[56]|30[16])$/.test(e.c)&&!$('prio').hidden)continue;C.push([MFIRST")
r("if(!cfg.v67){","if(!cfg.v68){cfg.v68=1;cfg.lead='';cfg.street='';save()}if(!cfg.v67){")
# settings: every question to Gemini read all switches and threw the reader back to the first page
r("swSync();optGo('')}\n$('eye')","swSync()}\n$('eye')")
r("$('cog').onclick=()=>{fillOpts();","$('cog').onclick=()=>{fillOpts();optGo('');")
r("align=true;fillOpts();$('opts')","align=true;fillOpts();optGo('');$('opts')")
r("name:[...e.closest('label').childNodes].filter(n=>n.nodeType===3).map(n=>n.textContent).join('').trim()","name:[...(e.closest('label').querySelector('span')||e.closest('label')).childNodes].filter(n=>n.nodeType===3).map(n=>n.textContent).join(' ').trim()")
r("<label><span>Live traffic map</span>","<label><span>Satellite photo on the traffic map<small>The map behind the layers button</small></span>")
r("App rule: ${plain(ruleOf(R,m))}`}","App rule: ${plain(ruleOf(R,m))}${(j=>j&&j.st!=='look'&&j.st!=='sig'?' Priority as far as known: '+prSay(j,true):'')(prList(R,Math.max(0,m.d-25),m.d+25)[0])}`}")
r("{fov:66,hgt:1.25,tx:0,ty:0}","{fov:66,hgt:1.1,tx:0,ty:0}");r("$('hgt').value=1.25}","$('hgt').value=1.1}")
r('<span>Live co-driver</span>','<span>Live co-driver<small>Checks with the camera that you are in the right lane</small></span>')
s=s.replace("Yatra version 6.7","Yatra version 6.8")
r("window.__fs={","window.__fs={seen2:()=>[seen(),TRU.cam,CO.pick?.t?.z,$('prio').hidden].join(),PR,WY,SM,prTick,prSign,prList,setList,fillOpts,")
open('app_ios.html','w').write(s)

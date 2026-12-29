# 6.3: the new design
import re
s=open('app_ios.html').read()
def r(a,b,n=1):
    global s
    assert s.count(a)==n,(s.count(a),a[:110]);s=s.replace(a,b)
i=s.index('</style>');s=s[:i]+open('x63/ui.css').read()+s[i:]
# --- home
GEAR='<button type="button" id="cog" aria-label="Settings"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.200" stroke-linecap="round"><path d="M4 7.500h9M19.500 7.500h.5M4 16.500h1M11.500 16.500H20"/><circle cx="16" cy="7.500" r="3"/><circle cx="8.200" cy="16.500" r="3"/></svg></button>'
r('<form id="find">','<div class="hd0"><form id="find">');r('id="from" placeholder="From my position" autocomplete="off" aria-label="Start, empty means my position" hidden></form>','id="from" placeholder="From my position" autocomplete="off" aria-label="Start, empty means my position" hidden></form>'+GEAR+'</div>')
chips='<div id="chips"></div>';pkh='<button class="alt" id="pkh"><b>Can I park here?</b><small>Photo of the parking sign, and parking places near you</small></button>'
r(chips+pkh,'<div id="board" class="plate"></div><button id="more0" hidden></button>'+chips+pkh.replace('Photo of the parking sign, and parking places near you','Take a photo of the parking sign'))
r('<div class="row tail"><button class="alt" id="demo">Watch a demo</button><button class="alt" id="cog">Settings</button></div>','')
r("const L=[['home','Home',cfg.home,'h'],['work','Work',cfg.work,'h'],...(cfg.parked?[['car','My car',1,'h']]:[]),...Object.entries(PO)","board();const L=[...Object.entries(PO)")
r("$('trips').innerHTML=L.length?'<h2>Recent and saved</h2>'+L.map(","BD.L=L;board();$('trips').innerHTML='';void L.map(")
i=s.index("BD.L=L;board();$('trips').innerHTML='';void L.map(");j=s.index(".join(''):'';",i);s=s[:j]+".join('');"+s[j+len(".join(''):'';"):]
r(".filter(Boolean).join(' · '))}</small></button>`","",0) if 0 else None
a="[here&&r.ll?dist(km(here,r.ll)).replace(' kilometres',' km').replace(' metres',' m'):'',r.info||r.sub].filter(Boolean).join(' · '))}</small></button>`"
r(a,"r.info||r.sub||'')}</small><em>${here&&r.ll?dist(km(here,r.ll)).replace(' kilometres',' km').replace(' metres',' m'):''}</em></button>`")
# --- route
r('<p id="sum" hidden></p>','<div id="rib" hidden></div><p id="sum" hidden></p>')
r("$('alts').onclick=e=>","ribbon(R);$('alts').onclick=e=>")
r('''<div class="row"><button class="alt" id="sim">Simulate</button><button class="alt" id="retn">Return trip</button></div>''','''<button class="alt" id="sim">Simulate the drive</button><button class="alt" id="retn">Return trip</button>''')
r("${via(q)?'over '+shd(via(q))","${via(q)?'Via '+shd(via(q))")
i=s.index('<div class="row"><button class="go">Done</button>${ll?');j=s.index('Can I park here? Check the sign</button>`',i)+len('Can I park here? Check the sign</button>`')
s=s[:i]+'<button class="go">Done</button><div class="acts">${ll?\'<button id="spot">Remember where I parked</button>\':\'\'}<button id="pkd">Can I park here?</button>${NAT&&cfg.keep?\'<button class="rshare" data-ride="1">Send the last drive</button>\':\'\'}</div>`'+s[j:]
r('''<div class="row"><button class="alt rshare" data-ride="1">Send the last drive</button></div>''','')
r("shop:['Groceries',","shop:['Shops',")
r('<path d="M12 2 3 7l9 5 9-5zM3 11.500l9 5 9-5M3 16l9 5 9-5"/>','<path d="M4 15v-3.500l2-5.500h12l2 5.500V15zM4 11.500h16M6 15v3M18 15v3M7.500 13.200h.1M16.400 13.200h.1"/>',s.count('<path d="M12 2 3 7l9 5 9-5zM3 11.500l9 5 9-5M3 16l9 5 9-5"/>'))
r("$('done0').hidden=true;if(!sim&&!r.free)try{","$('done0').hidden=true;$('q').value='';$('from').value='';if(!sim&&!r.free)try{")
# --- driving
r('<span id="then"></span></div>','</div>');r('<div id="calb" role="status" hidden>','<div id="then" hidden></div><div id="calb" role="status" hidden>')
r("['jam','calb'].map(i=>$(i))","['jam','calb','then'].map(i=>$(i))")
r("put('then',th);$('then').hidden=!th;","put('then',th);$('then').hidden=!th;{const k=signKind(R,s,m);if($('pnl').dataset.sg!==k)$('pnl').dataset.sg=k}")
s=s.replace("{const m=['home','plan','opts','done0']","{const m=['home','plan','done0']")
# a report: triangle, name, distance
i=s.index("B.innerHTML=`<i><svg viewBox=\"0 0 24 24\" fill=\"none\"");j=s.index("B.hidden=false;B.querySelector('button').onclick=()=>{",i)
s=s[:i]+"B.innerHTML=`<i><svg viewBox=\"0 0 62 56\"><path d=\"M31 4 58 51.500H4z\" fill=\"#fff\" stroke=\"#c1121c\" stroke-width=\"6.500\" stroke-linejoin=\"round\"/><g transform=\"translate(18.700 22.500) scale(1.025)\" fill=\"none\" stroke=\"#15191c\" stroke-width=\"2.300\" stroke-linecap=\"round\" stroke-linejoin=\"round\">${AIC[c[2]]}</g></svg></i><div><b></b><small></small></div><span></span><u><em></em></u>`;B.querySelector('b').textContent=nm;B.querySelector('small').textContent=de?'':[e.min?`${e.min} min longer`:'',tm,e.road?'on '+e.road:''].filter(Boolean).slice(0,2).join(', ').replace(/^./,x=>x.toUpperCase()).replace(', Reported',', reported');B.setAttribute('aria-label',nm+', tap to hide');"+"B.hidden=false;B.onclick=()=>{"+s[j+len("B.hidden=false;B.querySelector('button').onclick=()=>{"):]
r("const dt=q.d>30?'in '+show(q.d):'here',sp=B.querySelector('span');if(sp.textContent!==dt)sp.textContent=dt;","const dt=q.d>30?bigD(show(q.d)):'here',sp=B.querySelector('span');if(sp._t!==dt){sp._t=dt;sp.innerHTML=dt}")
r("tri:'<path d=\"M12 4 2.800 20h18.400z\"/><path d=\"M12 10v4.500M12 17.400v.1\"/>'","tri:'<path stroke-width=\"3.600\" d=\"M12 4.500v9.500M12 20v.1\"/>'")
r("${show(l.d)} from it`","${l.d<60?'right at it':show(l.d)+' to walk'}`")
r("jam:'<path d=\"M7 3.500h10v4H7zM6 10h12v4H6zM5 16.500h14v4H5z\"/>'","jam:'<g fill=\"#15191c\" stroke=\"none\"><g transform=\"translate(6.6 3.2) scale(0.68)\"><path d=\"M0 6.200C0 5 .8 4.300 1.900 4L3.100 1C3.400.3 3.900 0 4.700 0h6.600c.8 0 1.300.3 1.600 1l1.200 3c1.100.3 1.900 1 1.900 2.200V10h-1.500v1.500h-2.300V10H3.800v1.500H1.500V10H0z\"/><path fill=\"#fff\" d=\"M4 4 4.900 1.500h6.200L12 4z\"/></g><g transform=\"translate(3.2 12.6) scale(0.98)\"><path d=\"M0 6.200C0 5 .8 4.300 1.900 4L3.100 1C3.400.3 3.900 0 4.700 0h6.600c.8 0 1.300.3 1.600 1l1.200 3c1.100.3 1.900 1 1.900 2.200V10h-1.500v1.500h-2.300V10H3.800v1.500H1.500V10H0z\"/><path fill=\"#fff\" d=\"M4 4 4.900 1.500h6.200L12 4z\"/></g></g>'")
r("if(!$('jam').hidden&&now-(ONE.jk===","if(cam&&!$('jam').hidden&&now-(ONE.jk===")
# --- settings
i=s.index('<section class="sheet" id="opts" hidden>');j=s.index('</section>',i)+len('</section>');old=s[i:j]
def lab(x):
    k=old.index('id="%s"'%x);a=old.rfind('<label',0,k);b=old.index('</label>',k)+8;return old[a:b]
def ren(h,t,sub=''):
    return re.sub(r'(<label[^>]*>)[^<]*',lambda m:m.group(1)+'<span>'+t+(('<small>'+sub+'</small>') if sub else '')+'</span>',h,1)
L=lambda x,t,sub='':ren(lab(x),t,sub)
def par(st):
    k=old.index(st);a=old.rfind('<p',0,k);return old[a:old.index('</p>',k)+4]
credits=old[old.rfind('<p class="fine">Map data'):old.index('</section>')].strip()
G=lambda *x:'<div class="grp">'+''.join(x)+'</div>'
S={}
S['voice']=G(L('voi','Voice'),L('carv','In the car'),L('carvt','Test with music on'),L('acc','English accent'),L('lang','Language'),L('wake','Hands-free, say Hey Yatra'))
S['warn']=G(L('over','Speed alarm'),L('spk','Sound of the alarm'),L('al0','Reports on the road ahead','Accidents, objects, jams, ice'),L('warn','Signs, lights and distance','From the camera'),L('curv','Sharp curves'),L('siren','Listen for sirens'))
S['help']=G(L('how','Advice at junctions and in jams'),L('city','City help','Trams, cyclists, people on foot'),L('co','Live co-driver'),L('jv0','Zoom to the next junction'),L('street','Street pictures at turns'),L('fam','Speak less on roads I know'),L('calm','Prefer the easier route','If it costs only a few minutes'))+'<button class="alt" id="trb"><b>Train difficult situations</b><small>17 short scenes: police, ambulance, merging, trams</small></button>'
S['map']=G(L('view','While driving'),L('look','Colours'),L('gfx','Graphics'),L('air','Satellite photo in the 3D map'),L('sat','Live traffic map'),L('sharp','Sharpen satellite photos'),L('area','Keep the area around home','Also works without internet'))+'<p class="fine" id="arst">Roads and real 3D buildings also without internet. Renews itself every month. Best with Wi-Fi.</p>'
S['park']=G(L('pk','Offer parking at the destination'),L('cal','When to leave for my next appointment','Reads your calendar on this phone'),L('gst','My car has the green sticker'),L('epl','My car has an E number plate'))
S['ai']='<button class="alt" id="tv0"><b>Teach it your voice</b><small>Three minutes. It learns how you say places</small></button><h2 id="asth" hidden></h2><p id="earst"></p><div class="grp" id="astg" hidden>'+L('brain','Thinks with')+L('gkey','Gemini key')+'</div>'+par('With a key, Google Gemini listens')+'<p class="fine" id="gems" role="status"></p>'+old[old.index('<div class="row" id="astr"'):old.index('</div>',old.index('<div class="row" id="astr"'))+6]
S['keys']=G(L('tkey','TomTom key'))+par('Motorway traffic works without a key')
c0=old.index('<h2 id="camh">');S['cam']=old[c0:old.index('<p class="fine" id="ver">')].replace('<h2 id="camh">Camera</h2>','<h2 id="camh" hidden></h2>')+'<button class="lnk" id="reset">Reset the camera settings</button>'
S['rides']='<div class="grp" id="kpg">'+L('keep','Save moments of each drive')+'</div>'+par('Pictures at junctions and short videos')+'<p class="fine rcount kphd"></p>'+old[old.index('<div class="row kphd">'):old.index('</div>',old.index('<div class="row kphd">'))+6]+'<div class="row" id="logr" hidden><button class="alt" id="slog2">Share the log</button></div>'
S['about']='<p id="ver">Yatra version 6.3</p><button class="alt" id="demo">Watch a demo drive</button>'+credits
new='<section class="sheet" id="opts" hidden><div class="grab"></div><header><button class="rx" id="oback" aria-label="Back"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.800" stroke-linecap="round" stroke-linejoin="round"><path d="M15 4.500 7.500 12l7.500 7.500"/></svg></button><h1 id="opt1">Settings</h1><button class="rx" id="done">Done</button></header><section id="s0" data-s=""></section>'+''.join(f'<section data-s="{k}">{v}</section>' for k,v in S.items())+'</section>'
# nothing may get lost on the way
ids=set(re.findall(r'id="([^"]+)"',old));have=set(re.findall(r'id="([^"]+)"',new));miss=ids-have;assert not miss,miss
s=s[:i]+new+s[j:]
r("$('fillOpts')","",0)
r("$('camo').hidden=!(cfg.view==='camera'&&video)}","$('camo').hidden=!(cfg.view==='camera'&&video);swSync();optGo('')}")
s=s.replace("</script></body>","</script></body>")
J=open('x63/ui.js').read()
r("/* ---------- before the drive: see the difficult places and practise them ---------- */",J+"\n/* ---------- before the drive: see the difficult places and practise them ---------- */")
open('app_ios.html','w').write(s)

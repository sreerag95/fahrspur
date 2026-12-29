# 6.5: a still world, the offline map for 100 km and more, dark screens
import re
s=open('app_ios.html').read()
def r(a,b,n=1):
    global s
    assert s.count(a)==n,(s.count(a),a[:110]);s=s.replace(a,b)
# --- offline map
i=s.index("/* ---------- the area around home stays on the phone");j=s.index("/* the houses some kilometres ahead",i)
s=s[:i]+open('x65/area.js').read()+s[j:]
r("throw new Error(err?.message||err||'no route')}","const own=await areaRoute(from,to,brg).catch(e=>(console.warn(e),null));if(own)return own;throw new Error(err?.message||err||'no route')}")
r("const getRoute0","const getRoute0",0)
r("{if(navigator.onLine)j=await getRoute(ll,d,hd,5000)}catch{}if(!j&&old.pack)try{j=old.pack.route(ll,d,hd)}catch(e){console.warn(e)}","{if(navigator.onLine)j=await getRoute(ll,d,hd,5000)}catch{}if(!j&&old.pack)try{j=old.pack.route(ll,d,hd)}catch(e){console.warn(e)}if(!j)j=await areaRoute(ll,d,hd).catch(()=>null)")
k=s.index('<section data-s="map">');e=s.index('</section>',k);M=s[k:e]
a=M.index('<label',M.rindex('</label>',0,M.index('id="area"')));b=M.index('</label>',a)+8;M=M[:a]+M[b:]
M=re.sub(r'<p class="fine" id="arst">.*?</p>','',M)
M=M.replace('<span>Colours</span>','<span>Map colours</span>',1);assert '<span>Map colours</span>' in M
M=M.replace('<div class="grp">','<div class="grp"><label><span>Menus and settings</span><select id="scr"><option value="dark">Dark</option><option value="light">Light</option><option value="">Like the map</option></select></label>',1)
off='''<section data-s="off"><div class="grp"><label><span>Map without internet<small>All roads, places and houses around your home</small></span><select id="area"><option value="">Off</option><option value="25">25 km</option><option value="50">50 km</option><option value="100">100 km</option><option value="150">150 km</option></select></label></div><h2 id="arh"></h2><div id="arb" hidden><i></i></div><p id="arst" role="status"></p><button class="alt" id="argo">Download now</button><p class="fine">100 km needs roughly 500 MB on the phone, 150 km roughly 1 GB. Real roof shapes are saved for 12 km around home, and along every trip that you plan. Farther away the houses are simpler. The satellite photos of a road are saved with a trip.</p></section>'''
s=s[:k]+M+'</section>'+off+s[e+10:]
r("map:'Map and view',","map:'Map and view',off:'Offline map',")
r("map:[v('view'),","off:!+cfg.area?'Off':HA.on?HA.st:(m=>m&&m.r===+cfg.area&&m.ok?cfg.area+' km saved':m&&m.r===+cfg.area&&m.n?Math.floor(m.i/m.n*100)+' % of '+cfg.area+' km saved':cfg.area+' km, starts on Wi-Fi')(store.get('area2',null)),map:[v('view'),")
i=s.index("$('area').onchange=");j=s.index("\n",i)
s=s[:i]+"$('area').onchange=e=>{cfg.area=e.target.value;save();HA.stop=1;HA.err='';HA.hold=0;if(!cfg.area){store.set('area2',null);M3.areaWipe?.().then(n=>logx('offline map deleted',n))}else setTimeout(homeArea,1500);haShow()};$('argo').onclick=()=>{if(HA.on){HA.stop=1;HA.hold=performance.now()+36e5}else{HA.hold=0;homeArea(true)}};\n$('scr').onchange=e=>{cfg.scr=e.target.value;save();scrLook()};"+s[j:]
r("$('area').value=cfg.area||'';","$('area').value=cfg.area||'';$('scr').value=cfg.scr??'dark';haShow();")
r("cfg=Object.assign({","cfg=Object.assign({area:'100',scr:'dark',")
r("if(NAT&&cfg.wake)nat('wake'","if(!cfg.a65){cfg.a65=1;if((+cfg.area||0)<100)cfg.area='100';save()}scrLook();if(NAT&&window.FSN>12)nat('net');\nif(NAT&&cfg.wake)nat('wake'")
# a quiet line on the first screen while it loads
r('<button id="more0" hidden></button>','<button id="more0" hidden></button><p id="arq" role="status" hidden></p>')
# --- dark screens
r("let dark=null;function look(){","/* menus and settings have their own colours, whatever the map shows */\nfunction scrLook(){const d=cfg.scr===''?!!dark:(cfg.scr??'dark')==='dark';document.documentElement.classList.toggle('sd',d);document.documentElement.classList.toggle('sl',!d)}\nlet dark=null;function look(){")
r("document.documentElement.classList.toggle('dark',n);if(window.M3)","document.documentElement.classList.toggle('dark',n);scrLook();if(window.M3)")
V=lambda sel:re.search(re.escape(sel)+r'\{(--bg:#(?:fff|14181a);[^}]*)\}',s[s.index('6.3: one design'):]).group(1)
D=V(':root.dark');W=V(':root')
css=":root.sd .sheet{color-scheme:dark;%s;color:var(--ink);background:var(--bg);box-shadow:0 -1px 0 #fff2,0 -10px 34px #0008}:root.sl .sheet{color-scheme:light;%s;color:var(--ink);background:var(--bg)}.sd .sheet .sw{background:#4a5358}.sl .sheet .sw{background:#a7b0b5}.sheet .sw:checked{background:var(--blue)!important}.sd #opts{--bg:#0f1214;--line:#282f33;box-shadow:none}#arb{height:10px;border-radius:5px;background:var(--bg2);overflow:hidden;margin:10px 0 12px}#arb[hidden]{display:none}#arb i{display:block;height:100%%;background:var(--blue);border-radius:5px;transition:width .4s}#argo{margin:6px 0 18px}#arh{margin:20px 0 0}#arq{margin:10px 0 0;color:var(--mut);font-size:15px}"%(D,W)
i=s.rindex('</style>');s=s[:i]+css+s[i:]
s=s.replace("Yatra version 6.4","Yatra version 6.5")
r('window.__fs={','window.__fs={HA,haShow,areaRoute,')
open('app_ios.html','w').write(s)

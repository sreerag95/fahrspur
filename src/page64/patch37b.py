
r("window.fsLast=x=>",open('x64/park2.js').read()+"\nwindow.fsLast=x=>")
r("function begin(r,sim){","function begin(r,sim){parkMid(!sim&&!r.free);if(!sim){parkCfg(true);if(N12())nat('parkAsked');if(!r.free&&cfg.lead!==''&&!cfg.lcs){cfg.lcs=1;save();setTimeout(()=>{if(mode==='drive'&&S&&!S.sim)say('Follow the yellow car on the screen. It shows you the lane and when to signal. It never shows that the way is free. You always look yourself.',true)},9000)}}")
r("function end(){AL.id='';","function end(){parkMid(false);AL.id='';")
r("jbrief(R,s,m,v,now);","jbrief(R,s,m,v,now);if(!S.sim&&R.len-s<600)parkMid(false);")
r(":'Where you parked',cfg.parked.ll",":cfg.parked.near?'Last place with a signal, near here':'Where you parked',cfg.parked.ll")
r("const rb=/^(roundabout|rotary)$/.test(m.type);if(dm>170||dm<3","const rb=/^(roundabout|rotary)$/.test(m.type);if(lcSeen()||dm>170||dm<3")
r('<section data-s="help"><div class="grp">','<section data-s="help"><div class="grp"><label><span>Lead car<small>A yellow car drives ahead. Follow its lane and its signals</small></span><select id="lead"><option value="1">On</option><option value="">Off</option></select></label>')
r('<section data-s="park"><div class="grp">','<section data-s="park"><div class="grp"><label id="paul" hidden><span>Save where I park by itself<small>When the phone disconnects from the car, then it asks for the parking sign</small></span><select id="pauto"><option value="1">On</option><option value="">Off</option></select></label>')
i=s.index('<section data-s="park">');j=s.index('</section>',i)
s=s[:j]+"""<div id="psh" hidden><h2>Also when Yatra is closed</h2><p>Yatra notices the end of a drive while it is guiding you. For all other drives, set this up once in the Shortcuts app:</p><ol class="stp"><li>Automation, then the plus, then Bluetooth</li><li>Choose your BMW, <b>Is Disconnected</b> and <b>Run Immediately</b></li><li>Add the action <b>Get Current Location</b></li><li>Add <b>Save my parked car</b> from Yatra, with Current Location as the place</li></ol><button class="alt" id="psc">Open Shortcuts</button></div>"""+s[j:]
i=s.index('<section data-s="ai">');j=s.index('</section>',i)
s=s[:j]+"""<div id="sir" hidden><h2>With Siri</h2><p>Works from any screen, and starts the drive at once. The phone has to be unlocked.</p><ul class="stp"><li>Hey Siri, <b>take me home with Yatra</b></li><li>Hey Siri, <b>take me to work with Yatra</b></li><li>Hey Siri, <b>drive with Yatra</b>. Then it asks where to</li><li>Hey Siri, <b>find my car with Yatra</b></li><li>Hey Siri, <b>save my car with Yatra</b></li></ul></div>"""+s[j:]
r("function fillOpts(){","function fillOpts(){for(const i of['paul','psh','sir'])$(i).hidden=!N12();$('lead').value=cfg.lead??'1';$('pauto').value=cfg.pauto??'1';")
r("for(const k of['gfx','look',","for(const k of['lead','pauto','gfx','look',",2)
r("keep:'1',sharp:'1',","keep:'1',pauto:'1',sharp:'1',")
r("help:'Junctions, jams, trams, practice'","help:[on('lead')?'Lead car on':'Lead car off','junctions, trams, practice'].join(', ')")
i=s.rindex('</style>');s=s[:i]+".stp{margin:6px 0 14px;padding:0 0 0 22px;font-size:17px;line-height:1.35}.stp li{padding:6px 0 6px 4px}.stp b{font-weight:600}ul.stp{list-style:none;padding-left:0}ul.stp li{border-top:1px solid var(--line);padding:11px 0}"+s[i:]
r("$('ver')","$('ver')",0) if 0 else None

s=s.replace("'Address of your home':'Address of your work'","'Your home address':'Your work address'")

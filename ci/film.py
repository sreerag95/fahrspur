# Films the real app page on a real route. The motorway part replays camera results from a public dashcam clip.
import asyncio, base64, json, os, re, subprocess, sys, threading, http.server, functools, cv2, numpy as np
from playwright.async_api import async_playwright as P
W, H, Q, FPS = 844, 390, 2, 25; name = sys.argv[1]; test = len(sys.argv) > 2
SEE = {int(k): v for k, v in json.load(open('ci/see.json')).items()}
class Q2(http.server.SimpleHTTPRequestHandler):
    def log_message(s, *a): pass
threading.Thread(target=http.server.ThreadingHTTPServer(('localhost', 8123), functools.partial(Q2, directory='Fahrspur/web')).serve_forever, daemon=True).start()
shim = re.search(r'shim = """\n(.*?)\n    """', open('Fahrspur/MainController.swift').read(), re.S).group(1)
CLOCK = '''(()=>{let T=1000;const d0=Date.now();const cb=new Map();let id=1;performance.now=()=>T;Date.now=()=>d0+T-1000;window.requestAnimationFrame=f=>{cb.set(id,f);return id++};window.cancelAnimationFrame=i=>cb.delete(i);window.__step=ms=>{T+=ms;const l=[...cb.values()];cb.clear();l.forEach(f=>f(T))}})();
window.__sync=1;window.__m=[];window.webkit={messageHandlers:{fs:{postMessage:m=>{__m.push(m);if(m.a==='say')window.__cap=[m.text,performance.now()];if(m.a==='locate'&&window.__p0)setTimeout(()=>__geo.fix({...__p0,t:Date.now()}),30)}}}};window.__p0={latitude:50.0880,longitude:9.0640,accuracy:5,speed:0,heading:null};\n'''
SETUP = '''()=>{const s=document.createElement('style');s.textContent=`#bgv{position:fixed;inset:0;width:100%;height:100%;object-fit:cover;z-index:-1}#cap{position:fixed;left:458px;bottom:14px;transform:translateX(-50%);width:max-content;max-width:300px;text-align:center;font:600 17px/1.2 'Barlow Semi Condensed';color:#fff;background:#000b;border-radius:12px;padding:7px 14px;z-index:99}#cap:empty{display:none}#tag{position:fixed;white-space:nowrap;left:458px;transform:translateX(-50%);top:14px;font:700 17px 'Barlow Semi Condensed';color:#111;background:#ffd54a;border-radius:20px;padding:5px 14px;z-index:99}#tag:empty{display:none}`;document.head.append(s);for(const[t,i]of[['img','bgv'],['div','cap'],['div','tag']]){const e=document.createElement(t);e.id=i;if(t==='img')e.style.display='none';document.body.append(e)}
window.__fr=async(ms,fix,see,img,view,tag,sun)=>{if(sun)window.__sun=sun;if(fix){const R=__fs.route,p=R.toLL(R.raw(fix[0]));__geo.fix({latitude:p[1],longitude:p[0],accuracy:4,speed:fix[1],heading:(R.head(fix[0])*57.2958+360)%360,t:Date.now()})}if(see)fsSee(see);const b=document.getElementById('bgv');if(img){b.src=img;b.style.display='block';await b.decode()}else b.style.display='none';if(view)__fs.cfg.view=view;__step(ms);const c=window.__cap,t=performance.now();document.getElementById('cap').textContent=c&&t-c[1]<4200&&c[0].trim()?'🔊 '+c[0]:'';document.getElementById('tag').textContent=tag||''}}'''
async def main():
    os.makedirs('film', exist_ok=True)
    async with P() as p:
        b = await p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'])
        g = await b.new_page(viewport=dict(width=W, height=H), device_scale_factor=Q); g.on('pageerror', lambda e: print('ERR', e))
        await g.add_init_script(CLOCK + shim + "localStorage.setItem('fs_cfg',JSON.stringify({view:'road',hgt:1.35,lang:'en',mute:false,warn:'1'}));")
        await g.goto('http://localhost:8123/index.html'); await g.evaluate(SETUP); n = [0]
        ff = None if test else subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'image2pipe', '-c:v', 'mjpeg', '-framerate', str(FPS), '-i', '-', '-vf', 'format=yuv420p', '-c:v', 'libx264', '-crf', '19', '-preset', 'medium', f'film/{name}.mp4'], stdin=subprocess.PIPE)
        async def rec():
            n[0] += 1
            if test and n[0] % 50 != 20: return
            j = await g.screenshot(type='jpeg', quality=93)
            if test: open(f'film/{name}_{n[0]:03d}.jpg', 'wb').write(j)
            else: ff.stdin.write(j)
        async def fr(*a): await g.evaluate('a=>__fr(...a)', list(a) + [None] * (7 - len(a)))
        DAY, EVE, NIGHT = [.46, 3.6], [.05, 3.95], [-.3, 4.2]; dest = 'Marktplatz, Hanau'; await fr(40, None, None, None, None, '', DAY if name != 'night' else NIGHT)
        if name == 'plan':
            for i in range(22): await fr(40); await rec()
            for i in range(1, len(dest) + 1): await g.fill('#q', dest[:i]); await fr(80); await rec()
        await g.fill('#q', dest); await g.click('#find .go'); await g.wait_for_selector('#res button', timeout=30000); await g.click('#res button'); await g.wait_for_selector('#start', timeout=60000)
        for i in range(140):
            t = await g.inner_text('#net')
            if re.search('^Saved|^Only', t) and not ('works without internet.' in t and i < 30 and 'speed' not in t.lower()): break
            await g.wait_for_timeout(1000)
        print(t, '|', await g.inner_text('#sum'), await g.evaluate("[__fs.route.pack?.ex?.n,__fs.route.pack?.ex?.d.k.length]"))
        if name == 'plan':
            for i in range(62): await fr(40); await rec()
        else:
            await g.click('#start'); M = await g.evaluate("__fs.route.man.map(m=>[m.d,m.type,m.mod,!!m.lanes])"); print(M); L = await g.evaluate('__fs.route.len')
            if name in ('road', 'camera'):
                d = next(m[0] for m in M if m[1] == 'off ramp' and m[0] > 9000); v = 25.; N = 300 if name == 'road' else 240; f0 = 640 if name == 'road' else 960; s0 = d - (900 if name == 'road' else 330)
                c = None
                if name == 'camera': c = cv2.VideoCapture('project_video.mp4'); c.set(1, f0 - 60)
                for i in range(-60, N):
                    img = None
                    if c: im = c.read()[1]; img = 'data:image/jpeg;base64,' + base64.b64encode(cv2.imencode('.jpg', im, [1, 94])[1]).decode()
                    await fr(40, [s0 + i / FPS * v, v] if i % 10 == 0 else None, SEE.get(f0 + i), img, name, ('Road view' if name == 'road' else 'Camera view') if 0 <= i < 70 else '', DAY)
                    if i >= 0: await rec()
            else:
                if name == 'evening': d = next(m[0] for m in M if m[1] in ('roundabout', 'rotary', 'turn')); s = max(5, d - 190); N = 290; sun = EVE
                else: t = [m[0] for m in M if m[1] in ('turn', 'end of road', 'roundabout') and m[0] > L - 1500]; d = t[0]; s = d - 130; N = 290; sun = NIGHT
                v = 12.
                for i in range(-40, N):
                    nx = min([m[0] for m in M if m[1] not in ('lane', 'fork', 'depart') and m[0] > s - 7] + [1e9]); want = 6.8 if nx - s < 30 else 13.; v += max(-.1, min(.07, want - v)); s += v / FPS
                    await fr(40, [s, v] if i % 10 == 0 else None, None, None, 'road', ({'evening': 'Sunset', 'night': 'Night'}[name]) if 0 <= i < 70 else '', sun)
                    if i >= 0: await rec()
        if ff: ff.stdin.close(); assert ff.wait() == 0
        await b.close()
asyncio.run(main())

# full film

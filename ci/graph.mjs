// Offline routing on real map tiles, compared with the online router.
import { chromium } from 'playwright-core'; import http from 'http'; import fs from 'fs';
const srv = http.createServer((q, r) => { const f = 'Fahrspur/web' + q.url.split('?')[0]; fs.existsSync(f) ? r.end(fs.readFileSync(f)) : (r.statusCode = 404, r.end()); }).listen(8080);
const b = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome' }), g = await b.newPage();
g.on('pageerror', e => console.log('ERR', e.message)); await g.goto('http://localhost:8080/index.html');
const trips = { 'Alzenau-Hanau': [[9.0640, 50.0880], [8.9180, 50.1330]], 'Hanau-Alzenau': [[8.9180, 50.1330], [9.0640, 50.0880]], 'Karlsruhe-Bruchsal': [[8.4037, 49.0069], [8.5983, 49.1243]], 'Muenchen-Dachau': [[11.5755, 48.1374], [11.4342, 48.2603]], 'Stuttgart-Esslingen': [[9.1800, 48.7780], [9.3050, 48.7400]] };
let bad = 0;
for (const [n, [a, c]] of Object.entries(trips)) {
  const r = await g.evaluate(async ([a, c]) => { try {
    const j = await (await fetch(`https://router.project-osrm.org/route/v1/driving/${a};${c}?steps=true&overview=false&geometries=polyline`)).json(), R = new __fs.Route({ routes: [j.routes[0]] }, 'x', c), P = await __fs.tilePack(R, () => {}); R.attach(P); P.graph();
    const E = P.E, N = P.X.length, o = { online: Math.round(R.len), roads: P.W.length, matched: 0 };
    const reach = (seed, back) => { const s = new Uint8Array(E.F.length), q = [...seed]; q.forEach(e => s[e] = 1); let rev; if (back) { rev = Array.from({ length: N }, () => []); E.T.forEach((v, i) => rev[v].push(i)); } let k = 0; while (q.length) { const e = q.pop(); k++; if (back) { for (const x of rev[E.F[e]]) if (!s[x] && P.ok(x, e)) { s[x] = 1; q.push(x); } } else { const v = E.T[e]; for (let i = E.H[v]; i < E.H[v + 1]; i++) { const x = E.A[i]; if (!s[x] && P.ok(e, x)) { s[x] = 1; q.push(x); } } } } return [s, k]; };
    const eds = ll => P.hits(ll, 250).slice(0, 1).flatMap(h => P.edgesOf(h[1], h[2])), [f, fk] = reach(eds(a)), [bk, bn] = reach(eds(c), true); o.edges = E.F.length; o.fromStart = fk; o.toGoal = bn;
    // follow the online route and list where the reachable part changes
    let last = '', brk = []; for (let s = 0; s < R.len; s += 25) { const h = R.head(s); let st = '-'; for (const x of P.hits(R.toLL(R.raw(s)), 9)) for (const e of P.edgesOf(x[1], x[2])) { const d = Math.abs(Math.atan2(Math.sin(P.eb(e) - h), Math.cos(P.eb(e) - h))); if (d < .5) { const t = (f[e] ? 'F' : '') + (bk[e] ? 'B' : '') || '0'; if (t.length > st.length || st === '-') st = t + ' ' + P.W[E.W[e]].c; } } if (st.split(' ')[0] !== last.split(' ')[0]) brk.push(Math.round(s) + ':' + st + ' ' + R.toLL(R.raw(s)).map(v => v.toFixed(5))); last = st; } o.along = brk.slice(0, 14);
    const t = performance.now(), q = P.route(a, c, null); o.ms = Math.round(performance.now() - t); if (q) { const Q = new __fs.Route(q, 'x', c); let on = 0, k = 0; for (let s = 0; s < Q.len; s += 50) { k++; if (R.near(Q.toLL(Q.raw(s))).d < 25) on++; } o.offline = Math.round(Q.len); o.min = [Math.round(R.dur / 60), Math.round(Q.dur / 60)]; o.same = Math.round(on / k * 100) + '%'; o.steps = [R.man.length, Q.man.length]; o.list = Q.man.map(m => Math.round(m.d) + ' ' + m.type + ' ' + m.mod + (m.exit ? ' x' + m.exit : '') + ' ' + (m.ref || m.name || '')).join(' | '); o.olist = R.man.map(m => Math.round(m.d) + ' ' + m.type + ' ' + m.mod + (m.exit ? ' x' + m.exit : '') + ' ' + (m.ref || m.name || '')).join(' | '); } return o;
  } catch (e) { return 'FAILED ' + e.stack; } }, [a, c]);
  if (!r.offline) bad++; console.log('@@', n, JSON.stringify(r, null, 1));
}
await b.close(); srv.close(); console.log('@@ failed trips', bad); process.exit(bad ? 1 : 0);

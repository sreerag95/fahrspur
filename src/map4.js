// Fahrspur map: MapLibre with an own style, real buildings, and three.js models for the car and what the camera sees.
import maplibregl from 'maplibre-gl';
import * as T from 'three';
import { materials, car, big, person, blob, signPost, lampPost } from './models.js';

const RAD = Math.PI / 180, KY = 111195;
const DAY = { land: '#eef0ee', town: '#e6e8ea', wood: '#c9dfc4', grass: '#d8e8cf', sand: '#ece5d3', water: '#a5cdec', bld: '#e4e7ea', bldTop: '#f7f8f9', near: '#b4bcc7', nearc: '#dfe4ea', road: '#ffffff', major: '#ffffff', mway: '#c4d3ea', case: '#c6ccd4', mcase: '#93a9cc', rail: '#b9bfc7', text: '#39424e', halo: '#ffffff', town_t: '#1b222b', water_t: '#3b74a5', sky: '#8fc0ec', hor: '#dfeaf3', fog: '#e4ecf1', rt: '#1f78ff', rc: '#0b4fc4', path: '#d5d9dd', poi: '#5d6875' };
const NIGHT = { land: '#141a21', town: '#181f27', wood: '#15241f', grass: '#172822', sand: '#22221f', water: '#0f2a42', bld: '#28333f', bldTop: '#394756', near: '#2d3742', nearc: '#4a5968', road: '#3a4552', major: '#4b5866', mway: '#4d6484', case: '#0f141a', mcase: '#0d1a2c', rail: '#2c3640', text: '#b9c4d0', halo: '#10161c', town_t: '#eef3f8', water_t: '#6fa6d3', sky: '#0a111c', hor: '#22344a', fog: '#18222d', rt: '#3c8bff', rc: '#0b3d8f', path: '#2a333d', poi: '#8d9aa8' };
const LEVEL = { free: null, slow: '#ff9f1a', jam: '#f03a2e', closed: '#7a1220', works: null };

/* ---- tiles: from this phone if they are there, otherwise from the internet, then kept ---- */
let dbp; const db = () => dbp ||= new Promise((ok, no) => { const q = indexedDB.open('fsmap', 1); q.onupgradeneeded = () => { const s = q.result.createObjectStore('t', { keyPath: 'k' }); s.createIndex('at', 'at'); }; q.onsuccess = () => ok(q.result); q.onerror = () => no(q.error); });
const tx = async (m, f) => { const d = await db(); return new Promise((ok, no) => { const t = d.transaction('t', m), r = f(t.objectStore('t')); t.oncomplete = () => ok(r && r.result); t.onerror = t.onabort = () => no(t.error); }); };
const zip = async b => { try { return await new Response(new Blob([b]).stream().pipeThrough(new CompressionStream('gzip'))).arrayBuffer(); } catch { return null; } };
const unzip = b => new Response(new Blob([b]).stream().pipeThrough(new DecompressionStream('gzip'))).arrayBuffer();
let tmpl = null, tmplP = null; try { tmpl = localStorage.getItem('fs_tiles'); } catch { }
async function template() {
  if (tmpl && !tmplP) { tmplP = fetchT().catch(() => { }); return tmpl; }
  return tmpl || (tmplP ||= fetchT());
}
async function fetchT() { const j = await (await fetch('https://tiles.openfreemap.org/planet')).json(); tmpl = j.tiles[0]; try { localStorage.setItem('fs_tiles', tmpl); } catch { } return tmpl; }
async function putTile(z, x, y, buf, trip) { const g = await zip(buf); await tx('readwrite', s => s.put({ k: z + '/' + x + '/' + y, b: g || buf, g: !!g, at: Date.now() + (trip ? 90 * 864e5 : 0) })); }
async function getTile(z, x, y, signal) {
  const h = await tx('readonly', s => s.get(z + '/' + x + '/' + y)).catch(() => null);
  if (h) return h.g ? await unzip(h.b) : h.b;
  const u = (await template()).replace('{z}', z).replace('{x}', x).replace('{y}', y), r = await fetch(u, { signal });
  if (r.status === 404 || r.status === 204) return new ArrayBuffer(0); if (!r.ok) throw new Error('tile ' + r.status);
  const b = await r.arrayBuffer(); if (b.byteLength) putTile(z, x, y, b.slice(0)).catch(() => { }); return b;
}
async function tidy(max = 9000) { try { const n = await tx('readonly', s => s.count()); if (n <= max) return; let k = n - max; const d = await db(); d.transaction('t', 'readwrite').objectStore('t').index('at').openCursor().onsuccess = e => { const c = e.target.result; if (c && k-- > 0) { c.delete(); c.continue(); } }; } catch { } }
maplibregl.addProtocol('fsm', async (p, a) => { const [z, x, y] = p.url.slice(6).split('/').map(Number); return { data: await getTile(z, x, y, a.signal) }; });

/* ---- style ---- */
const M = 3.07; // metres per pixel at zoom 14, 50 degrees north
const mw = (m, lo = .6, at = 14) => ['interpolate', ['exponential', 2], ['zoom'], at - 4, lo * .5, at - 1, lo, 16, Math.max(lo * 1.6, m / M * 4), 22, m / M * 256];
const F = ['Fahrspur Medium', 'system-ui'], FB = ['Fahrspur Bold', 'system-ui'];
const cls = (...c) => ['match', ['get', 'class'], c, true, false], RAMP = ['==', ['get', 'ramp'], 1];
function style(P) {
  const S = 'transportation', L = [], add = (id, type, sl, o) => L.push({ id, type, ...(sl ? { source: 'm', 'source-layer': sl } : {}), ...o });
  add('bg', 'background', null, { paint: { 'background-color': P.land } });
  add('town', 'fill', 'landuse', { filter: cls('residential', 'suburb', 'neighbourhood', 'commercial', 'industrial', 'retail'), paint: { 'fill-color': P.town, 'fill-opacity': ['interpolate', ['linear'], ['zoom'], 8, .5, 12, 1] } });
  add('green', 'fill', 'landcover', { paint: { 'fill-color': ['match', ['get', 'class'], 'wood', P.wood, 'sand', P.sand, 'rock', P.sand, P.grass], 'fill-antialias': false } });
  add('park', 'fill', 'landuse', { filter: cls('cemetery', 'pitch', 'playground', 'stadium', 'zoo'), paint: { 'fill-color': P.grass } });
  add('water', 'fill', 'water', { paint: { 'fill-color': P.water } });
  add('river', 'line', 'waterway', { paint: { 'line-color': P.water, 'line-width': ['interpolate', ['exponential', 1.6], ['zoom'], 9, .5, 14, 2, 18, 10] } });
  add('aero', 'fill', 'aeroway', { filter: ['==', ['geometry-type'], 'Polygon'], paint: { 'fill-color': P.town } });
  add('path', 'line', S, { minzoom: 15, filter: cls('path', 'track'), paint: { 'line-color': P.path, 'line-width': mw(1.8, .4), 'line-dasharray': [3, 1.5] } });
  add('rail', 'line', S, { minzoom: 11, filter: cls('rail', 'transit'), paint: { 'line-color': P.rail, 'line-width': mw(1.6, .5) } });
  const R = [['service', cls('service'), 3.6, .3, 14, P.road], ['minor', cls('minor', 'tertiary_construction'), 6, .5, 12, P.road], ['tertiary', cls('tertiary'), 7, .8, 10, P.road], ['second', cls('secondary'), 7.6, 1, 9, P.major], ['primary', cls('primary'), 8, 1.2, 8, P.major], ['trunk', cls('trunk'), 8.6, 1.4, 6, P.major], ['mway', cls('motorway'), 11.4, 1.6, 5, P.mway]];
  // close to the car every road looks like asphalt, further out like a map
  const col = c => ['interpolate', ['linear'], ['zoom'], 16.2, c, 17.3, P.near], colc = c => ['interpolate', ['linear'], ['zoom'], 16.2, c, 17.3, P.nearc], NT = ['!=', ['get', 'brunnel'], 'tunnel'], NR = ['!=', ['get', 'ramp'], 1], JN = { 'line-cap': 'round', 'line-join': 'round' };
  for (const [id, f, m, lo, mz, c] of R) add('c-' + id, 'line', S, { minzoom: Math.max(mz, 8), filter: ['all', f, NT, NR], layout: JN, paint: { 'line-color': colc(id === 'mway' ? P.mcase : P.case), 'line-width': mw(m + 1.1, lo * 1.5), 'line-opacity': ['interpolate', ['linear'], ['zoom'], 9, .3, 13, 1] } });
  add('c-ramp', 'line', S, { minzoom: 10, filter: ['all', cls('motorway', 'trunk', 'primary', 'secondary', 'tertiary'), NT, ['!', NR]], layout: JN, paint: { 'line-color': colc(P.mcase), 'line-width': mw(6, 1) } });
  add('tunnel', 'line', S, { filter: ['all', ['==', ['get', 'brunnel'], 'tunnel'], cls('motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'minor')], paint: { 'line-color': P.case, 'line-width': mw(7, 1), 'line-opacity': .5 } });
  add('r-ramp', 'line', S, { minzoom: 10, filter: ['all', cls('motorway', 'trunk', 'primary', 'secondary', 'tertiary'), NT, ['!', NR]], layout: JN, paint: { 'line-color': col(P.mway), 'line-width': mw(4.9, .7) } });
  for (const [id, f, m, lo, mz, c] of R) add('r-' + id, 'line', S, { minzoom: mz, filter: ['all', f, NT, NR], layout: JN, paint: { 'line-color': col(c), 'line-width': mw(m, lo) } });
  add('border', 'line', 'boundary', { filter: ['<=', ['get', 'admin_level'], 4], paint: { 'line-color': P.rail, 'line-width': 1, 'line-dasharray': [4, 3] } });
  // route and traffic come here
  L.push({ id: 'alt', type: 'line', source: 'alt', layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': P === NIGHT ? '#6a7f99' : '#9db2cc', 'line-width': ['interpolate', ['linear'], ['zoom'], 6, 4, 14, 7] } });
  const rw = k => ['interpolate', ['exponential', 2], ['zoom'], 6, 4 + k, 14, 7 + k, 16.5, 9 + k * 1.2, 22, (2.7 + k * .12) / M * 256], lay = { 'line-cap': 'round', 'line-join': 'round' };
  for (const id of ['rt', 'rn']) { L.push({ id: id + 'c', type: 'line', source: id, layout: lay, paint: { 'line-color': ['match', ['get', 'k'], 'slow', '#b86a00', 'jam', '#9c1d14', 'closed', '#4d0a13', P.rc], 'line-width': rw(3) } }); }
  for (const id of ['rt', 'rn']) L.push({ id, type: 'line', source: id, layout: lay, paint: { 'line-color': ['match', ['get', 'k'], 'slow', LEVEL.slow, 'jam', LEVEL.jam, 'closed', LEVEL.closed, P.rt], 'line-width': rw(0) } });
  L.push({ id: 'arrc', type: 'line', source: 'arr', filter: ['==', ['geometry-type'], 'LineString'], layout: { 'line-cap': 'butt', 'line-join': 'round' }, paint: { 'line-color': P.rc, 'line-width': ['interpolate', ['exponential', 2], ['zoom'], 15, 6, 22, 2.3 / M * 256] } });
  L.push({ id: 'arr', type: 'line', source: 'arr', filter: ['==', ['geometry-type'], 'LineString'], layout: { 'line-cap': 'butt', 'line-join': 'round' }, paint: { 'line-color': '#ffffff', 'line-width': ['interpolate', ['exponential', 2], ['zoom'], 15, 4, 22, 1.5 / M * 256] } });
  L.push({ id: 'arrh', type: 'fill', source: 'arr', filter: ['==', ['geometry-type'], 'Polygon'], paint: { 'fill-color': '#ffffff', 'fill-outline-color': P.rc } });
  add('names', 'symbol', 'transportation_name', { minzoom: 13, filter: ['has', 'name'], layout: { 'symbol-placement': 'line', 'text-field': ['get', 'name'], 'text-font': F, 'text-size': ['interpolate', ['linear'], ['zoom'], 13, 11, 17, 13.5, 20, 15], 'text-pitch-alignment': 'viewport', 'text-rotation-alignment': 'map', 'symbol-spacing': ['step', ['zoom'], 320, 16.5, 1400, 18, 3000], 'text-padding': 10 }, paint: { 'text-color': P.text, 'text-halo-color': P.halo, 'text-halo-width': 1.6 } });
  L.push({ id: 'flat', type: 'fill', source: 'm', 'source-layer': 'building', minzoom: 13.5, maxzoom: 15, paint: { 'fill-color': P.bld, 'fill-opacity': .7 } });
  L.push({ id: 'house', type: 'fill-extrusion', source: 'm', 'source-layer': 'building', minzoom: 15, filter: ['!=', ['get', 'hide_3d'], true], paint: { 'fill-extrusion-color': ['interpolate', ['linear'], ['coalesce', ['get', 'render_height'], 6], 3, P.bld, 14, P.bldTop, 60, P.bldTop], 'fill-extrusion-height': ['interpolate', ['linear'], ['zoom'], 15, 0, 15.8, ['coalesce', ['get', 'render_height'], 6]], 'fill-extrusion-base': ['coalesce', ['get', 'render_min_height'], 0], 'fill-extrusion-opacity': P === NIGHT ? .94 : .92, 'fill-extrusion-vertical-gradient': true } });
  const sh = (id, re, img, col) => add(id, 'symbol', 'transportation_name', { maxzoom: 17.2, minzoom: 8, filter: ['all', ['has', 'ref'], ['<=', ['length', ['get', 'ref']], 7], re], layout: { 'symbol-placement': ['step', ['zoom'], 'point', 10, 'line'], 'icon-image': img, 'icon-text-fit': 'both', 'icon-text-fit-padding': [2, 5, 2, 5], 'text-field': ['get', 'ref'], 'text-font': FB, 'text-size': 12, 'text-rotation-alignment': 'viewport', 'icon-rotation-alignment': 'viewport', 'text-pitch-alignment': 'viewport', 'icon-pitch-alignment': 'viewport', 'symbol-spacing': ['step', ['zoom'], 420, 16, 1500, 17.5, 4000], 'text-padding': 30 }, paint: { 'text-color': col } });
  sh('ref-a', ['==', ['slice', ['get', 'ref'], 0, 1], 'A'], 'sh-a', '#fff'); sh('ref-b', ['==', ['slice', ['get', 'ref'], 0, 1], 'B'], 'sh-b', '#111');
  add('poi', 'symbol', 'poi', { minzoom: 15, filter: ['any', cls('fuel', 'parking', 'hospital', 'railway'), ['match', ['get', 'subclass'], ['charging_station', 'fuel', 'parking', 'hospital', 'supermarket', 'station', 'halt'], true, false]], layout: { 'icon-image': ['match', ['get', 'subclass'], 'charging_station', 'p-ev', 'fuel', 'p-fuel', 'parking', 'p-park', 'hospital', 'p-hosp', 'supermarket', 'p-shop', ['match', ['get', 'class'], 'fuel', 'p-fuel', 'parking', 'p-park', 'hospital', 'p-hosp', 'p-train']], 'icon-size': ['interpolate', ['linear'], ['zoom'], 15, .72, 18, 1], 'text-field': ['step', ['zoom'], '', 16.5, ['coalesce', ['get', 'name'], '']], 'text-font': F, 'text-size': 12, 'text-offset': [0, 1.3], 'text-anchor': 'top', 'text-max-width': 8, 'text-optional': true }, paint: { 'text-color': P.poi, 'text-halo-color': P.halo, 'text-halo-width': 1.4 } });
  add('lake', 'symbol', 'water_name', { layout: { 'text-field': ['coalesce', ['get', 'name:de'], ['get', 'name']], 'text-font': F, 'text-size': 13, 'text-max-width': 6 }, paint: { 'text-color': P.water_t, 'text-halo-color': P.halo, 'text-halo-width': 1 } });
  add('place', 'symbol', 'place', { maxzoom: 17, filter: cls('city', 'town', 'village', 'suburb', 'hamlet'), layout: { 'text-field': ['coalesce', ['get', 'name:de'], ['get', 'name']], 'text-font': FB, 'text-size': ['interpolate', ['linear'], ['zoom'], 5, ['match', ['get', 'class'], 'city', 13, 10], 10, ['match', ['get', 'class'], 'city', 20, 'town', 15, 12], 15, ['match', ['get', 'class'], 'city', 26, 'town', 20, 15]], 'text-max-width': 8, 'symbol-sort-key': ['coalesce', ['get', 'rank'], 20] }, paint: { 'text-color': P.town_t, 'text-halo-color': P.halo, 'text-halo-width': 1.8 } });
  L.push({ id: 'ev', type: 'symbol', source: 'ev', layout: { 'icon-image': ['get', 'i'], 'icon-allow-overlap': true, 'icon-size': ['interpolate', ['linear'], ['zoom'], 8, .7, 15, 1.1], 'text-field': ['step', ['zoom'], '', 10, ['get', 't']], 'text-font': FB, 'text-size': 13, 'text-offset': [0, 1.4], 'text-anchor': 'top', 'text-optional': true }, paint: { 'text-color': P.town_t, 'text-halo-color': P.halo, 'text-halo-width': 1.6 } });
  L.push({ id: 'pin', type: 'symbol', source: 'pin', layout: { 'icon-image': ['get', 'i'], 'icon-anchor': ['get', 'a'], 'icon-allow-overlap': true, 'text-field': ['coalesce', ['get', 't'], ''], 'text-font': FB, 'text-size': 14, 'text-offset': [0, .4], 'text-anchor': 'top', 'text-optional': true }, paint: { 'text-color': P.town_t, 'text-halo-color': P.halo, 'text-halo-width': 1.8 } });
  const E = { type: 'geojson', data: { type: 'FeatureCollection', features: [] } }, src = {}; for (const k of ['alt', 'rt', 'rn', 'arr', 'ev', 'pin']) src[k] = { ...E, ...(k === 'rt' ? { tolerance: .2 } : {}) };
  return { version: 8, name: 'Fahrspur', sources: { m: { type: 'vector', tiles: ['fsm://{z}/{x}/{y}'], minzoom: 0, maxzoom: 14, attribution: '' }, ...src }, layers: L, light: { anchor: 'map', position: [1.2, 160, 28], intensity: P === NIGHT ? .22 : .16 }, sky: { 'sky-color': P.sky, 'horizon-color': P.hor, 'fog-color': P.fog, 'sky-horizon-blend': .75, 'horizon-fog-blend': .7, 'fog-ground-blend': .62, 'atmosphere-blend': 0 } };
}

/* ---- small pictures ---- */
function images(map) {
  const q = 2, mk = (w, h, f) => { const c = document.createElement('canvas'); c.width = w * q; c.height = h * q; const g = c.getContext('2d'); g.scale(q, q); f(g); return g.getImageData(0, 0, w * q, h * q); }, put = (id, d, o = {}) => map.hasImage(id) || map.addImage(id, d, { pixelRatio: q, ...o });
  const rr = (g, x, y, w, h, r) => { g.beginPath(); g.roundRect(x, y, w, h, r); };
  for (const [id, bg, br] of [['sh-a', '#1257b8', '#fff'], ['sh-b', '#ffd21f', '#111']]) put(id, mk(24, 18, g => { rr(g, 1, 1, 22, 16, 4.5); g.fillStyle = bg; g.fill(); g.lineWidth = 1.2; g.strokeStyle = br; rr(g, 2, 2, 20, 14, 3.5); g.stroke(); }), { stretchX: [[16, 32]], stretchY: [[12, 24]], content: [6, 5, 42, 31] });
  const dot = (id, col, draw) => put(id, mk(26, 26, g => { g.shadowColor = '#0004'; g.shadowBlur = 3; g.shadowOffsetY = 1; g.beginPath(); g.arc(13, 13, 10.5, 0, 7); g.fillStyle = '#fff'; g.fill(); g.shadowColor = 'transparent'; g.beginPath(); g.arc(13, 13, 9, 0, 7); g.fillStyle = col; g.fill(); g.fillStyle = g.strokeStyle = '#fff'; g.lineWidth = 1.7; g.lineCap = g.lineJoin = 'round'; draw(g); }));
  const let_ = (t, s = 12) => g => { g.font = `800 ${s}px system-ui`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(t, 13, 13.6); };
  dot('p-park', '#2f6fde', let_('P')); dot('p-hosp', '#e2453b', let_('H')); dot('p-shop', '#e08a1e', g => { g.beginPath(); g.moveTo(8, 9); g.lineTo(10, 9); g.lineTo(11.5, 15); g.lineTo(17, 15); g.lineTo(18, 10.5); g.lineTo(10.5, 10.5); g.stroke(); g.beginPath(); g.arc(12.3, 17.4, 1, 0, 7); g.arc(16.3, 17.4, 1, 0, 7); g.fill(); });
  dot('p-fuel', '#d9603b', g => { rr(g, 9, 8, 5.5, 10, 1); g.fill(); g.beginPath(); g.moveTo(14.5, 13); g.quadraticCurveTo(17.5, 12.5, 17.5, 15.5); g.lineTo(17.5, 10.5); g.lineTo(16, 9); g.stroke(); }); dot('p-ev', '#1f9d63', g => { g.beginPath(); g.moveTo(14, 7); g.lineTo(9.5, 14); g.lineTo(13, 14); g.lineTo(12, 19); g.lineTo(16.5, 12); g.lineTo(13, 12); g.closePath(); g.fill(); });
  dot('p-train', '#4a5a70', g => { rr(g, 9, 7.5, 8, 9, 2); g.stroke(); g.beginPath(); g.moveTo(9, 12); g.lineTo(17, 12); g.moveTo(10.5, 19); g.lineTo(11.5, 17); g.moveTo(15.5, 19); g.lineTo(14.5, 17); g.stroke(); });
  const tri = (id, col, draw) => put(id, mk(34, 32, g => { g.lineJoin = 'round'; g.beginPath(); g.moveTo(17, 4); g.lineTo(31, 28); g.lineTo(3, 28); g.closePath(); g.shadowColor = '#0005'; g.shadowBlur = 3; g.fillStyle = '#fff'; g.lineWidth = 4.5; g.strokeStyle = '#fff'; g.stroke(); g.fill(); g.shadowColor = 'transparent'; g.lineWidth = 3; g.strokeStyle = col; g.stroke(); g.fillStyle = '#111'; g.strokeStyle = '#111'; g.lineWidth = 2; draw(g); }));
  tri('e-works', '#d9281e', g => { g.beginPath(); g.arc(15, 13.5, 1.7, 0, 7); g.fill(); g.beginPath(); g.moveTo(15, 16); g.lineTo(13, 20); g.lineTo(15, 25); g.moveTo(13, 20); g.lineTo(11, 25); g.moveTo(14.5, 17); g.lineTo(20, 21); g.lineTo(23, 25); g.lineTo(18, 25); g.stroke(); });
  tri('e-acc', '#d9281e', g => { g.lineWidth = 2.6; g.beginPath(); g.moveTo(17, 12.5); g.lineTo(17, 20); g.stroke(); g.beginPath(); g.arc(17, 24, 1.6, 0, 7); g.fill(); }); tri('e-jam', '#d9281e', g => { for (const [x, y, w] of [[17, 13.5, 6], [17, 18.5, 8], [17, 24, 10]]) { rr(g, x - w / 2, y - 1.8, w, 3.4, 1); g.fill(); } });
  put('e-shut', mk(30, 30, g => { g.shadowColor = '#0005'; g.shadowBlur = 3; g.beginPath(); g.arc(15, 15, 12.5, 0, 7); g.fillStyle = '#fff'; g.fill(); g.shadowColor = 'transparent'; g.beginPath(); g.arc(15, 15, 11, 0, 7); g.fillStyle = '#d9281e'; g.fill(); g.fillStyle = '#fff'; g.fillRect(7.5, 12.8, 15, 4.4); }));
  put('goal', mk(40, 52, g => { g.shadowColor = '#0006'; g.shadowBlur = 5; g.shadowOffsetY = 2; g.beginPath(); g.moveTo(20, 48); g.bezierCurveTo(16, 38, 5, 32, 5, 19); g.arc(20, 19, 15, Math.PI, 0); g.bezierCurveTo(35, 32, 24, 38, 20, 48); g.fillStyle = '#f0443a'; g.fill(); g.shadowColor = 'transparent'; g.lineWidth = 2; g.strokeStyle = '#fff'; g.stroke(); g.beginPath(); g.arc(20, 19, 6, 0, 7); g.fillStyle = '#fff'; g.fill(); }));
  put('me', mk(44, 44, g => { g.beginPath(); g.arc(22, 22, 20, 0, 7); g.fillStyle = 'rgba(31,120,255,.18)'; g.fill(); g.shadowColor = '#0005'; g.shadowBlur = 4; g.beginPath(); g.arc(22, 22, 10, 0, 7); g.fillStyle = '#fff'; g.fill(); g.shadowColor = 'transparent'; g.beginPath(); g.arc(22, 22, 7.2, 0, 7); g.fillStyle = '#1f78ff'; g.fill(); }));
}

/* ---- the part drawn by three.js ---- */
const G = { on: false, ok: false, cars: new Map(), posts: new Map(), lamps: new Map(), gone() { this.ok = false; this.vw = 0; this.r = null; this.lines = null; this.cars.clear(); this.posts.clear(); this.lamps.clear(); } };
// iOS can take the graphics memory away at any time (start, app in the background). Then everything 3D is made again.
function ensure(o) { try { if (!map?.style?._loaded || map.painter.context.gl.isContextLost() || G.ok && map.getLayer('fs3d')) return; if (map.getLayer('fs3d')) map.removeLayer('fs3d'); map.addLayer(layer3, 'ref-a'); } catch (e) { if (!G.said) { G.said = 1; o?.log?.('3D layer', String(e?.stack || e).slice(0, 300)); } } }
const layer3 = { id: 'fs3d', type: 'custom', renderingMode: '3d',
  onAdd(map, gl) {
    if (G.r || gl.isContextLost()) return; G.gone(); try { G.r = new T.WebGLRenderer({ canvas: map.getCanvas(), context: gl, antialias: true }); G.r.autoClear = false; G.r.toneMapping = T.ACESFilmicToneMapping;
      G.m = materials(); G.s = new T.Scene(); G.c = new T.Camera(); G.h = new T.HemisphereLight(0xe6f0ff, 0x8a8f96, 1.1); G.d = new T.DirectionalLight(0xffffff, 2.6); G.d.position.set(-4, 9, 5); G.s.add(G.h, G.d);
      const pm = new T.PMREMGenerator(G.r), e = new T.Scene(); e.add(new T.Mesh(new T.SphereGeometry(50, 24, 16), new T.ShaderMaterial({ side: T.BackSide, vertexShader: 'varying vec3 v;void main(){v=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}', fragmentShader: 'varying vec3 v;void main(){float y=normalize(v).y;vec3 c=mix(vec3(.55,.62,.7),vec3(.95,.98,1.05),smoothstep(-.05,.5,y));c=mix(vec3(.2,.21,.22),c,smoothstep(-.12,.02,y));gl_FragColor=vec4(c,1.);}' }))); G.s.environment = pm.fromScene(e).texture; G.s.environmentIntensity = .55; pm.dispose(); G.r.resetState();
      G.me = car('estate', 0x2f7bff, true); blob(G.me, 2.0, 4.75); G.s.add(G.me);
      G.lm = new T.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: .9, depthWrite: false }); G.lines = new T.Mesh(new T.BufferGeometry(), G.lm); G.lines.frustumCulled = false; G.lines.renderOrder = 1; G.s.add(G.lines); G.ls = -1e9; G.key = null; G.ok = true; } catch (e) { G.r = null; if (!gl.isContextLost()) throw e; }
  },
  render(gl, a) {
    if (!G.ok || !G.on || !G.o) return; const k = maplibregl.MercatorCoordinate.fromLngLat(G.o, 0), s = k.meterInMercatorCoordinateUnits();
    const m = new T.Matrix4().fromArray(a.defaultProjectionData?.mainMatrix || a.modelViewProjectionMatrix || a), l = new T.Matrix4().makeTranslation(k.x, k.y, k.z).scale(new T.Vector3(s, -s, s)).multiply(new T.Matrix4().makeRotationX(Math.PI / 2));
    m.multiply(l); const e = new T.Vector4(0, 0, 1, 0).applyMatrix4(m.clone().invert()), V = new T.Matrix4().makeTranslation(-e.x / e.w, -e.y / e.w, -e.z / e.w); G.c.matrixWorldInverse.copy(V); G.c.matrixWorld.copy(V).invert(); G.c.matrixAutoUpdate = G.c.matrixWorldAutoUpdate = false; G.c.projectionMatrix.copy(m).multiply(G.c.matrixWorld); G.c.projectionMatrixInverse.copy(G.c.projectionMatrix).invert(); G.r.resetState(); { const c = gl.canvas; if (G.vw !== c.width || G.vh !== c.height) { G.vw = c.width; G.vh = c.height; G.r.setViewport(0, 0, c.width, c.height); } } G.r.render(G.s, G.c); G.r.resetState();
  } };

let map, P = DAY, night = false, cur = null, idle = 0, lastF = null, ok = false, tap = null, tom = '', zNow = 18, okAt = 0;
const fc = f => ({ type: 'FeatureCollection', features: f }), line = (c, p = {}) => ({ type: 'Feature', properties: p, geometry: { type: 'LineString', coordinates: c } }), pt = (c, p = {}) => ({ type: 'Feature', properties: p, geometry: { type: 'Point', coordinates: c } });
const data = { alt: fc([]), rt: fc([]), rn: fc([]), arr: fc([]), ev: fc([]), pin: fc([]) }, set = (id, d) => { data[id] = d; map?.getSource(id)?.setData(d); };
/* the route, moved sideways into the right lane */
function pts(R, a, b, st) { const o = []; const f = s => { const p = R.at(s), h = R.head(s), l = R.lat(s); o.push(R.toLL([p[0] + Math.cos(h) * l, p[1] - Math.sin(h) * l])); }; for (let s = a; s < b; s += st) f(s); f(b); return o; }
function split(R, a, b, st) { // pieces by traffic
  const E = (R.ev || []).filter(e => e.k !== 'works' && e.k !== 'other' && e.b > a && e.a < b).map(e => ({ k: e.k === 'acc' ? 'jam' : e.k, a: Math.max(a, e.a - (e.b - e.a < 200 ? 150 : 0)), b: Math.min(b, Math.max(e.b, e.a + 200)) })), X = [...new Set([a, b, ...E.flatMap(e => [e.a, e.b])])].sort((x, y) => x - y), o = [];
  for (let i = 1; i < X.length; i++) { if (X[i] - X[i - 1] < 1) continue; const m = (X[i] + X[i - 1]) / 2, e = E.find(e => m >= e.a && m <= e.b), k = e ? e.k : 'free', l = o.at(-1); if (l && l.k === k) l.b = X[i]; else o.push({ k, a: X[i - 1], b: X[i] }); }
  return o.map(q => line(pts(R, q.a, q.b, st), { k: q.k }));
}
const ICON = { works: 'e-works', acc: 'e-acc', jam: 'e-jam', slow: 'e-jam', closed: 'e-shut', other: 'e-acc' };
function events(R) { set('ev', fc((R?.ev || []).slice(0, 60).map(e => pt(R.toLL(R.raw(Math.max(0, e.a))), { i: ICON[e.k] || 'e-acc', t: e.min ? '+' + e.min + ' min' : '' })))); }

function lanes3(R, s) { // lane marks near the car
  const a0 = Math.max(0, s - 40), a1 = Math.min(R.len, s + 260), o = R.at(s), v = [], quad = (x, w, a, b) => { const p = R.at(a), q = R.at(b), h = R.head(a), i = R.head(b), f = (p, h, x) => [p[0] + Math.cos(h) * x - o[0], .05, -(p[1] - Math.sin(h) * x - o[1])]; const A = f(p, h, x - w), B = f(p, h, x + w), C = f(q, i, x + w), D = f(q, i, x - w); v.push(...A, ...B, ...C, ...A, ...C, ...D); };
  for (let a = Math.ceil(a0 / 6) * 6; a < a1; a += 6) { const r = R.road(a), n = r.n || 1, dash = R.base(a).mw ? 18 : 12; if (n > 1 && a % dash < 6) for (let i = 1; i < n; i++) quad(r.l + (r.r - r.l) * i / n, .075, a, a + 6); if (R.base(a).mw || n > 1) { quad(r.l + .15, .09, a, a + 6); quad(r.r - .15, .09, a, a + 6); } }
  const g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(v, 3)); G.lines.geometry.dispose(); G.lines.geometry = g; G.ls = s; G.lo = R.toLL(o);
}
function things(f, at) {
  const put = (m, id, mk) => { let g = m.get(id); if (!g) { g = mk(); m.set(id, g); G.s.add(g); } g.seen = f.now; return g; }, sweep = m => { for (const [k, g] of m) if (g.seen !== f.now) { G.s.remove(g); m.delete(k); } };
  for (const o of f.objs || []) { if (o.k > 5 || o.y == null || o.z > 160 || Math.abs(o.y) > 24) continue; const kind = o.k === 0 ? 'p' : o.k === 1 || o.k === 3 ? 'b' : o.k === 4 ? 'bus' : o.k === 5 ? 'truck' : ['sedan', 'suv', 'estate'][o.id % 3], g = put(G.cars, o.id + kind, () => { const g = kind === 'p' ? person(false) : kind === 'b' ? person(true) : kind === 'bus' || kind === 'truck' ? big(kind) : car(kind, [0xdfe3e7, 0xb9c0c7, 0x5a626b, 0xf0f1f2, 0x8f979f][o.id % 5]); if (kind !== 'p' && kind !== 'b') blob(g, kind.length > 3 ? 2.6 : 1.9, kind === 'truck' || kind === 'bus' ? 11.8 : 4.6); return g; });
    const q = at(f.s + o.z + (o.oncoming ? 4.5 : 0), f.base + o.y); g.position.set(q[0], .02, q[1]); g.rotation.y = -q[2] + (o.oncoming ? Math.PI : 0); if (g.tail) g.tail.forEach(t => t.material = !o.oncoming && o.vz < -3 && o.vz > -18 ? G.m.brake : G.m.red); }
  sweep(G.cars);
  for (const t of f.signs || []) { const g = put(G.posts, t.id + t.code, () => signPost(t.code)), q = at(f.s + t.z, (t.X || 0) + f.ego), y = Math.max(1.6, Math.min(6, t.up || 2)); g.position.set(q[0], y, q[1]); g.rotation.y = -q[2]; g.scale.setScalar(1.15); g.pole.scale.y = y; g.pole.position.y = -y / 2; } sweep(G.posts);
  for (const o of f.objs || []) if (o.k === 6 && o.light > 0 && o.z < 140) { const g = put(G.lamps, o.id, lampPost), q = at(f.s + o.z, Math.max(-9, Math.min(9, f.ego + o.x))), y = 3.4; g.position.set(q[0], y, q[1]); g.rotation.y = -q[2]; g.pole.scale.y = y; g.pole.position.y = -y / 2; const i = [, 0, 1, 2][o.light]; g.lens.forEach((l, j) => l.material.emissiveIntensity = j === i ? 5 : 0); g.halo2.material.color.set([0xff2414, 0xffb400, 0x1ee07a][i]); g.halo2.position.set(0, .35 - i * .35, .2); } sweep(G.lamps);
}

window.M3 = {
  G, ready: false, err: '', T: getTile, putTile, tidy, template,
  init(box, o = {}) {
    this.args = [box, o]; try {
      night = !!o.night; P = night ? NIGHT : DAY; tap = o.tap;
      map = new maplibregl.Map({ container: box, style: style(P), center: o.center || [9.0, 50.1], zoom: o.zoom ?? 12, pitch: 0, maxPitch: 80, attributionControl: false, fadeDuration: 120, canvasContextAttributes: { antialias: true, powerPreference: 'high-performance' }, pixelRatio: Math.min(2, devicePixelRatio || 1), dragRotate: true, localIdeographFontFamily: false, maxTileCacheSize: 160, refreshExpiredTiles: false, cancelPendingTileRequestsWhileZooming: true });
      map.on('style.load', () => { images(map); for (const k in data) map.getSource(k)?.setData(data[k]); ensure(o); this.flow(tom); });
      const me = map, cv = map.getCanvas(); let wait;
      cv.addEventListener('webglcontextlost', () => { if (me !== map) return; G.gone(); this.lost = (this.lost || 0) + 1; o.log?.('map graphics lost', this.lost); const look = n => { clearTimeout(wait); wait = setTimeout(() => { if (me !== map || !me.painter.context.gl.isContextLost()) return; if (document.hidden) return look(1500); this.renew(); }, n); }; look(4000); });
      cv.addEventListener('webglcontextrestored', () => { clearTimeout(wait); o.log?.('map graphics back'); for (const n of [300, 1500, 4000]) setTimeout(() => me === map && ensure(o), n); });
      map.on('load', () => { ok = this.ready = true; okAt = Date.now(); o.load?.(); tidy(); });
      map.on('error', e => { const m = String(e.error?.message || e.error); if (/tile |fetch|Load failed|abort/i.test(m)) return; this.err = m; o.log?.('map', m.slice(0, 300)); });
      map.on('click', e => { const f = map.queryRenderedFeatures([[e.point.x - 10, e.point.y - 10], [e.point.x + 10, e.point.y + 10]], { layers: ['alt', 'poi', 'ev'].filter(l => map.getLayer(l)) })[0]; tap?.(f ? { layer: f.layer.id, p: f.properties, ll: f.geometry.type === 'Point' ? f.geometry.coordinates : [e.lngLat.lng, e.lngLat.lat] } : { ll: [e.lngLat.lng, e.lngLat.lat] }); });
      let hold; map.on('touchstart', e => { clearTimeout(hold); if (e.points?.length === 1) hold = setTimeout(() => o.hold?.([e.lngLat.lng, e.lngLat.lat]), 650); }); for (const n of ['touchmove', 'touchend', 'movestart']) map.on(n, () => clearTimeout(hold)); map.on('contextmenu', e => o.hold?.([e.lngLat.lng, e.lngLat.lat]));
      for (const n of ['dragstart', 'zoomstart', 'rotatestart']) map.on(n, e => { if (e.originalEvent) { idle = performance.now(); o.free?.(); } });
      return true;
    } catch (e) { this.err = String(e?.stack || e); o.log?.('map did not start', this.err.slice(0, 400)); return false; }
  },
  get map() { return map; },
  theme(n) { if (!map || n === night) return; this.rd = null; night = n; P = n ? NIGHT : DAY; map.setStyle(style(P), { diff: false }); },
  resize() { map?.resize(); },
  /* live flow on all roads, with the driver's own TomTom key */
  flow(key) { tom = key || ''; if (!map || !map.isStyleLoaded() && !map.getSource('m')) return; if (map.getLayer('flow')) map.removeLayer('flow'); if (map.getSource('flow')) map.removeSource('flow'); if (!tom) return;
    map.addSource('flow', { type: 'vector', tiles: [`https://api.tomtom.com/traffic/map/4/tile/flow/relative/{z}/{x}/{y}.pbf?key=${encodeURIComponent(tom)}&t=${Math.floor(Date.now() / 12e4)}`], minzoom: 6, maxzoom: 18 });
    map.addLayer({ id: 'flow', type: 'line', source: 'flow', 'source-layer': 'Traffic flow', layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': ['case', ['==', ['get', 'road_closure'], true], '#7a1220', ['step', ['coalesce', ['get', 'traffic_level'], 1], '#b3151a', .25, '#f03a2e', .55, '#ff9f1a', .82, '#35b566']], 'line-width': ['interpolate', ['linear'], ['zoom'], 8, 1.4, 13, 2.6, 17, 5], 'line-offset': ['interpolate', ['linear'], ['zoom'], 12, 1, 17, 7], 'line-opacity': .9 } }, 'alt'); },
  clear() { cur = null; G.on = false; for (const k of ['alt', 'rt', 'rn', 'arr', 'ev', 'pin']) set(k, fc([])); },
  pins(l) { set('pin', fc(l.map(p => pt(p.ll, { i: p.i || 'goal', a: p.i === 'me' || /^p-/.test(p.i || '') ? 'center' : 'bottom', t: p.t || '' })))); },
  /* overview of one or more routes */
  plan(Rs, i, pad, o = {}) { cur = null; G.on = false; const R = Rs[i], st = Math.max(12, R.len / 2500); set('alt', fc(Rs.flatMap((q, j) => j === i ? [] : [line(pts(q, 0, q.len, st), { j })]))); set('rt', fc(split(R, 0, R.len, st))); set('rn', fc([])); set('arr', fc([])); events(R); this.pins([{ ll: R.toLL(R.raw(R.len)), i: 'goal' }, { ll: R.toLL(R.raw(0)), i: 'me' }]);
    const b = new maplibregl.LngLatBounds(); for (const q of Rs) for (let s = 0; s <= q.len; s += q.len / 60) b.extend(q.toLL(q.raw(s))); map.stop(); map.setPadding({ top: 0, bottom: 0, left: 0, right: 0 }); map.fitBounds(b, { padding: pad, pitch: 0, bearing: 0, duration: o.now ? 0 : 900, maxZoom: 16 }); },
  look(ll, z, o = {}) { map?.easeTo({ center: ll, zoom: z, pitch: o.pitch || 0, bearing: o.bearing || 0, padding: o.pad || { top: 0, bottom: 0, left: 0, right: 0 }, duration: o.ms ?? 700 }); },
  free: () => performance.now() - idle < 9000 && idle > 0, follow() { idle = 0; },
  dirty() { cur = null; },
  quality(q) { const r = Math.min(q, devicePixelRatio || 1); if (map && Math.abs(map.getPixelRatio() - r) > .05) map.setPixelRatio(r); },
  renew() { const [box, o] = this.args, c = map.getCenter(), z = map.getZoom(); o.log?.('map starts again'); ok = this.ready = false; G.gone(); try { map.remove(); } catch { } box.replaceChildren(); cur = null; this.init(box, { ...o, night, center: [c.lng, c.lat], zoom: z }); },
  /* one picture of the drive. f: R s v hd ego base now pad next(man) objs signs all */
  drive(f) {
    if (!ok) return; const { R, s } = f; const at = (z, x) => { const a = Math.max(0, Math.min(R.len, z)), q = R.at(a), h = R.head(a); return [q[0] + Math.cos(h) * x - G.xy[0], -(q[1] - Math.sin(h) * x - G.xy[1]), h]; };
    const key = R.len + '|' + (R.pack ? 1 : 0) + '|' + (R.ev || []).length + '|' + (R.evAt || 0);
    if (cur !== R || this.key !== key) { cur = R; this.key = key; this.nx = -1; set('alt', fc([])); events(R); this.pins([{ ll: R.toLL(R.raw(R.len)), i: 'goal' }]); this.ma = null; G.ls = -1e9; }
    const st = R.len > 60000 ? 15 : 8; if (this.nx < 0 || s > this.nx - 250 || s < this.nx - 1000) { this.nx = Math.min(R.len, s + 700); set('rt', fc(this.nx < R.len ? split(R, this.nx, R.len, st) : [])); this.rn = 0; }
    if (!(f.now - (this.rn || 0) < 280)) { this.rn = f.now; set('rn', fc(split(R, Math.min(s + 1, this.nx), this.nx, 5))); }
    if (f.road !== this.rd) { this.rd = f.road; map.getLayer('names') && map.setFilter('names', f.road ? ['all', ['has', 'name'], ['!=', ['get', 'name'], f.road]] : ['has', 'name']); }
    const m = f.man; if (m !== this.ma) { this.ma = m; const o = []; if (m && m.type !== 'arrive') { const a = Math.max(0, m.d - 32), b = Math.min(R.len, m.d + 30), c = pts(R, a, b, 3), h = R.head(b), p = R.at(b), l = R.lat(b), F = (x, y) => R.toLL([p[0] + Math.cos(h) * (l + x) + Math.sin(h) * y, p[1] - Math.sin(h) * (l + x) + Math.cos(h) * y]); o.push(line(c), { type: 'Feature', properties: {}, geometry: { type: 'Polygon', coordinates: [[F(-2.1, -.4), F(0, 4), F(2.1, -.4), F(-2.1, -.4)]] } }); } set('arr', fc(o)); }
    // three.js part, around the car
    const p = R.at(s), h = R.head(s); G.on = true; G.xy = p; G.o = R.toLL(p); if (!G.ok) { if (f.now - (this.en || 0) > 2000) { this.en = f.now; ensure(this.args[1]); } } else {
    if (Math.abs(s - G.ls) > 25 || this.key !== G.key) { G.key = this.key; lanes3(R, s); this.lp = p; } const d = this.lp; G.lines.position.set(d[0] - p[0], 0, -(d[1] - p[1])); G.lm.opacity = night ? .55 : 1; G.lm.color.set(0xffffff);
    const q = at(s, f.ego), k = f.scale || 1.25; G.me.position.set(q[0], .03, q[1]); G.me.rotation.y = -f.hd; G.me.scale.setScalar(k); G.me.tail.forEach(t => t.material = f.brake ? G.m.brake : G.m.red); G.h.intensity = night ? .7 : 1.1; G.d.intensity = night ? .9 : 1.7; G.r.toneMappingExposure = night ? .95 : 1.05; things(f, at); }
    // camera
    if (this.free()) { map.triggerRepaint(); return; }
    const near = m ? Math.max(0, Math.min(1, 1 - (m.d - s - 60) / 260)) : 0, zt = f.all ? 0 : (f.v > 25 ? 18.3 : f.v > 15 ? 18.7 : 19.15) + near * .35 * (f.v < 25 ? 1 : .6); zNow += (zt - zNow) * Math.min(1, (f.dt || .03) * 1.1); if (Math.abs(zNow - zt) > 3) zNow = zt;
    const e = R.at(Math.min(R.len, s + 4)), c = [p[0] + Math.sin(f.hd) * 6 + Math.cos(f.hd) * f.ego * .8, p[1] + Math.cos(f.hd) * 6 - Math.sin(f.hd) * f.ego * .8];
    if (f.all) { if (f.now - (this.oa || 0) > 4000) { this.oa = f.now; const b = new maplibregl.LngLatBounds(); for (let i = 0; i <= 40; i++) b.extend(R.toLL(R.raw(s + (R.len - s) * i / 40))); map.stop(); map.setPadding({ top: 0, bottom: 0, left: 0, right: 0 }); map.fitBounds(b, { padding: f.fit, pitch: 0, bearing: 0, duration: 700 }); } return; } this.oa = 0;
    map.jumpTo({ center: R.toLL(c), zoom: zNow, bearing: f.hd / RAD, pitch: f.flat ? 0 : 67 + Math.min(4, f.v / 7), padding: f.pad });
  }
};

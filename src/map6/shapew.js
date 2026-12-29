import { parse, houses, SH } from './shape.js';
self.onmessage = e => { const { id, b, reg, tm } = e.data; try { const T = houses(parse(b, reg, tm)); for (const h of T.h) h.t = Int32Array.from(h.t); self.postMessage({ id, T: { ll: T.ll, p: T.p, f: T.f, h: T.h }, how: SH.how, ext: SH.ext }, [T.p.buffer]); } catch (x) { self.postMessage({ id, e: String(x && x.message || x) }); } };

#include "percep.h"
#include <math.h>
#include <stdlib.h>
#ifdef FSD
#include <stdio.h>
#endif
#include <string.h>

enum { NB = 28 };
enum { NX = 481, NZ = 44, NT = 48 };             // 5 cm x steps over +-12 m
#define XS 0.05f
#define X0 (-12.0f)
typedef struct { FSObj o; double t; int miss; float iz; double t0; int lv[4];
  double tr; float ds[6], fig, no; float gx, gy, gh, gw; int ghost;                 // light reader: when, votes for the arrow, votes for a light that is not for cars
  float a[3][NB]; float at[NB]; int na; double tb; } Trk; // brightness of the left and right signals and of blue lamps over the last looks
struct FSCtx {
  float pitch, yaw, prior, cand; int known, streak; float weak; int aimed;
  int on; float l, r, th, k, conf, nl, nr; int lost;
  float wl, wr, wth, wk, wq; int wm, wn; float way; // way: metres driven
  int sn, hl;                                       // looks with one side hidden, times seen in a row
  Trk t[NT]; int nt, next;
};
FSCtx *fs_new(void) { FSCtx *c = calloc(1, sizeof *c); c->next = 1; return c; }
void fs_free(FSCtx *c) { free(c); }
void fs_calib(FSCtx *c, float p, float y, int known) { c->aimed = 0; c->pitch = c->prior = p; c->yaw = y; c->known = known; c->streak = 0; c->weak = 0; }

/* the angles found from the moving picture: trusted more than the lines */
void fs_aim(FSCtx *c, float p, float y) { c->aimed = 1; float d = y - c->yaw; c->yaw = y; c->th += d; c->prior = p; if (!c->known || fabsf(c->pitch - p) > .02f) { c->pitch = p; c->cand = p; c->known = 1; c->weak = 0; } }
void fs_prior(FSCtx *c, float p) { c->prior = p; if (!c->known) c->pitch = p; }

static float iou(const FSDet *a, const FSDet *b) {
  float x = fminf(a->x + a->w / 2, b->x + b->w / 2) - fmaxf(a->x - a->w / 2, b->x - b->w / 2);
  float y = fminf(a->y + a->h / 2, b->y + b->h / 2) - fmaxf(a->y - a->h / 2, b->y - b->h / 2);
  if (x <= 0 || y <= 0) return 0;
  return x * y / (a->w * a->h + b->w * b->h - x * y);
}
// vehicles in the wide sense: car, motorcycle, bus, truck, tram; lamps and stop signs hang in the air
static int veh_(int k) { return (k >= 2 && k <= 5) || k == 8; }
static int air_(int k) { return k == 6 || k == 7; }
static int bydet(const void *a, const void *b) { float d = ((const FSDet *)b)->p - ((const FSDet *)a)->p; return d > 0 ? 1 : d < 0 ? -1 : 0; }

int fs_decode(const float *o, int n, int kinds, int nw, int nh, float ox, float oy, float ow, float oh, FSDet *d, int max) {
  FSDet c[400]; int m = 0, i = 0;
  for (int st = 8; st <= 32; st *= 2)
    for (int gy = 0; gy < nh / st; gy++)
      for (int gx = 0; gx < nw / st; gx++, i++) {
        if (i >= n || m >= 400) continue;
        int k = 0; float p = 0;
        for (int j = 0; j < kinds && j < 13; j++) if (o[(4 + j) * n + i] > p) { p = o[(4 + j) * n + i]; k = j < 9 ? j : 9; } // 9: dog, horse, sheep, cow and what looks like them
        if (p < (k == 6 ? .45f : k == 8 ? .42f : k == 9 ? .50f : k == 0 || k == 1 ? .35f : .40f)) continue; // measured on night drives with the network of 7.0
        FSDet q = { ox + (o[i] + gx) * st / nw * ow, oy + (o[n + i] + gy) * st / nh * oh,
                    expf(fminf(o[2 * n + i], 8)) * st / nw * ow, expf(fminf(o[3 * n + i], 8)) * st / nh * oh, p, k };
        c[m++] = q;
      }
  qsort(c, m, sizeof *c, bydet);
  int r = 0;
  for (int a = 0; a < m && r < max; a++) {
    int ok = 1;
    for (int b = 0; b < r && ok; b++) {
      int veh = veh_(c[a].k) && veh_(d[b].k);
      if ((c[a].k == d[b].k || veh) && iou(&c[a], &d[b]) > .5f) ok = 0;
    }
    if (ok) d[r++] = c[a];
  }
  return r;
}

// ---- lane lines: look at the road from above, find thin bright strips, fit two parallel lines
static float rowz[NZ];
static void rows(void) { if (rowz[0]) return; for (int i = NZ - 1; i >= 0; i--) rowz[i] = 1 / (1 / 38.f + (1 / 6.5f - 1 / 38.f) * (1 - i / (NZ - 1.f))); }
static void top(const uint8_t *Y, int w, int h, int st, float f, float cam, float pitch, float yaw, float roll, float *R) {
  float cp = cosf(pitch), sp = sinf(pitch), cr = cosf(roll), sr = sinf(roll);
  for (int i = 0; i < NZ; i++) {
    float z = rowz[i], line[NX]; int bad[NX];
    int half = (int)fmaxf(1, fminf(8, .18f * f / z / 2 / 2)); // vertical smoothing for near rows
    for (int j = 0; j < NX; j++) {
      float x = X0 + j * XS, xc = x - yaw * z, yc = cam * cp + z * sp, zc = z * cp - cam * sp;
      float u = f * xc / zc, v = f * yc / zc, uu = u * cr - v * sr + w / 2.f, vv = u * sr + v * cr + h / 2.f;
      int a = (int)uu, b = (int)vv; bad[j] = a < 1 || b < half || a >= w - 2 || b >= h - half - 1;
      if (bad[j]) { line[j] = 0; continue; }
      float fx = uu - a, s = 0;
      for (int q = -half; q <= half; q += half) { const uint8_t *p = Y + (b + q) * st + a; s += p[0] * (1 - fx) + p[1] * fx; }
      line[j] = s / 3;
    }
    float *r = R + i * NX; memset(r, 0, NX * sizeof *r);
    for (int j = 9; j < NX - 9; j++) {
      if (bad[j - 9] || bad[j + 9]) continue;
      float m = (line[j - 1] + line[j] + line[j + 1]) / 3, a = (line[j - 7] + line[j - 8] + line[j - 9]) / 3, b = (line[j + 7] + line[j + 8] + line[j + 9]) / 3;
      float q = m - fmaxf(a, b), base = (a + b) / 2;
      if (fabsf(a - b) > .6f * q + 14) q = 0;       // a shadow edge, not a strip
      q = q / (base * .18f + 9); r[j] = q > .5f ? fminf(q, 2.f) : 0;
    }
  }
}
static float at(const float *r, float x) { float q = (x - X0) / XS; int i = (int)q; if (q < 1 || i >= NX - 2) return 0; float a = fmaxf(r[i], r[i + 1]); return fmaxf(a, r[i - 1] * .7f); }
// share of the strip rows that a line hits, far rows count too because rows are even in 1/z
static float hit(const float *R, float x0, float th, float k) { float s = 0; for (int i = 0; i < NZ; i++) { float z = rowz[i]; s += at(R + i * NX, x0 + th * z + k * z * z / 2); } return s / NZ; }

// Streets in town often have no line in the middle, but their two edges are plain to see. Then the road itself is the measure.
// And a country road may show only the line on my left. Nothing here is a painted lane: the caller has to know that (wm).
static void wide(FSCtx *c, const float *R, float dt) {
  float bs = 0, L = 0, Q = 0, T = 0, K = 0; int M = 0;
  for (float th = -.09f; th <= .0901f; th += .01f) for (float k = -.004f; k <= .00401f; k += .002f) {
    float H[126]; for (int j = 0; j < 126; j++) H[j] = hit(R, -8 + j * .1f, th, k);
    for (int a = 0; a <= 61; a++) { if (H[a] < .26f) continue;                       // left edge 8 .. 1.9 m to the left
      for (int b = a + 47 > 88 ? a + 47 : 88; b < 126 && b <= a + 100; b++) { if (H[b] < .26f) continue; // right edge .8 .. 4.5 m to the right, 4.7 .. 10 m of road
        float s = sqrtf(H[a] * H[b]) - fabsf(th) * .5f - fabsf(k) * 10, mid = 0;
        for (int j = a + 20; j <= b - 20; j++) mid = fmaxf(mid, H[j]);
        s -= mid * .35f; if (s > bs) { bs = s; L = -8 + a * .1f; Q = -8 + b * .1f; T = th; K = k; M = 1; } } }
  }
  if (bs < .27f) { bs = 0; M = 0;
    for (float th = -.07f; th <= .0701f; th += .01f) for (float k = -.004f; k <= .00401f; k += .002f) for (int j = 0; j <= 20; j++) {
      float x = -2.8f + j * .1f, h = hit(R, x, th, k), s = h - fabsf(th) * .5f - fabsf(k) * 10 - fabsf(x + 1.7f) * .05f;
      if (s > bs) { bs = s; L = x; Q = x + 3.2f; T = th; K = k; M = 2; } }
    if (bs < .52f) M = 0; }
  if (!M) { c->wq *= fmaxf(0, 1 - dt * 2.2f); if (c->wq < .12f) { c->wq = 0; c->wm = 0; c->wn = 0; } return; }
  if (c->wm != M || fabsf(L - c->wl) > .9f || M == 1 && fabsf(Q - c->wr) > .9f) { // something else: first see it a few times
    if (c->wn > 0 && c->wq > .3f) { c->wq *= fmaxf(0, 1 - dt * 3); if (c->wq > .3f) return; }
    c->wm = M; c->wl = L; c->wr = Q; c->wth = T; c->wk = K; c->wn = 1; c->wq = .1f; return; }
  float a = fminf(1, dt * 4); c->wn++; c->wl += (L - c->wl) * a; c->wr += (Q - c->wr) * a; c->wth += (T - c->wth) * a; c->wk += (K - c->wk) * a * .6f;
  c->wq += (fminf(1, bs * 1.6f) - c->wq) * fminf(1, dt * 2);
}

void fs_lane(FSCtx *c, const uint8_t *Y, int w, int h, int st, float f, float cam, float roll, float v, float dt, FSLane *o) {
  static float R[NZ * NX]; rows(); if (v > 0 && v < 90 && dt > 0 && dt < 2) c->way += v * dt;
  float best = 0, bp = c->pitch, bl = 0, br = 0, bt = 0, bk = 0;
  float span = c->known ? .006f : .036f; int np = c->known ? 3 : 13;
  int track = c->on && c->known;
  for (int ip = 0; ip < np; ip++) {
    float base = c->known ? c->pitch : c->prior, p = base + (np == 1 ? 0 : span * (2.f * ip / (np - 1) - 1));
    top(Y, w, h, st, f, cam, p, c->yaw, roll, R);
    float t0 = track ? c->th - .02f : -.07f, t1 = track ? c->th + .0201f : .0701f, ts = track ? .005f : .01f;
    float k0 = track ? c->k - .0008f : -.004f, k1 = track ? c->k + .00081f : .00401f, ks = track ? .0004f : .001f;
    for (float th = t0; th <= t1; th += ts) for (float k = k0; k <= k1; k += ks) {
      float H[101]; // offsets -5..5 m in 10 cm steps
      for (int j = 0; j <= 100; j++) H[j] = hit(R, -5 + j * .1f, th, k);
      for (int a = 20; a < 50; a++) { if (H[a] < .10f) continue;       // left line 0.1..3 m to the left
        for (int b = a + 25; b <= a + 43 && b <= 81; b++) { if (b < 51 || H[b] < .10f) continue;
          float s = sqrtf(H[a] * H[b]) * 1.6f + .2f * (H[a] + H[b]) - fabsf((b - a) * .1f - 3.5f) * .05f - fabsf(k) * 12 - fabsf(p - base) * (c->known ? 4 : 1.5f) - fabsf(th) * .4f;
          if (track) s -= .10f * (fabsf(-5 + a * .1f - c->l) + fabsf(-5 + b * .1f - c->r));
          if (s > best) { best = s; bp = p; bl = -5 + a * .1f; br = -5 + b * .1f; bt = th; bk = k; } } } }
  }
  // once the angle is measured, painted lines may correct it only a little; wet edges and kerbs would turn the whole world
  if (c->aimed) bp = fmaxf(c->prior - .02f, fminf(c->prior + .02f, bp));
  int ok = best > .30f;
  if (!c->known) { // believe a new camera angle only after it was seen many times
    if (best > .42f && c->streak && fabsf(bp - c->cand) < .010f) { c->streak++; c->cand += (bp - c->cand) * .2f; } else { c->streak = best > .42f; c->cand = bp; }
    if (c->streak >= 10) { c->known = 1; c->pitch = c->cand; c->weak = 0; } else ok = 0;
  } else { c->weak += best > .45f ? -2 * dt : dt; if (c->weak < 0) c->weak = 0; if (c->weak > 8) { c->known = 0; c->streak = 0; c->pitch = c->prior; c->on = 0; c->conf = 0; ok = 0; } }
  if (ok) { // finer position
    top(Y, w, h, st, f, cam, bp, c->yaw, roll, R); float q = 0, L = bl, Q = br;
    for (float d = -.08f; d <= .081f; d += .02f) { float s = hit(R, bl + d, bt, bk); if (s > q) { q = s; L = bl + d; } }
    q = 0; for (float d = -.08f; d <= .081f; d += .02f) { float s = hit(R, br + d, bt, bk); if (s > q) { q = s; Q = br + d; } }
    bl = L; br = Q;
    { float wd = br - bl; int nl = 0, nr = 0; for (int side = 0; side < 2; side++) for (int j = 1; j <= 3; j++) { float b = 0; for (float d = -.5f; d <= .51f; d += .1f) b = fmaxf(b, hit(R, side ? br + j * wd + d : bl - j * wd - d, bt, bk)); if (b < (j == 1 ? .13f : .10f)) break; if (side) nr = j; else nl = j; }
      float g = c->on ? fminf(1, dt * .7f) : 1; c->nl += (nl - c->nl) * g; c->nr += (nr - c->nr) * g; }
    int jump = c->on && fabsf((bl + br) - (c->l + c->r)) > 1.2f;
    float a = !c->on || jump ? 1 : fminf(1, dt * 7);
    c->l += (bl - c->l) * a; c->r += (br - c->r) * a; c->th += (bt - c->th) * a; c->k += (bk - c->k) * fminf(1, a * .6f);
    c->conf += (fminf(1, (best - .25f) / .5f) - c->conf) * (c->on ? fminf(1, dt * 4) : 1); c->on = 1; c->lost = 0;
    if (v > 8) { c->pitch += (bp - c->pitch) * fminf(.05f, dt * .25f);
      if (0) {} } // straight on average: the rest is how the phone sits
    c->wq = 0; c->wm = 0; c->wn = 0;
  } else { if (c->known && !c->on) { top(Y, w, h, st, f, cam, c->pitch, c->yaw, roll, R); wide(c, R, dt); }
    c->conf *= fmaxf(0, 1 - dt * 2); if (++c->lost > (int)(1.2f / fmaxf(dt, .02f))) { c->on = 0; c->conf = 0; } }
  if (c->pitch > .5f) c->pitch = .5f; if (c->pitch < -.5f) c->pitch = -.5f;
  if (c->yaw > .3f) c->yaw = .3f; if (c->yaw < -.3f) c->yaw = -.3f;
  o->pitch = c->pitch; o->yaw = c->yaw; o->on = c->on; o->l = c->l; o->r = c->r; o->th = c->th; o->k = c->k; o->conf = c->conf; o->nl = c->nl; o->nr = c->nr;
  o->wm = c->wn > 3 && c->wq > .3f && !c->on ? c->wm : 0; o->wl = c->wl; o->wr = c->wr; o->wth = c->wth; o->wk = c->wk; o->wq = c->wq;
}

// ---- the same with the road surface. The network gives two pictures: where the lines are and where one can drive. Seen from above the
// road is straightened (heading and bend) until lines and edges stand upright; then the borders left and right of the car are read off.
enum { HN = 300 };                                  // x from -9 to +6 m in 5 cm steps
#define HX (-9.0f)
typedef struct { float x, line, edge, h; } Brd;
static void surface(const uint8_t *D, int w, int h, int st, float f, float cam, float pitch, float yaw, float roll, uint8_t *G, float *E) {
  float cp = cosf(pitch), sp = sinf(pitch), cr = cosf(roll), sr = sinf(roll);
  for (int i = 0; i < NZ; i++) {
    float z = rowz[i]; uint8_t *g = G + i * NX; float *e = E + i * NX; memset(e, 0, NX * sizeof *e);
    for (int j = 0; j < NX; j++) {
      float x = X0 + j * XS, xc = x - yaw * z, yc = cam * cp + z * sp, zc = z * cp - cam * sp, u = f * xc / zc, v = f * yc / zc;
      int a = (int)(u * cr - v * sr + w / 2.f), b = (int)(u * sr + v * cr + h / 2.f);
      g[j] = a < 2 || a >= w - 2 || b < 0 || b >= h ? 2 : D[b * st + a] > 127;              // 2: outside the picture
    }
    int lo = -1, hi = -1; for (int j = 0; j < NX; j++) if (g[j] == 1) { if (lo < 0) lo = j; hi = j; }
    if (lo < 0 || hi - lo < 36) continue;
    // the outermost ends only: what stands in the middle of the road is a car and not an edge; an end at the edge of the picture is none
    int a = lo - 1, b = hi + 1; 
    if (a > 12 && g[a] == 0 && g[a - 8] == 0) for (int q = -4; q <= 4; q++) e[a + q] = fmaxf(e[a + q], 1 - abs(q) * .18f);
    if (b < NX - 13 && g[b] == 0 && g[b + 8] == 0) for (int q = -4; q <= 4; q++) e[b + q] = fmaxf(e[b + q], 1 - abs(q) * .18f);
  }
}
// how much of a border stands at each x when the road is straightened; only rows inside the picture count
static void columns(const float *R, const uint8_t *G, float th, float k, int step, float *H) {
  float A[NZ], B[NZ]; for (int i = 0; i < NZ; i++) { float z = rowz[i], g = th + k * z; B[i] = sqrtf(1 + g * g); A[i] = (th * z + k * z * z / 2 - X0) / XS + .5f; } // across a slanting road the same width looks wider
  for (int j = 0; j < HN; j += step) { float s = 0, x = HX / XS + j; int n = 0;
    for (int i = 0; i < NZ; i++) { int a = (int)(x * B[i] + A[i]); if (a < 3 || a >= NX - 3 || G[i * NX + a] == 2) continue; n++; s += R[i * NX + a]; }
    H[j] = n >= 14 ? s / n : 0; }
}
static float upright(const float *R, const uint8_t *G, float th, float k) {
  static float H[HN]; columns(R, G, th, k, 3, H); float s = 0;
  for (int j = 0; j < HN; j += 3) { float x = fabsf(HX + j * XS), w = x < 2.6f ? 1 : x < 5 ? 1 - (x - 2.6f) * .25f : .4f * fmaxf(.3f, 1 - (x - 5) * .2f); s += H[j] * H[j] * w; }
  return s;
}
static void widen(const float *R, float *P) { // a coarse search needs wide lines, wider far away
  for (int i = 0; i < NZ; i++) { int q = rowz[i] < 10 ? 2 : rowz[i] < 18 ? 4 : 7; const float *r = R + i * NX; float *p = P + i * NX;
    for (int j = 0; j < NX; j++) { float m = 0; for (int a = j - q < 0 ? 0 : j - q; a <= j + q && a < NX; a++) if (r[a] > m) m = r[a]; p[j] = m; } }
}
static int borders(const float *L, const float *E, const uint8_t *G, float th, float k, Brd *b, int max) {
  static float A[HN], B[HN], S[HN]; columns(L, G, th, k, 1, A); columns(E, G, th, k, 1, B); int n = 0;
  for (int j = 0; j < HN; j++) { float a = 0, e = 0; for (int q = -2; q <= 2; q++) if (j + q >= 0 && j + q < HN) { a = fmaxf(a, A[j + q]); e = fmaxf(e, B[j + q]); } S[j] = a + .7f * e; }
  for (int j = 6; j < HN - 6 && n < max; j++) {
    if (S[j] < .13f) continue; int top = 1; for (int q = -6; q <= 6 && top; q++) if (S[j + q] > S[j] || (S[j + q] == S[j] && q < 0)) top = 0;
    if (!top) continue;
    float m = 0, x = 0, a = 0, e = 0; for (int q = -5; q <= 5; q++) { int t = j + q; if (t < 0 || t >= HN) continue; float v = A[t] + .7f * B[t]; m += v * v; x += v * v * t; a = fmaxf(a, A[t]); e = fmaxf(e, B[t]); }
    b[n++] = (Brd){ HX + x / m * XS, a, e, S[j] }; }
  return n;
}
// share of road surface between two borders
static float paved(const uint8_t *G, float th, float k, float l, float r) { int n = 0, y = 0;
  for (int i = 0; i < NZ; i++) for (float x = l + .4f; x <= r - .39f; x += .3f) { float z = rowz[i], g = th + k * z; int a = (int)((x * sqrtf(1 + g * g) + th * z + k * z * z / 2 - X0) / XS); if (a < 0 || a >= NX || G[i * NX + a] == 2) continue; n++; y += G[i * NX + a]; }
  return n > 20 ? y / (float)n : 0; }

void fs_lane2(FSCtx *c, const uint8_t *Y, const uint8_t *D, int w, int h, int st, float f, float cam, float roll, float v, float dt, FSLane *o) {
  if (!c->known || !D) { fs_lane(c, Y, w, h, st, f, cam, roll, v, dt, o); return; }
  static float R[NZ * NX], E[NZ * NX], M[NZ * NX], P[NZ * NX]; static uint8_t G[NZ * NX]; rows(); if (v > 0 && v < 90 && dt > 0 && dt < 2) c->way += v * dt;
  top(Y, w, h, st, f, cam, c->pitch, c->yaw, roll, R); surface(D, w, h, st, f, cam, c->pitch, c->yaw, roll, G, E);
  for (int i = 0; i < NZ * NX; i++) { R[i] = fminf(R[i], 1); M[i] = R[i] + .6f * E[i]; }
  widen(M, P);
  int had = c->on || c->wn > 2; float ht = c->on ? c->th : c->wth, hk = c->on ? c->k : c->wk;
  // wide lines forgive a lot, so several answers look alike: keep the best few that differ, and let the thin lines decide
  enum { NC = 7 }; float cs[NC] = { 0 }, ct[NC], ck[NC]; int nc = 0;
  for (int a = -10; a <= 10; a++) for (int b = -8; b <= 8; b++) { float th = a * .02f, k = b * .004f;
    float s = upright(P, G, th, k) * (1 - fminf(.5f, fabsf(th) * .8f + fabsf(k) * 9)); if (had) s *= 1 - fminf(.35f, fabsf(th - ht) * 1.2f + fabsf(k - hk) * 14);
    int at = -1; for (int i = 0; i < nc && at < 0; i++) if (fabsf(ct[i] - th) < .03f && fabsf(ck[i] - k) < .005f) at = i;
    if (at >= 0) { if (s > cs[at]) { cs[at] = s; ct[at] = th; ck[at] = k; } continue; }
    if (nc < NC) at = nc++; else { at = 0; for (int i = 1; i < NC; i++) if (cs[i] < cs[at]) at = i; if (s <= cs[at]) continue; }
    cs[at] = s; ct[at] = th; ck[at] = k; }
  if (had && nc < NC) { ct[nc] = ht; ck[nc++] = hk; } else if (had) { int at = 0; for (int i = 1; i < NC; i++) if (cs[i] < cs[at]) at = i; ct[at] = ht; ck[at] = hk; }
  float q = -1, ft = 0, fk = 0;
#define TRY(T, K, PR) { float th = T, k = K, s = upright(M, G, th, k) * (1 - fminf(.5f, fabsf(th) * .5f + fabsf(k) * 6)); if (had) s *= 1 - fminf(.3f, fabsf(th - ht) * PR + fabsf(k - hk) * 9 * PR); if (s > q) { q = s; ft = th; fk = k; } }
  for (int i = 0; i < nc; i++) for (int a = -2; a <= 2; a++) for (int b = -2; b <= 2; b++) TRY(ct[i] + a * .008f, ck[i] + b * .0012f, .8f)
  { float bt = ft, bk = fk; for (int a = -2; a <= 2; a++) for (int b = -2; b <= 2; b++) TRY(bt + a * .003f, bk + b * .0004f, .8f) }
#undef TRY
  Brd b[32]; int n = borders(R, E, G, ft, fk, b, 32);
  // the pair that holds the car: together the strongest, about a lane wide, nothing between
  float near = c->on ? .12f : .5f, bs = .0f; int L = -1, Q = -1, kind = 0;
  for (int i = 0; i < n; i++) { if (b[i].x > -near || b[i].x < -8.6f) continue;
    for (int j = i + 1; j < n; j++) { float wd = b[j].x - b[i].x; if (b[j].x < near || b[j].x > 5 || wd < 2.35f || wd > 10.5f) continue;
      float mid = 0; for (int t = i + 1; t < j; t++) if (b[t].x - b[i].x > .6f && b[j].x - b[t].x > .6f) mid = fmaxf(mid, b[t].line);
      int drawn = b[i].edge < .12f && b[i].line > .3f, lane = wd < (v > 19 ? 5.6f : drawn ? 5.2f : 4.9f); int strip = 0; if (b[i].edge > .12f && b[j].edge < .1f && wd > 4.3f && v < 19) for (int t = j + 1; t < n; t++) if (b[t].edge > .2f && b[t].x - b[j].x > 1 && b[t].x - b[j].x < 2.3f) strip = 1; /* the line of a cycle strip */
      if (strip) lane = 0; if (!lane && (drawn || v > 24)) continue; /* two halves only where the left border is the other side of the street */ float s = fminf(b[i].h, 1.1f) + fminf(b[j].h, 1.1f) - mid * 1.1f - (lane ? fabsf(wd - 3.4f) * .18f : .15f + fabsf(wd - 6.5f) * .05f);
      if (c->on && lane) s += .25f - fminf(.5f, .25f * (fabsf(b[i].x - c->l) + fabsf(b[j].x - c->r))); if (!c->on && c->wn > 2 && c->wm == 1 && !lane) s += .2f;
      float pv = paved(G, ft, fk, b[i].x, b[j].x); if (pv < .55f) continue; s -= (1 - pv) * .8f;
      if (s > bs) { bs = s; L = i; Q = j; kind = lane ? 1 : 2; } } }
  float ev = L >= 0 ? fminf(b[L].h, b[Q].h) : 0; if (ev < (had ? .2f : .22f) || L >= 0 && b[L].h + b[Q].h < (had ? .5f : .7f)) kind = 0;
  if (!kind) { L = Q = -1; // one line on my left and nothing certain on my right
    for (int i = 0; i < n; i++) if (b[i].x < -.8f && b[i].x > -2.9f && b[i].line > .5f && (L < 0 || b[i].line > b[L].line)) { L = i; kind = 3; } }
  float xl = L >= 0 ? b[L].x : 0, xr = kind && kind < 3 ? b[Q].x : xl + 3.25f;
  if (kind == 3) for (int i = 0; i < n; i++) if (b[i].x > .8f && b[i].h > .3f && b[i].x - xl > 2.4f && b[i].x < xr) xr = b[i].x;
  // a car hides one border for a moment: the other one still tells where the lane is
  float keep = fabsf(fk) > .008f ? 10 : 3; // in a tight bend one border lies outside the picture for as long as the bend lasts
  if (kind == 3 && c->on && fabsf(xl - c->l) < .5f && xr - xl > 3.2f && c->sn * dt < keep) { kind = 1; xr = xl + c->r - c->l; ev = .25f; bs = .45f; c->sn++; }
  else if (!kind && (c->on || (c->wn > 5 && c->wm == 1)) && c->sn * dt < keep) { float pl = c->on ? c->l : c->wl, pr = c->on ? c->r : c->wr; int a = -1, e = -1;
    for (int i = 0; i < n; i++) { if (b[i].h < .25f) continue; if (fabsf(b[i].x - pl) < .5f && (a < 0 || b[i].h > b[a].h)) a = i; if (fabsf(b[i].x - pr) < .5f && (e < 0 || b[i].h > b[e].h)) e = i; }
    if (e >= 0 || a >= 0) { kind = c->on ? 1 : 2; xr = e >= 0 ? b[e].x : b[a].x + pr - pl; xl = e >= 0 ? b[e].x - (pr - pl) : b[a].x; ev = .25f; bs = .45f; c->sn++; } }
  // the end of the road surface at the side of an oncoming car is no kerb: the street stays as wide as it was
  else if (kind && kind < 3 && Q >= 0 && !c->on && c->wn > 5 && c->wm == 1 && c->sn * dt < 3 && b[L].line < .16f && xl - c->wl > .45f && fabsf(xr - c->wr) < .5f) { kind = 2; xl = xr - (c->wr - c->wl); c->sn++; }
  else if (kind) c->sn = 0;
#ifdef FSD
  printf("th %.3f k %.4f up %.2f kind %d:", ft, fk, q, kind); for (int i = 0; i < n; i++) printf(" %.1f(%.2f %.2f)%s", b[i].x, b[i].line, b[i].edge, i == L || i == Q ? "*" : ""); printf("\n");
#endif
  if (kind == 1) {
    float nl = xl, nr = xr, wd = nr - nl; int jump = !c->on || fabsf(nl + nr - c->l - c->r) > 1.2f; float a = jump ? 1 : fminf(1, dt * 6);
    c->l += (nl - c->l) * a; c->r += (nr - c->r) * a; c->th += (ft - c->th) * a; c->k += (fk - c->k) * (jump ? 1 : fminf(1, a * .7f));
    c->hl = jump ? 1 : c->hl + 1; c->on = 1; c->lost = 0; c->conf += (fminf(1, .35f + (bs - .3f) * .6f) * fminf(1, c->hl * .34f) - c->conf) * fminf(1, dt * 6);
    int q1 = 0, q2 = 0; for (int s = 0; s < 2; s++) for (int j = 1; j <= 3; j++) { float m = 0, x = s ? nr + j * wd : nl - j * wd; for (int t = 0; t < n; t++) if (fabsf(b[t].x - x) < .6f) m = fmaxf(m, b[t].h); if (m < .2f && !(m > .13f && paved(G, ft, fk, s ? x - wd : x, s ? x : x + wd) > .6f)) break; if (s) q2 = j; else q1 = j; }
    float g = jump ? 1 : fminf(1, dt * .7f); c->nl += (q1 - c->nl) * g; c->nr += (q2 - c->nr) * g; c->wq = 0; c->wm = 0; c->wn = 0;
  } else {
    if (c->on) { c->conf *= fmaxf(0, 1 - dt * 2); if (++c->lost > (int)(1.2f / fmaxf(dt, .02f)) || kind == 2 && c->lost * dt > .5f) { c->on = 0; c->conf = 0; } }
    if (kind >= 2) { int m = kind - 1; float l = xl, r = xr;
      if (c->wm != m || fabsf(l - c->wl) > .9f || m == 1 && fabsf(r - c->wr) > .9f) { if (c->wn > 3 && c->wq > .3f) { c->wq *= fmaxf(0, 1 - dt * 3); } else { c->wm = m; c->wl = l; c->wr = r; c->wth = ft; c->wk = fk; c->wn = 1; c->wq = .1f; } }
      else { float a = fminf(1, dt * 4); c->wn++; c->wl += (l - c->wl) * a; c->wr += (r - c->wr) * a; c->wth += (ft - c->wth) * a; c->wk += (fk - c->wk) * a; c->wq += (fminf(1, .4f + ev * .6f) - c->wq) * fminf(1, dt * 2.5f); }
    } else { c->wq *= fmaxf(0, 1 - dt * 2.2f); if (c->wq < .12f) { c->wq = 0; c->wm = 0; c->wn = 0; } } }
  o->pitch = c->pitch; o->yaw = c->yaw; o->on = c->on; o->l = c->l; o->r = c->r; o->th = c->th; o->k = c->k; o->conf = c->conf; o->nl = c->nl; o->nr = c->nr;
  o->wm = c->wn > 3 && c->wq > .3f && (!c->on || c->conf < .35f) ? c->wm : 0; o->wl = c->wl; o->wr = c->wr; o->wth = c->wth; o->wk = c->wk; o->wq = c->wq;
}

// ---- which lamp is lit
static int lamp(const FSDet *d, const uint8_t *Y, int ys, const uint8_t *UV, int us, int w, int h) {
  int x0 = (int)(d->x - d->w * .4f), x1 = (int)(d->x + d->w * .4f), y0 = (int)(d->y - d->h / 2), y1 = (int)(d->y + d->h / 2);
  if (d->h < 14 || x0 < 0 || y0 < 0 || x1 >= w || y1 >= h || d->h < d->w * 1.3f) return 0;
  float s[4] = { 0 }; int n = 0;
  for (int y = y0; y <= y1; y++) for (int x = x0; x <= x1; x++) {
    int l = Y[y * ys + x], u = UV[(y / 2) * us + (x / 2) * 2] - 128, v = UV[(y / 2) * us + (x / 2) * 2 + 1] - 128; n++;
    if (l < 70) continue;
    float third = (y - y0) / (float)(y1 - y0 + 1);
    if (v > 28 && u < 12 && third < .5f) { if (u < -28 && l > 120 && third > .28f) s[2] += l; else s[1] += l; }
    else if (v > 4 && u < -30 && third > .25f && third < .75f) s[2] += l;
    else if (v < -14 && third > .5f) s[3] += l;
  }
  int b = 0; float q = n * 3.f; for (int i = 1; i < 4; i++) if (s[i] > q) { q = s[i]; b = i; }
  return b;
}

// ---- turn signals, hazard lights and blue lamps: something of the right colour that goes on and off at the right speed
static void lamps(const FSDet *d, const uint8_t *Y, int ys, const uint8_t *UV, int us, int w, int h, float *o) {
  o[0] = o[1] = o[2] = 0; int x0 = (int)(d->x - d->w / 2), x1 = (int)(d->x + d->w / 2), y0 = (int)(d->y - d->h / 2), y1 = (int)(d->y + d->h / 2), st = d->w > 160 ? 2 : 1, n = 0, nb = 0;
  if (x0 < 0) x0 = 0; if (x1 >= w) x1 = w - 1; if (y0 < 0) y0 = 0; if (y1 >= h) y1 = h - 1;
  for (int y = y0; y <= y1; y += st) for (int x = x0; x <= x1; x += st) {
    float px = (x - x0) / (float)(x1 - x0 + 1), py = (y - y0) / (float)(y1 - y0 + 1); int side = px < .27f ? 0 : px > .73f ? 1 : -1;
    int l = Y[y * ys + x], u = UV[(y / 2) * us + (x / 2) * 2] - 128, v = UV[(y / 2) * us + (x / 2) * 2 + 1] - 128;
    if (py < .4f) { nb++; if (u > 34 && v < 6 && l > 70) o[2] += 1; }
    if (side >= 0 && py > .25f && py < .9f) { n++; if (l > 105 && u < -22 && v > 10 && v < 95 && l + v > 135) o[side] += 1; }
  }
  if (n) { o[0] /= n * .5f; o[1] /= n * .5f; } if (nb) o[2] /= nb;
}
static int beats(const Trk *q, int k, float min, float lo, float hi, float *phase) {
  int n = q->na < NB ? q->na : NB; if (n < 9) return 0;
  float v[NB], t[NB], mx = 0, mn = 1e9f; for (int i = 0; i < n; i++) { int j = (q->na - n + i) % NB; v[i] = q->a[k][j]; t[i] = q->at[j]; if (v[i] > mx) mx = v[i]; if (v[i] < mn) mn = v[i]; }
  if (mx - mn < min || mn > mx * .55f) return 0;
  float up = mn + (mx - mn) * .6f, dn = mn + (mx - mn) * .35f, last = -1, g0 = 1e9f, g1 = 0; int on = v[0] > up, c = 0, bad = 0; *phase = on ? 1 : 0;
  for (int i = 1; i < n; i++) { if (!on && v[i] > up) { on = 1; if (last >= 0) { float g = t[i] - last; if (g < lo || g > hi) bad++; else { c++; if (g < g0) g0 = g; if (g > g1) g1 = g; } } last = t[i]; } else if (on && v[i] < dn) on = 0; }
  *phase = on; return c >= 2 && bad == 0 && g1 < g0 * 1.55f && t[n - 1] - last < hi * 1.3f;
}
static void blinks(Trk *q, const FSDet *d, const uint8_t *Y, int ys, const uint8_t *UV, int us, int w, int h, double t) {
  if (d->w < 42 || d->h < 26) { q->na = 0; q->o.blink = 0; return; }
  if (t - q->tb < .07) return; if (t - q->tb > .5) q->na = 0; q->tb = t;
  float o[3]; lamps(d, Y, ys, UV, us, w, h, o); int j = q->na % NB; for (int k = 0; k < 3; k++) q->a[k][j] = o[k]; q->at[j] = (float)(t - q->t0); q->na++;
  if (q->na > 4 * NB) q->na -= 2 * NB;
  float pl, pr, pb; int l = beats(q, 0, .022f, .45f, 1.15f, &pl), r = beats(q, 1, .022f, .45f, 1.15f, &pr), b = beats(q, 2, .02f, .14f, .75f, &pb);
  q->o.blink = b ? 4 : l && r ? 3 : l ? 1 : r ? 2 : 0;
}
void fs_read(FSCtx *c, int id, int st, float ps, int dir, float pd, double t) {
  for (int j = 0; j < c->nt; j++) { Trk *q = &c->t[j]; if (q->o.id != id) continue;
    if (t - q->tr > 1.2) { memset(q->lv, 0, sizeof q->lv); } q->tr = t;
    int l = ps < .7f ? 0 : st == 1 || st == 2 ? 1 : st == 3 ? 2 : st == 4 ? 3 : 0; q->fig = q->fig * .85f + ((st == 5 || st == 6) && ps > .7f ? 1 : 0); q->no = st == 7 && ps > .6f ? fminf(6, q->no + 1) : st >= 1 && st <= 4 && ps > .7f ? q->no * .3f : q->no * .8f;
    if (st == 2 && ps > .7f) dir = 0, pd = 0;
    for (int e = 1; e < 4; e++) q->lv[e] = q->lv[e] * 2 / 3 + (e == l ? 40 : 0);
    int m = 0; for (int e = 1; e < 4; e++) if (q->lv[e] > 64 && q->lv[e] > q->lv[m]) m = e; if (q->fig > 2) m = 0;
    if (m && q->o.light && m != q->o.light) memset(q->ds, 0, sizeof q->ds); // another lamp is lit now: read its arrow anew
    q->o.light = m;
    if (l) { for (int e = 0; e < 4; e++) q->ds[e] = q->ds[e] * .9f + (e == dir && pd > .75f ? pd : 0); }
    int b = 0; for (int e = 1; e < 4; e++) if (q->ds[e] > q->ds[b]) b = e; float sum = q->ds[0] + q->ds[1] + q->ds[2] + q->ds[3];
    q->o.arrow = q->fig > 2 ? 5 : q->ds[b] > 1.6f && q->ds[b] > .7f * sum ? (b ? b : 4) : 0; return; }
}
float fs_above(const FSLane *l, int which, const uint8_t *Y, int ys, int w, int h, float f, float cam, float roll, float z0, int rows, uint8_t *out) {
  float cp = cosf(l->pitch), sp = sinf(l->pitch), cr = cosf(roll), sr = sinf(roll), wd = l->r - l->l; int in = 0;
  for (int j = 0; j < rows; j++) {
    float z = z0 + (rows - j - .5f) * .1f, xm = (l->l + l->r) / 2 + which * wd + l->th * z + l->k * z * z / 2 - l->yaw * z, zc = z * cp - cam * sp, yc = f * (cam * cp + z * sp) / zc;
    for (int i = 0; i < 80; i++) {
      float x = f * (xm + (i - 39.5f) * .05f) / zc, a = w / 2.f + x * cr - yc * sr, b = h / 2.f + x * sr + yc * cr; int xi = (int)floorf(a), yi = (int)floorf(b);
      if (xi < 0 || yi < 0 || xi >= w - 1 || yi >= h - 1) { out[j * 80 + i] = 0; continue; }
      float u = a - xi, v = b - yi; const uint8_t *p = Y + yi * ys + xi; out[j * 80 + i] = (uint8_t)((p[0] * (1 - u) + p[1] * u) * (1 - v) + (p[ys] * (1 - u) + p[ys + 1] * u) * v); in++;
    }
  }
  return in / (float)(rows * 80);
}
void fs_even(const uint8_t *in, float *out) {
  int H[256] = { 0 }; double s = 0, q = 0; for (int i = 0; i < 6400; i++) { H[in[i]]++; s += in[i]; q += in[i] * (double)in[i]; }
  int m = 0, c = 0; while (c + H[m] < 3200) c += H[m++]; float mean = (float)(s / 6400), sd = sqrtf(fmaxf(0, (float)(q / 6400 - mean * mean))), g = 1 / (sd * 1.2f + 7);
  for (int i = 0; i < 6400; i++) { float v = (in[i] - m) * g; out[i] = v < -3 ? -3 : v > 4 ? 4 : v; }
}

int fs_track(FSCtx *c, const FSDet *d, int n, const uint8_t *Y, int ys, const uint8_t *UV, int us, int w, int h, float f, float cam, float roll, double t, FSObj *out, int max) {
  static const float RW[10] = { .5f, .6f, 1.8f, .8f, 2.55f, 2.5f, .3f, .7f, 2.6f, .6f }, RH[10] = { 1.7f, 1.12f, 1.5f, 1.6f, 3.1f, 3.3f, .9f, .7f, 3.5f, 1.0f };
  char used[256] = { 0 }; if (n > 256) n = 256;
  float cr = cosf(roll), sr = sinf(roll);
  for (int i = 0; i < c->nt; i++) c->t[i].miss++;
  for (int pass = 0; pass < n; pass++) { // best overlaps first is close enough: detections come sorted by score
    int i = pass; if (used[i]) continue;
    int bj = -1; float bs = .18f;
    for (int j = 0; j < c->nt; j++) { Trk *q = &c->t[j]; if (!q->miss) continue; int veh = veh_(d[i].k) && veh_(q->o.k); if (!(veh || q->o.k == d[i].k)) continue;
      FSDet b = { q->o.bx, q->o.by, q->o.bw, q->o.bh, 0, 0 }; float s = iou(&d[i], &b);
      if (s < .18f && d[i].w < 60) { float e = hypotf(d[i].x - b.x, d[i].y - b.y) / (d[i].w + d[i].h); if (e < .5f) s = .2f + .1f * (.5f - e); }
      if (s > bs) { bs = s; bj = j; } }
    float u = d[i].x - w / 2.f, vb = d[i].y + d[i].h / 2 - h / 2.f, u2 = u * cr + vb * sr, v2 = -u * sr + vb * cr;
    float below = tanf(atanf(v2 / f) - c->pitch), iz, ih = d[i].h / (f * RH[d[i].k]);
    int cut = d[i].y + d[i].h / 2 > h - 6 || fabsf(u) + d[i].w / 2 > w / 2.f - 6;
    if (air_(d[i].k)) iz = ih; else { iz = below / cam; if (iz < 1 / 150.f) iz = ih; else if (d[i].k <= 3 && !cut) iz = .6f * iz + .4f * ih; }
    if (iz < 1 / 160.f) iz = 1 / 160.f; if (iz > .5f) iz = .5f;
    Trk *q;
    if (bj < 0) { if (c->nt >= NT) continue; q = &c->t[c->nt++]; memset(q, 0, sizeof *q); q->o.id = c->next++; q->o.k = d[i].k; q->iz = iz; q->t0 = t; q->o.z = 1 / iz; q->o.w = RW[d[i].k]; q->o.x = 1e9f; }
    else q = &c->t[bj];
    float dt = (float)fmin(.5, fmax(.01, q->o.age ? t - q->t : .1)), a = q->o.age ? fminf(1, dt * 5) : 1;
    q->iz += (iz - q->iz) * a; float z = 1 / q->iz, vz = (z - q->o.z) / dt; if (q->o.age > 2) q->o.vz += (fmaxf(-45, fminf(45, vz)) - q->o.vz) * fminf(1, dt * 1.6f);
    q->o.z = z; float x = (u2 / f + c->yaw) * z; q->o.x = q->o.x > 1e8f ? x : q->o.x + (x - q->o.x) * fminf(1, a * 1.3f);
    q->o.h = air_(q->o.k) || q->o.k == 8 ? RH[q->o.k] : q->o.k == 4 || q->o.k == 5 ? fmaxf(2.2f, fminf(4, d[i].h * z / f)) : RH[q->o.k];
    if (q->o.k != d[i].k && d[i].p > q->o.p) { q->o.k = d[i].k; q->o.w = RW[d[i].k]; }
    q->o.p = d[i].p; q->o.bx = d[i].x; q->o.by = d[i].y; q->o.bw = d[i].w; q->o.bh = d[i].h; q->miss = 0; q->t = t; q->o.age++;
    if (veh_(d[i].k)) blinks(q, &d[i], Y, ys, UV, us, w, h, t);
    if (d[i].k == 6) { // a real light grows and moves outwards as the car comes nearer; the sun's reflection in the lens keeps its place and its size
      if (q->o.age == 1) { q->gx = u2; q->gy = v2; q->gh = d[i].h; q->gw = c->way; q->ghost = 0; }
      float go = c->way - q->gw, z0 = fminf(90, f * RH[6] / fmaxf(4, q->gh));
      if (go > fmaxf(9, z0 * .4f)) { float want = z0 / fmaxf(3, z0 - go) - 1, far = hypotf(q->gx + c->yaw * f, q->gy - f * tanf(c->pitch));
        q->ghost = d[i].h / q->gh - 1 < want * .25f && hypotf(u2 - q->gx, v2 - q->gy) < fmaxf(far, f * .015f) * want * .25f;
        q->gx = u2; q->gy = v2; q->gh = d[i].h; q->gw = c->way; } }
    if (d[i].k == 6 && t - q->tr > .8) { int l = lamp(&d[i], Y, ys, UV, us, w, h); for (int e = 1; e < 4; e++) q->lv[e] = q->lv[e] * 3 / 4 + (e == l ? 40 : 0); int m = 0; for (int e = 1; e < 4; e++) if (q->lv[e] > 75 && q->lv[e] > q->lv[m]) m = e; q->o.light = m; }
  }
  int m = 0, r = 0;
  for (int j = 0; j < c->nt; j++) { Trk *q = &c->t[j]; if (t - q->t > .6 || (q->o.age < 2 && q->miss > 1)) continue; c->t[m++] = *q; if (q->o.age >= 2 && r < max && !(q->o.k == 6 && (q->no > 1.5f || q->ghost))) out[r++] = q->o; }
  c->nt = m; return r;
}

int fs_lamp(const FSDet *d, const uint8_t *Y, int ys, const uint8_t *UV, int us, int w, int h) { return lamp(d, Y, ys, UV, us, w, h); }

int fs_decode2(const float *o, int n, int nw, int nh, float ox, float oy, float ow, float oh, float min, FSDet *d, int max) {
  FSDet c[600]; int m = 0, i = 0;
  for (int st = 8; st <= 32; st *= 2)
    for (int gy = 0; gy < nh / st; gy++)
      for (int gx = 0; gx < nw / st; gx++, i++) {
        if (i >= n || m >= 600) continue;
        int k = o[5 * n + i] > o[4 * n + i]; float p = o[(4 + k) * n + i];
        if (p < min) continue;
        FSDet q = { ox + (o[i] + gx) * st / nw * ow, oy + (o[n + i] + gy) * st / nh * oh, expf(fminf(o[2 * n + i], 8)) * st / nw * ow, expf(fminf(o[3 * n + i], 8)) * st / nh * oh, p, k ? 6 : 0 };
        c[m++] = q;
      }
  qsort(c, m, sizeof *c, bydet);
  int r = 0;
  for (int a = 0; a < m && r < max; a++) { int ok = 1; for (int b = 0; b < r && ok; b++) if (iou(&c[a], &d[b]) > .4f) ok = 0; if (ok) d[r++] = c[a]; }
  return r;
}

/// Adds what a closer look at the part x0..x1 of the picture found. Things cut by the edge of that part are left out.
int fs_join(FSDet *d, int n, const FSDet *a, int m, float x0, float x1, float w, int max) {
  for (int i = 0; i < m; i++) {
    FSDet q = a[i]; if (q.p < .4f || (x0 > 2 && q.x - q.w / 2 < x0 + 4) || (x1 < w - 2 && q.x + q.w / 2 > x1 - 4)) continue;
    int at = -1;
    for (int j = 0; j < n && at < 0; j++) {
      if (!(d[j].k == q.k || (veh_(d[j].k) && veh_(q.k)))) continue;
      float x = fminf(q.x + q.w / 2, d[j].x + d[j].w / 2) - fmaxf(q.x - q.w / 2, d[j].x - d[j].w / 2), y = fminf(q.y + q.h / 2, d[j].y + d[j].h / 2) - fmaxf(q.y - q.h / 2, d[j].y - d[j].h / 2);
      if (x > 0 && y > 0 && x * y > .6f * fminf(q.w * q.h, d[j].w * d[j].h)) at = j;
    }
    if (at >= 0) { float r = q.w * q.h / (d[at].w * d[at].h); if (q.p > d[at].p && r > .6f && r < 1.7f) d[at] = q; }
    else if (n < max) d[n++] = q;
  }
  return n;
}
/// A new picture that has nothing to do with the last one: forget the things, keep the angle of the phone.
void fs_forget(FSCtx *c) { c->nt = 0; }

static int up_(const void *a, const void *b) { float d = *(const float *)a - *(const float *)b; return d > 0 ? 1 : d < 0 ? -1 : 0; }
/// The tilt of the camera from one still picture: people and cars have known heights, so each of them says where the horizon is.
/// Gives how many things spoke, and the tilt in *pitch.
int fs_level(const FSDet *d, int n, int h, float f, float cam, float *pitch) {
  float y[100]; int m = 0;
  for (int i = 0; i < n && m < 100; i++) {
    float H = d[i].k == 0 ? 1.7f : d[i].k == 2 ? 1.5f : 0, b = d[i].y + d[i].h / 2;
    if (!H || d[i].h < 22 || d[i].p < .5f || b > h - 5 || (d[i].k == 0 && d[i].h < d[i].w * 1.6f) || (d[i].k == 2 && d[i].w > d[i].h * 2.4f)) continue;
    y[m++] = b - cam / H * d[i].h;
  }
  if (!m) return 0;
  qsort(y, m, sizeof *y, up_);
  float mid = m & 1 ? y[m / 2] : (y[m / 2 - 1] + y[m / 2]) / 2;
  *pitch = atanf((mid - h / 2.f) / f);
  return m;
}

/// How high the camera is above the road: cars seen from behind are about 1.82 m wide, that gives their distance, and the angle down to their wheels gives the height.
int fs_high(const FSDet *d, int n, int w, int h, float f, float pitch, float *out, int max) {
  int m = 0;
  for (int i = 0; i < n && m < max; i++) {
    float a = d[i].w / d[i].h, b = d[i].y + d[i].h / 2;
    if (d[i].k != 2 || d[i].p < .6f || d[i].w < w * .035f || a < 1.0f || a > 1.42f || b > h - 6 || fabsf(d[i].x - w / 2.f) > w * .16f) continue;
    float dn = atanf((b - h / 2.f) / f) - pitch, v = f * 1.82f / d[i].w * tanf(dn); if (v > .7f && v < 2.8f) out[m++] = v;
  }
  return m;
}
/// The highest row of the road in `cols` strips of the mask, seen from the bottom upwards; 1 where there is no road. Shares of the picture height.
void fs_road(const float *p, int nw, int nh, float y0, float yh, int cols, float *top) {
  for (int c = 0; c < cols; c++) {
    int a = c * nw / cols, b = (c + 1) * nw / cols, t = nh, miss = 0, seen = 0;
    for (int y = nh - 1; y >= 0; y--) { int n = 0; for (int x = a; x < b; x++) n += p[y * nw + x] > .5f; if (n * 2 > b - a) { t = y; seen++; miss = 0; } else if (seen && ++miss > 5) break; }
    top[c] = seen > 3 ? y0 + yh * t / nh : 1;
  }
}

/* the colour of a vehicle, from its body between window and bumper. 0xRRGGBB, or -1 when it is too small or too dark to say */
int fs_tint(const FSDet *d, const uint8_t *Y, int ys, const uint8_t *UV, int us, int w, int h) {
  if (d->h < 26 || d->w < 26) return -1; int H[256] = { 0 }, n = 0;
  int x0 = (int)(d->x - d->w * .33f), x1 = (int)(d->x + d->w * .33f), y0 = (int)(d->y + d->h * (d->k == 5 || d->k == 4 || d->k == 8 ? -.30f : .00f)), y1 = (int)(d->y + d->h * (d->k == 5 || d->k == 4 || d->k == 8 ? .10f : .22f));
  if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0; if (x1 > w) x1 = w; if (y1 > h) y1 = h; int st = (x1 - x0) / 40 + 1;
  for (int y = y0; y < y1; y += st) for (int x = x0; x < x1; x += st) { H[Y[y * ys + x]]++; n++; }
  if (n < 40) return -1; int a = 0, c = 0; while (c + H[a] < n * .35f) c += H[a++]; int b = a; while (c + H[b] < n * .75f) c += H[b++];
  double sy = 0, su = 0, sv = 0; int m = 0; for (int y = y0; y < y1; y += st) for (int x = x0; x < x1; x += st) { int q = Y[y * ys + x]; if (q < a || q > b) continue; const uint8_t *p = UV + (y / 2) * us + (x / 2) * 2; sy += q; su += p[0]; sv += p[1]; m++; }
  if (!m) return -1; float L = sy / m, U = su / m - 128, V = sv / m - 128; if (L < 22) return -1;
  float R = L + 1.402f * V, G = L - .344f * U - .714f * V, B = L + 1.772f * U; int o = 0; float q[3] = { R, G, B }; for (int i = 0; i < 3; i++) { float e = q[i] < 0 ? 0 : q[i] > 255 ? 255 : q[i]; o = o << 8 | (int)e; } return o; }

/* the two lines of my own lane: how much of the way is painted (solid near 1, broken near .4) and how yellow the paint is. out: left painted, left yellow, right painted, right yellow; -1 where nothing can be said */
void fs_lines(const FSLane *l, const uint8_t *Y, int ys, const uint8_t *UV, int us, int w, int h, float f, float cam, float roll, float *out) {
  float cp = cosf(l->pitch), sp = sinf(l->pitch), cr = cosf(roll), sr = sinf(roll);
  for (int s = 0; s < 2; s++) { int n = 0, hit = 0; float yel = 0; out[s * 2] = out[s * 2 + 1] = -1;
    for (float z = 7; z < 27; z += .25f) { float xm = (s ? l->r : l->l) + l->th * z + l->k * z * z / 2 - l->yaw * z, zc = z * cp - cam * sp, yc = f * (cam * cp + z * sp) / zc, best = 0, side = 0; int bx = 0, by = 0, c = 0;
      for (int i = -16; i <= 16; i++) { float x = f * (xm + i * .04f) / zc; int xi = (int)(w / 2.f + x * cr - yc * sr), yi = (int)(h / 2.f + x * sr + yc * cr); if (xi < 1 || yi < 0 || xi >= w - 1 || yi >= h) continue; float q = Y[yi * ys + xi]; c++; side += q; if (q > best) { best = q; bx = xi; by = yi; } }
      if (c < 24) continue; n++; side /= c; if (best < side + 14 + side * .10f) continue; hit++; const uint8_t *p = UV + (by / 2) * us + (bx / 2) * 2; yel += fmaxf(0, fminf(1, (120 - p[0]) / 14.f)) * fmaxf(0, fminf(1, (p[1] - 122) / 8.f)); }
    if (n > 45) { out[s * 2] = hit / (float)n; out[s * 2 + 1] = hit > 8 ? yel / hit : -1; } } }

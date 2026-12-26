#include "ego.h"
#include <stdlib.h>
#include <string.h>
#include <math.h>
#define SW 480
#define SH 860
#define NP 260
#define BAG 3600
struct FSEgo { uint8_t *a, *b, *a2, *b2, *a4, *b4; int w, h, have; double t; float (*bag)[5]; int fill, at, n, since; float ax, ay, spread, F; unsigned rnd; float dv[32][2]; int nd, moved; };
FSEgo *fs_ego_new(void) { FSEgo *e = calloc(1, sizeof *e); uint8_t **p[6] = {&e->a, &e->b, &e->a2, &e->b2, &e->a4, &e->b4}; for (int i = 0; i < 6; i++) *p[i] = malloc(SW * SH); e->bag = malloc(BAG * sizeof *e->bag); e->rnd = 7; return e; }
void fs_ego_free(FSEgo *e) { if (!e) return; free(e->a); free(e->b); free(e->a2); free(e->b2); free(e->a4); free(e->b4); free(e->bag); free(e); }
static int cf_(const void *a, const void *b) { float d = *(const float *)a - *(const float *)b; return d > 0 ? 1 : d < 0 ? -1 : 0; }
static float mid_(const float (*v)[2], int n, int k) { float q[32]; for (int i = 0; i < n; i++) q[i] = v[i][k]; qsort(q, n, sizeof *q, cf_); return q[n / 2]; }
int fs_ego_moved(FSEgo *e) { return e->moved; }
static void half(const uint8_t *s, uint8_t *d, int w, int h) { for (int y = 0; y < h / 2; y++) for (int x = 0; x < w / 2; x++) { const uint8_t *p = s + 2 * y * w + 2 * x; d[y * (w / 2) + x] = (p[0] + p[1] + p[w] + p[w + 1] + 2) >> 2; } }
static inline float bi(const uint8_t *I, int w, float x, float y) { int i = (int)x, j = (int)y; float a = x - i, b = y - j; const uint8_t *p = I + j * w + i; return (p[0] * (1 - a) + p[1] * a) * (1 - b) + (p[w] * (1 - a) + p[w + 1] * a) * b; }
/* one step of the search in one size; returns the leftover difference, or -1 */
static float lk(const uint8_t *A, const uint8_t *B, int w, int h, float x, float y, float *dx, float *dy) {
  enum { R = 6, N = (2 * R + 1) * (2 * R + 1) }; float T[N], gx[N], gy[N]; double xx = 0, xy = 0, yy = 0;
  if (x < R + 2 || y < R + 2 || x > w - R - 3 || y > h - R - 3) return -1;
  for (int j = -R, k = 0; j <= R; j++) for (int i = -R; i <= R; i++, k++) { float X = x + i, Y = y + j; T[k] = bi(A, w, X, Y); gx[k] = (bi(A, w, X + 1, Y) - bi(A, w, X - 1, Y)) * .5f; gy[k] = (bi(A, w, X, Y + 1) - bi(A, w, X, Y - 1)) * .5f; xx += gx[k] * gx[k]; xy += gx[k] * gy[k]; yy += gy[k] * gy[k]; }
  double det = xx * yy - xy * xy; if (det < 1e4 || xx + yy - sqrt((xx - yy) * (xx - yy) + 4 * xy * xy) < 2 * N * 1.2) return -1;
  float e = 0;
  for (int it = 0; it < 12; it++) {
    float X0 = x + *dx, Y0 = y + *dy; if (X0 < R + 2 || Y0 < R + 2 || X0 > w - R - 3 || Y0 > h - R - 3) return -1;
    double bx = 0, by = 0, m = 0; float D[N];
    for (int j = -R, k = 0; j <= R; j++) for (int i = -R; i <= R; i++, k++) { D[k] = T[k] - bi(B, w, X0 + i, Y0 + j); m += D[k]; }
    m /= N; e = 0; for (int k = 0; k < N; k++) { float d = D[k] - m; bx += d * gx[k]; by += d * gy[k]; e += fabsf(d); }
    float ux = (yy * bx - xy * by) / det, uy = (xx * by - xy * bx) / det; *dx += ux; *dy += uy; if (ux * ux + uy * uy < 4e-4f) break;
  }
  return e / N;
}
int fs_ego(FSEgo *e, const uint8_t *Y, int w, int h, int st, float f, float roll, float v, float rx, float ry, double t, FSAim *o) {
  int k = (int)ceilf((float)w / SW); if (k < 1) k = 1; int W = (w / k) & ~3, H = (h / k) & ~3, ok = 0; if (H > SH) H = SH; if (W * H > SW * SH) return 0;
  o->points = o->fit = 0;
  double dt = t - e->t; if (e->have && dt < .055) goto out;
  uint8_t *q = e->a; e->a = e->b; e->b = q; q = e->a2; e->a2 = e->b2; e->b2 = q; q = e->a4; e->a4 = e->b4; e->b4 = q;
  for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { int s = 0; const uint8_t *p = Y + y * k * st + x * k; for (int j = 0; j < k; j++) for (int i = 0; i < k; i++) s += p[j * st + i]; e->b[y * W + x] = s / (k * k); }
  half(e->b, e->b2, W, H); half(e->b2, e->b4, W / 2, H / 2);
  int had = e->have && e->w == W && e->h == H; e->have = 1; e->w = W; e->h = H; e->t = t;
  if (!had || dt > .25 || v < 6 || fabsf(rx) > .035f || fabsf(ry) > .05f) goto out;
  { float F = f / k, P[NP][5]; int n = 0; if (fabsf(F - e->F) > 1) { e->F = F; e->fill = e->at = e->n = e->nd = 0; } const int cw = 22; // the clearest corner in each little field, not on the own bonnet
    for (int cy = 10; cy + cw < H * .8f && n < NP; cy += cw) for (int cx = 10; cx + cw < W - 10 && n < NP; cx += cw) {
      int best = 0, bx = 0, by = 0; for (int y = cy; y < cy + cw; y += 2) for (int x = cx; x < cx + cw; x += 2) { const uint8_t *p = e->a + y * W + x; int gx = abs(p[2] - p[-2]), gy = abs(p[2 * W] - p[-2 * W]), g = (gx < gy ? gx : gy) * 3 + gx + gy; if (g > best) { best = g; bx = x; by = y; } }
      if (best < 60) continue; float dx = 0, dy = 0;
      if (lk(e->a4, e->b4, W / 4, H / 4, bx / 4.f, by / 4.f, &dx, &dy) < 0) dx = dy = 0; dx *= 2; dy *= 2;
      if (lk(e->a2, e->b2, W / 2, H / 2, bx / 2.f, by / 2.f, &dx, &dy) < 0) continue; dx *= 2; dy *= 2;
      float r = lk(e->a, e->b, W, H, bx, by, &dx, &dy); if (r < 0 || r > 9) continue;
      float X = bx - W * .5f, Yy = by - H * .5f; dx += rx * dt * F * (1 + X * X / F / F); dy -= ry * dt * F * (1 + Yy * Yy / F / F); // take the turning of the phone out
      float L = dx * dx + dy * dy; if (L < .5f || L > 3600) continue;
      P[n][0] = X + dx * .5f; P[n][1] = Yy + dy * .5f; float s = 1 / sqrtf(L); P[n][2] = dx * s; P[n][3] = dy * s; P[n][4] = L; n++; }
    o->points = n; if (n < 24) goto out;
    int bc = 0; float bx = 0, by = 0;
    for (int it = 0; it < 260; it++) {
      e->rnd = e->rnd * 1103515245u + 12345; int i = (e->rnd >> 8) % n; e->rnd = e->rnd * 1103515245u + 12345; int j = (e->rnd >> 8) % n; float d = P[i][2] * P[j][3] - P[i][3] * P[j][2]; if (fabsf(d) < .25f) continue;
      float u = ((P[j][0] - P[i][0]) * P[j][3] - (P[j][1] - P[i][1]) * P[j][2]) / d, x = P[i][0] + u * P[i][2], y = P[i][1] + u * P[i][3];
      if (fabsf(x) > F * .32f || fabsf(y) > F * .4f) continue;
      int c = 0; for (int q = 0; q < n; q++) { float ax = P[q][0] - x, ay = P[q][1] - y, l = sqrtf(ax * ax + ay * ay) + 1e-3f; if ((ax * P[q][2] + ay * P[q][3]) > l * .5f && fabsf(ax * P[q][3] - ay * P[q][2]) < 1.5f + l * .05f) c++; }
      if (c > bc) { bc = c; bx = x; by = y; } }
    o->fit = bc; if (bc < 18 || bc < n * .4f) goto out;
    // keep the good ones; the answer comes from thousands of points of many pictures
    for (int i = 0; i < n; i++) { float ax = P[i][0] - bx, ay = P[i][1] - by, l = sqrtf(ax * ax + ay * ay) + 1e-3f; if ((ax * P[i][2] + ay * P[i][3]) < l * .5f || fabsf(ax * P[i][3] - ay * P[i][2]) > 3 + l * .15f) continue; memcpy(e->bag[e->at], P[i], sizeof P[i]); e->at = (e->at + 1) % BAG; if (e->fill < BAG) e->fill++; }
    e->n++; ok = 1;
    // somebody turned the phone: for a while the pictures say something else than the answer. Then start again
    { int q = e->nd++ % 32, m = e->nd < 32 ? e->nd : 32; e->dv[q][0] = bx; e->dv[q][1] = by;
      if (e->n < 16) { e->ax = mid_(e->dv, m, 0); e->ay = mid_(e->dv, m, 1); }
      else if (e->n > 40 && m == 32) { float x = mid_(e->dv, 32, 0), y = mid_(e->dv, 32, 1); int c = 0; for (int i = 0; i < 32; i++) c += fabsf(e->dv[i][0] - x) < F * .05f && fabsf(e->dv[i][1] - y) < F * .05f;
        if (c >= 18 && (fabsf(x - e->ax) > F * .046f || fabsf(y - e->ay) > F * .037f)) { e->fill = e->at = 0; e->n = 8; e->ax = x; e->ay = y; e->moved++;
          int k = 0; for (int i = 0; i < 32; i++) if (hypotf(e->dv[i][0] - x, e->dv[i][1] - y) < F * .05f) { e->dv[k][0] = e->dv[i][0]; e->dv[k++][1] = e->dv[i][1]; } e->nd = k; } } }
    if (e->n >= 8 && e->n % 4 == 0) {
      float x = e->ax, y = e->ay; double a = 0, b = 0, c = 0, p = 0, q = 0, d = 0, rs = 0, ws = 0;
      for (int it = 0; it < 14; it++) { a = b = c = p = q = rs = ws = 0; float wide = it < 7 ? 5 - it * .6f : 1;
        for (int i = 0; i < e->fill; i++) { const float *B = e->bag[i]; float ax = B[0] - x, ay = B[1] - y, l2 = ax * ax + ay * ay + 25, l = sqrtf(l2), m = ax * B[3] - ay * B[2]; float g = B[4] / (l2 * .0016f + B[4]) , lim = (.05f + .7f / sqrtf(B[4])) * l * wide + 1; float s = m / lim; if (s > 1 || s < -1) continue; g *= (1 - s * s) * (1 - s * s) * B[4] / l2; float nx = B[3], ny = -B[2], z = B[0] * nx + B[1] * ny; a += g * nx * nx; b += g * nx * ny; c += g * ny * ny; p += g * nx * z; q += g * ny * z; rs += g * m * m; ws += g; }
        d = a * c - b * b; if (d < 1e-9) goto out; x = (c * p - b * q) / d; y = (a * q - b * p) / d; }
      if (fabsf(x) < F * .35f && fabsf(y) < F * .45f) { e->ax = x; e->ay = y; e->spread = sqrtf(rs / ws * c / d) / F; } } }
out:;
  { float cr = cosf(roll), sr = sinf(roll), u = e->ax * cr + e->ay * sr, z = -e->ax * sr + e->ay * cr, F = e->F > 1 ? e->F : 1; o->yaw = -atanf(u / F); o->pitch = atanf(z / F); o->spread = e->spread; } // level the picture
  o->n = e->n; return ok;
}

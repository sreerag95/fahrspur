#include "clear.h"
#include <stdlib.h>
#include <string.h>
#include <math.h>
#define GX 40
#define GY 24
struct FSClear { int on; float a[GY][GX], b[GY][GX], c[GY][GX]; float air; FSView v; };
FSClear *fs_clear_new(void) { return calloc(1, sizeof(FSClear)); }
void fs_clear_free(FSClear *c) { free(c); }
static float cl(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
static int up(const void *a, const void *b) { float x = *(const float *)a, y = *(const float *)b; return (x > y) - (x < y); }
static void blur(float g[GY][GX], int n) {
  static const float k[3] = {.25f, .5f, .25f}; float t[GY][GX];
  while (n--) {
    for (int y = 0; y < GY; y++) for (int x = 0; x < GX; x++) { float s = 0; for (int i = -1; i < 2; i++) { int q = x + i; q = q < 0 ? 0 : q >= GX ? GX - 1 : q; s += g[y][q] * k[i + 1]; } t[y][x] = s; }
    for (int y = 0; y < GY; y++) for (int x = 0; x < GX; x++) { float s = 0; for (int i = -1; i < 2; i++) { int q = y + i; q = q < 0 ? 0 : q >= GY ? GY - 1 : q; s += t[q][x] * k[i + 1]; } g[y][x] = s; }
  }
}
void fs_clear_look(FSClear *c, const uint8_t *Y, int ys, const uint8_t *UV, int uvs, int w, int h, float hor, float dt, FSView *out) {
  float dk[GY][GX], mean[GY][GX], hi[GY][GX]; double all = 0; int burnt = 0, tot = 0; double edge = 0; int en = 0;
  for (int gy = 0; gy < GY; gy++) for (int gx = 0; gx < GX; gx++) {
    int x0 = gx * w / GX, x1 = (gx + 1) * w / GX, y0 = gy * h / GY, y1 = (gy + 1) * h / GY, H[32] = {0}, n = 0, top = 0; long s = 0;
    for (int y = y0; y < y1; y += 3) { const uint8_t *r = Y + y * ys, *q = UV + (y / 2) * uvs;
      for (int x = x0; x < x1; x += 3) { int l = r[x], u = q[x & ~1] - 128, v = q[x | 1] - 128;
        int R = l + ((359 * v) >> 8), B = l + ((454 * u) >> 8), G = l - ((88 * u + 183 * v) >> 8), m = R < G ? R : G; if (B < m) m = B; m = m < 0 ? 0 : m > 255 ? 255 : m;
        H[m >> 3]++; s += l; n++; if (l > 250) burnt++; if (l > top) top = l; } }
    int k = 0, a = 0, want = n / 12; while (k < 31 && (a += H[k]) <= want) k++;
    dk[gy][gx] = k * 8 + 4; mean[gy][gx] = (float)s / (n ? n : 1); hi[gy][gx] = top; all += s; tot += n;
  }
  float light = (float)(all / (tot ? tot : 1));
  // fine detail between the horizon and the bonnet
  int e0 = (int)cl(hor - h * .06f, 2, h - 40), e1 = (int)cl(hor + h * .22f, e0 + 20, h - 2);
  for (int y = e0; y < e1; y += 4) for (int x = 4; x < w - 4; x += 4) { const uint8_t *r = Y + y * ys + x; int d = abs(r[0] * 2 - r[-2] - r[2]) + abs(r[0] * 2 - r[-2 * ys] - r[2 * ys]); edge += d > 60 ? 60 : d; en++; }
  float sharp = (float)(edge / (en ? en : 1)) / (sqrtf(light + 8) * .5f);
  // light of the haze: what distant things fade into. Measured around and just above the horizon.
  float s[GX * 8], s2[GX * GY]; int n = 0, gh = (int)cl(hor / h * GY, 2, GY - 4);
  for (int y = (gh > 4 ? gh - 4 : 0); y <= gh; y++) for (int x = 0; x < GX; x++) s[n++] = mean[y][x];
  qsort(s, n, sizeof *s, up); float air = cl(s[n * 85 / 100], 40, 250);
  if (!c->on) c->air = air; else c->air += (air - c->air) * cl(dt * 1.5f, 0, 1); air = c->air;
  // haze: even the darkest spots are bright, and more so with distance
  float far = 0, near = 0; int nf = 0, nn = 0; float ctr = 0;
  for (int y = gh - 1; y <= gh + 1; y++) for (int x = 2; x < GX - 2; x++) if (y >= 0) { s[nf] = dk[y][x]; nf++; ctr += hi[y][x] - dk[y][x]; }
  qsort(s, nf, sizeof *s, up); far = s[nf / 4]; ctr /= nf;
  for (int y = GY - 7; y < GY - 2; y++) for (int x = 6; x < GX - 6; x++) { near += dk[y][x]; nn++; }
  near /= nn;
  for (int y = 0, i = 0; y < GY - 3; y++) for (int x = 0; x < GX; x++) s2[i++] = mean[y][x];
  qsort(s2, GX * (GY - 3), sizeof *s2, up); float mid = s2[GX * (GY - 3) / 2], up70 = s2[GX * (GY - 3) * 8 / 10];
  float dark = cl((62 - mid) / 34, 0, 1) * cl((130 - up70) / 50, 0, 1), fog = cl((far / air - .34f) / .42f, 0, 1) * cl((air - 60) / 50, 0, 1) * cl((150 - ctr) / 70, 0, 1);
  FSView *v = &c->v; float r = c->on ? cl(dt * 1.2f, 0, 1) : 1;
  v->fog += (fog - v->fog) * r; v->dark += (dark - v->dark) * r; v->light = light; v->sharp += (sharp - v->sharp) * r; v->glare = (float)burnt / (tot ? tot : 1); v->air = air; v->amount = fmaxf(v->fog, v->dark);
  float T[GY][GX], M[GY][GX]; memcpy(M, mean, sizeof M); blur(M, 3);
  for (int y = 0; y < GY; y++) for (int x = 0; x < GX; x++) { float d = 255; for (int j = -1; j < 2; j++) for (int i = -1; i < 2; i++) { int q = y + j, p = x + i; if (q >= 0 && q < GY && p >= 0 && p < GX && dk[q][p] < d) d = dk[q][p]; } T[y][x] = 1 - .93f * cl(d / air, 0, 1); }
  blur(T, 2); float k = c->on ? cl(dt * 4, 0, 1) : 1;
  for (int y = 0; y < GY; y++) for (int x = 0; x < GX; x++) {
    float t = 1 + (cl(T[y][x], .16f, 1) - 1) * v->fog, a = 1 / t, b = -air * (1 - t) / t, m = cl(M[y][x] * a + b, 4, 255);
    float want = 46 + .55f * m, g = 1 + (cl(want / m, 1, 3.2f) - 1) * cl((M[y][x] - 5) / 14, 0, 1) * fmaxf(v->dark, v->fog * .8f); // lift what is dark, also after taking the haze away
    a *= g; b *= g;
    c->a[y][x] += (a - c->a[y][x]) * k; c->b[y][x] += (b - c->b[y][x]) * k; c->c[y][x] += (cl(sqrtf(a) * (1 + .25f * v->fog), 1, 2.6f) - c->c[y][x]) * k;
  }
  c->on = 1; if (out) *out = *v;
}
static void line(const float g[GY][GX], float fy, int w, float *o) { // one row, linear between cell centres
  int y0 = (int)floorf(fy); float ty = fy - y0; int y1 = y0 + 1; y0 = y0 < 0 ? 0 : y0 > GY - 1 ? GY - 1 : y0; y1 = y1 < 0 ? 0 : y1 > GY - 1 ? GY - 1 : y1;
  float r[GX]; for (int i = 0; i < GX; i++) r[i] = g[y0][i] + (g[y1][i] - g[y0][i]) * ty;
  float s = (float)w / GX; int x = 0; for (; x < s * .5f && x < w; x++) o[x] = r[0];
  for (int i = 0; i < GX - 1; i++) { int e = (int)((i + 1.5f) * s); if (e > w) e = w; float d = (r[i + 1] - r[i]) / s, v = r[i] + ((x + .5f) - (i + .5f) * s) * d; int x0 = x; for (; x < e; x++) o[x] = v + d * (x - x0); }
  for (; x < w; x++) o[x] = r[GX - 1];
}
void fs_clear_draw(const FSClear *c, const uint8_t *Y, int ys, const uint8_t *UV, int uvs, int w, int h, uint8_t *oY, int oys, uint8_t *oUV, int ouvs) {
  float *a = malloc(sizeof(float) * w * 2), *b = a + w, soft = cl(c->v.amount * 2, 0, 1);
  for (int y = 0; y < h; y++) {
    float fy = (y + .5f) * GY / h - .5f; line(c->a, fy, w, a); line(c->b, fy, w, b); const uint8_t *restrict p = Y + y * ys; uint8_t *restrict o = oY + y * oys;
    for (int x = 0; x < w; x++) { float v = p[x] * a[x] + b[x]; float u = v - 190; u = u > 0 ? u : 0; v = v - soft * (u - 65 * u / (65 + u)); v = v < 0 ? 0 : v > 255 ? 255 : v; o[x] = (uint8_t)v; } // bright parts are pressed together instead of cut off
  }
  for (int y = 0; y < h / 2; y++) {
    line(c->c, (y + .5f) * GY / (h / 2) - .5f, w / 2, a); const uint8_t *restrict p = UV + y * uvs; uint8_t *restrict o = oUV + y * ouvs;
    for (int x = 0; x < w / 2; x++) { float u = (p[2 * x] - 128) * a[x] + 128.5f, v = (p[2 * x + 1] - 128) * a[x] + 128.5f; o[2 * x] = (uint8_t)(u < 0 ? 0 : u > 255 ? 255 : u); o[2 * x + 1] = (uint8_t)(v < 0 ? 0 : v > 255 ? 255 : v); }
  }
  free(a);
}

// ---- night
static void rowat(const float *p, int nw, int nh, float fy, float *o) {
  int a = (int)floorf(fy); float t = fy - a; int b = a + 1; a = a < 0 ? 0 : a > nh - 1 ? nh - 1 : a; b = b < 0 ? 0 : b > nh - 1 ? nh - 1 : b;
  const float *q = p + a * nw, *r = p + b * nw; for (int i = 0; i < nw; i++) o[i] = q[i] + (r[i] - q[i]) * t; o[nw] = o[nw - 1];
}
/// How strongly the dark is lifted: the usual road should come out at a third of full brightness.
float fs_night_lift(const float *net, int nw, int nh, float *black) {
  int H[256] = {0}, n = 0; for (int j = nh * 3 / 10; j < nh * 9 / 10; j += 2) for (int i = 0; i < nw; i += 2) { int q = j * nw + i; float y = .25f * net[q] + .65f * net[nw * nh + q] + .1f * net[2 * nw * nh + q]; int k = (int)(y * 255); H[k < 0 ? 0 : k > 255 ? 255 : k]++; n++; }
  int c = 0, m = 0; while (m < 255 && (c += H[m]) < n * 55 / 100) m++;
  int d = 0; c = 0; while (d < 255 && (c += H[d]) < n * 4 / 100) d++;
  float bp = fminf(.75f * d / 255, .12f), p = fmaxf(.004f, ((m + 1.5f) / 255 - bp) / (1 - bp)), k = 1; *black = bp; while (k < 45 && logf(1 + k * p) / logf(1 + k) < .34f) k *= 1.12f; return k;
}
void fs_night_draw(const uint8_t *Y, int ys, const uint8_t *UV, int uvs, int w, int h, const float *net, int nw, int nh, float am, float lift, float black, int m709, uint8_t *oY, int oys, uint8_t *oUV, int ouvs) {
  float nz = (w > h ? w : h) / 1280.f; if (nz < 1) nz = 1; // more pixels are also noisier pixels
  int n = nw * nh; float kr = m709 ? .2126f : .299f, kb = m709 ? .0722f : .114f, kg = 1 - kr - kb, cu = 255 * .5f / (1 - kb), cv = 255 * .5f / (1 - kr), nk = 1 / logf(1 + lift);
  float *b = malloc(sizeof(float) * (n * 5 + (nw + 1) * 3 + w)), *ly = b, *lu = b + n, *lv = b + 2 * n, *li = b + 3 * n, *lg = b + 4 * n, *r0 = b + 5 * n, *r1 = r0 + nw + 1, *r2 = r1 + nw + 1, *fx = r2 + nw + 1; int *ix = malloc(sizeof(int) * w);
  for (int i = 0; i < n; i++) {
    float R = net[i], G = net[n + i], B = net[2 * n + i], y = kr * R + kg * G + kb * B, q = y > black ? (y - black) / (1 - black) : 0, z = logf(1 + lift * q) * nk, g = (z + .004f) / (y + .004f), c = g > 3.4f ? 3.4f : g; // g: how much brighter this place gets
    ly[i] = z * 255; lg[i] = g > 4.5f ? 4.5f : g; lu[i] = (B - y) * cu * c; lv[i] = (R - y) * cv * c;
  }
  for (int j = 0; j < nh; j++) { int y0 = j * h / nh, y1 = (j + 1) * h / nh; // the camera picture at the size of the network
    for (int i = 0; i < nw; i++) { int x0 = i * w / nw, x1 = (i + 1) * w / nw, s = 0; for (int y = y0; y < y1; y++) for (int x = x0; x < x1; x++) s += Y[y * ys + x]; li[j * nw + i] = s / (float)((y1 - y0) * (x1 - x0)); } }
  for (int x = 0; x < w; x++) { float q = (x + .5f) * nw / w - .5f; q = q < 0 ? 0 : q; ix[x] = (int)q; if (ix[x] > nw - 1) ix[x] = nw - 1; fx[x] = q - ix[x]; }
  for (int y = 0; y < h; y++) {
    float fy = (y + .5f) * nh / h - .5f; rowat(ly, nw, nh, fy, r0); rowat(li, nw, nh, fy, r1); rowat(lg, nw, nh, fy, r2); const uint8_t *p = Y + y * ys; uint8_t *o = oY + y * oys;
    for (int x = 0; x < w; x++) {
      int i = ix[x]; float t = fx[x], c = r0[i] + (r0[i + 1] - r0[i]) * t, a = r1[i] + (r1[i + 1] - r1[i]) * t, g = r2[i] + (r2[i + 1] - r2[i]) * t, d = p[x] - a, e = (2.f + a * .02f) * nz;
      d = d > e ? d - e : d < -e ? d + e : 0; d *= g; d = d > 70 ? 70 : d < -.45f * c ? -.45f * c : d; // edges back in, noise not, and no dark rings around lamps
      float v = p[x] + (c + d - p[x]) * am; o[x] = (uint8_t)(v < 0 ? 0 : v > 255 ? 255 : v + .5f);
    }
  }
  for (int y = 0; y < h / 2; y++) {
    float fy = (y + .5f) * nh / (h / 2) - .5f; rowat(lu, nw, nh, fy, r0); rowat(lv, nw, nh, fy, r1); const uint8_t *p = UV + y * uvs; uint8_t *o = oUV + y * ouvs;
    for (int x = 0; x < w / 2; x++) { int i = ix[2 * x]; float t = fx[2 * x], u = r0[i] + (r0[i + 1] - r0[i]) * t + 128, v = r1[i] + (r1[i + 1] - r1[i]) * t + 128; u = p[2 * x] + (u - p[2 * x]) * am; v = p[2 * x + 1] + (v - p[2 * x + 1]) * am; o[2 * x] = (uint8_t)(u < 0 ? 0 : u > 255 ? 255 : u + .5f); o[2 * x + 1] = (uint8_t)(v < 0 ? 0 : v > 255 ? 255 : v + .5f); }
  }
  free(b); free(ix);
}

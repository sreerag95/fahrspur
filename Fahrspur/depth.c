#include "depth.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>
#define D0 .13f   /* what the network still says for things very far away; measured on real drives */
static int cf(const void *a, const void *b) { float d = *(const float *)a - *(const float *)b; return d > 0 ? 1 : d < 0 ? -1 : 0; }
static int solve3(double M[3][4]) { for (int i = 0; i < 3; i++) { int p = i; for (int r = i + 1; r < 3; r++) if (fabs(M[r][i]) > fabs(M[p][i])) p = r; if (fabs(M[p][i]) < 1e-9) return 0; if (p != i) for (int c = 0; c < 4; c++) { double t = M[i][c]; M[i][c] = M[p][c]; M[p][c] = t; }
    for (int r = 0; r < 3; r++) if (r != i) { double q = M[r][i] / M[i][i]; for (int c = i; c < 4; c++) M[r][c] -= q * M[i][c]; } } for (int i = 0; i < 3; i++) M[i][3] /= M[i][i]; return 1; }
int fs_depth(const float *D, int dw, int dh, float ox, float oy, float ow, float oh, int w, int h, float f, float cam, float pitch, float yaw, int lon, const float *lane, const float *box, int n, float *zd, FSDepth *o) {
  memset(o, 0, sizeof *o); for (int i = 0; i < n; i++) zd[i] = 0;
  const float kx = ow / dw, ky = oh / dh, vx = w * .5f - f * tanf(yaw), hz = h * .5f + f * tanf(pitch), S = f * cam;
  // points of the road in front: where the road must be, whatever the tilt is within some degrees
  enum { MP = 900 }; static float P[MP][3]; int m = 0; const float v0 = hz + f * .045f, v1 = hz + f * .165f; int sx = dw / 90 > 1 ? dw / 90 : 1, sy = 1;
  for (int j = 0; j < dh; j += sy) { float v = oy + (j + .5f) * ky; if (v < v0 || v > v1 || v > h * .97f) continue;
    for (int i = (j * 7) % sx; i < dw; i += sx) { float u = ox + (i + .5f) * kx; if (fabsf(u - vx - (v - hz) * .1f) > (v - hz) * 1.35f) continue;
      int in = 0; for (int q = 0; q < n && !in; q++) { const float *b = box + 4 * q; in = fabsf(u - b[0]) < b[2] * .55f && fabsf(v - b[1]) < b[3] * .55f; } if (in) continue;
      if (m < MP) { P[m][0] = (u - vx) / f; P[m][1] = (v - hz) / f; P[m][2] = D[j * dw + i]; m++; } } }
  if (m < 120) return 0;
  unsigned rnd = 12345; int bc = 0; double bs[3] = {0};
  for (int it = 0; it < 220; it++) { double M[3][4]; for (int k = 0; k < 3; k++) { rnd = rnd * 1103515245u + 12345; const float *p = P[(rnd >> 8) % m]; M[k][0] = p[0]; M[k][1] = p[1]; M[k][2] = 1; M[k][3] = p[2]; }
    if (!solve3(M)) continue; double a = M[0][3], b = M[1][3], c = M[2][3]; if (b < 1 || fabs(a / b) > .14 || fabs(c / b) > .075) continue; // a road, seen from above, tilted by some degrees at most
    int k = 0; for (int i = 0; i < m; i++) { double e = a * P[i][0] + b * P[i][1] + c; if (fabs(e - P[i][2]) < .035 * e + .02) k++; } if (k > bc) { bc = k; bs[0] = a; bs[1] = b; bs[2] = c; } }
  if (bc < m * .42f) return 0;
  for (int it = 0; it < 3; it++) { double M[3][4] = {{0}}; for (int i = 0; i < m; i++) { double e = bs[0] * P[i][0] + bs[1] * P[i][1] + bs[2]; if (fabs(e - P[i][2]) > .03 * e + .015) continue; double q[4] = {P[i][0], P[i][1], 1, P[i][2]}; for (int r = 0; r < 3; r++) for (int c = 0; c < 4; c++) M[r][c] += q[r] * q[c]; } if (!solve3(M)) return 0; for (int r = 0; r < 3; r++) bs[r] = M[r][3]; }
  const float a = bs[0], b = bs[1], c = bs[2] - D0; o->ok = 1; o->share = (float)bc / m; o->slope = b; o->roll = atanf(-a / b);
  // horizon: a x + b y + c = 0, in the middle of the picture
  o->mid = hz + f * (-(a * ((w * .5f - vx) / f) + c) / b);
  const float sc = b * cam; // nearness = sc / z + D0
  for (int q = 0; q < n; q++) { const float *t = box + 4 * q; if (t[0] - t[2] / 2 < ox + 6 || t[0] + t[2] / 2 > ox + ow - 6) continue; float L[400]; int k = 0; float du = t[2] * .56f, dv = t[3] * .42f; int gx = (int)(du / kx / 18) + 1, gy = (int)(dv / ky / 18) + 1;
    for (float v = t[1] - t[3] * .1f; v < t[1] - t[3] * .1f + dv; v += ky * gy) for (float u = t[0] - du / 2; u < t[0] + du / 2; u += kx * gx) { int i = (int)((u - ox) / kx), j = (int)((v - oy) / ky); if (i < 0 || j < 0 || i >= dw || j >= dh || k >= 400) continue; L[k++] = D[j * dw + i]; }
    if (k < 4) continue; qsort(L, k, sizeof *L, cf); float d = L[k / 2] - D0, sp = L[k * 3 / 4] - L[k / 4]; if (d < .22f || sp > d * .45f) continue; zd[q] = sc / d; }
  // things without a name on my way
  enum { NB = 22 }; float ar[NB] = {0}, x0[NB], x1[NB], y0[NB], y1[NB]; for (int i = 0; i < NB; i++) { x0[i] = y0[i] = 99; x1[i] = y1[i] = -99; }
  for (int j = 0; j < dh; j++) { float v = oy + (j + .5f) * ky; for (int i = 0; i < dw; i++) { float d = D[j * dw + i] - D0; if (d < sc / 30 || d > sc / 6) continue; float u = ox + (i + .5f) * kx, X = (u - vx) / f, Y = (v - hz) / f, g = a * X + b * Y + c, z = sc / d, up = cam * (1 - g / d); if (up < .30f || up > 2.1f) continue;
      float xm = X * z, mid = lon ? (lane[0] + lane[1]) * .5f + lane[2] * z + lane[3] * z * z * .5f : 0, half = lon ? (lane[1] - lane[0]) * .5f - .45f : .85f; if (half > 1.35f) half = 1.35f; if (fabsf(xm - mid) > half) continue;
      int in = 0; for (int q = 0; q < n && !in; q++) { const float *t = box + 4 * q; in = fabsf(u - t[0]) < t[2] * .62f && fabsf(v - t[1]) < t[3] * .66f; } if (in) continue;
      int k = (int)(logf(z / 6) / logf(1.09f)); if (k < 0 || k >= NB) continue; ar[k] += kx * ky * z * z / f / f; xm -= mid; if (xm < x0[k]) x0[k] = xm; if (xm > x1[k]) x1[k] = xm; if (up < y0[k]) y0[k] = up; if (up > y1[k]) y1[k] = up; } }
  for (int k = 0; k < NB - 1 && o->n < 6; k++) { float s = ar[k] + ar[k + 1]; if (s < .16f || k && ar[k - 1] + ar[k] > s) continue; float lo = fminf(y0[k], y0[k + 1]), hi = fmaxf(y1[k], y1[k + 1]), l = fminf(x0[k], x0[k + 1]), r = fmaxf(x1[k], x1[k + 1]); if (lo > .5f) continue; // hangs in the air
    FSBlock *t = &o->b[o->n++]; t->z = 6 * powf(1.09f, k + 1); t->x = (l + r) / 2; t->w = r - l; t->h = hi; t->area = s; }
  return 1; }

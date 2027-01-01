// Fahrspur perception: plain C so that it can be tested on real driving video off the phone.
#ifndef PERCEP_H
#define PERCEP_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
// kinds: 0 person 1 bicycle 2 car 3 motorcycle 4 bus 5 truck 6 traffic light 7 stop sign 8 tram 9 animal
typedef struct { float x, y, w, h, p; int k; } FSDet;                       // pixels, centre and size
typedef struct { int id, k, light, age; float x, z, w, h, vz, p, bx, by, bw, bh; int arrow, blink; } FSObj; // metres; light: 1 red 2 yellow 3 green
typedef struct {
  float pitch, yaw;                 // camera angles against the road, radians, learned while driving
  int on; float l, r, th, k, conf;  // lane: line offsets (m, right is +), heading, curvature
  float nl, nr;                      // further lanes seen to the left and right, smoothed
  float wl, wr, wth, wk, wq; int wm; // no painted lane: the road between its two edges (wm 1), or only the line on my left (wm 2)
} FSLane;
typedef struct FSCtx FSCtx;
FSCtx *fs_new(void);
void fs_free(FSCtx *);
void fs_calib(FSCtx *, float pitch, float yaw, int known);
void fs_aim(FSCtx *, float pitch, float yaw);
void fs_prior(FSCtx *, float pitch);   // angle from gravity, used until the lane lines confirm it
// model output [4 + kinds][n]: dx dy dw dh and the scores, for a netw x neth input that shows the image area ox,oy,ow,oh
int fs_decode(const float *o, int n, int kinds, int netw, int neth, float ox, float oy, float ow, float oh, FSDet *d, int max);
// two kinds only: 0 sign, 1 traffic light; output [6][n]
int fs_decode2(const float *o, int n, int netw, int neth, float ox, float oy, float ow, float oh, float min, FSDet *d, int max);
int fs_join(FSDet *d, int n, const FSDet *a, int m, float x0, float x1, float w, int max);
void fs_forget(FSCtx *);
/// What the light reader says about the light `id`: st 0 off 1 red 2 red and yellow 3 yellow 4 green 5/6 for people or bicycles; dir 0 round 1 left 2 straight 3 right.
/// FSObj.arrow: 0 not known yet, 1 left, 2 straight, 3 right, 4 round, 5 not for cars. FSObj.blink: 1 left, 2 right, 3 hazard lights, 4 blue lights.
void fs_read(FSCtx *, int id, int st, float ps, int dir, float pd, double t);
/// The road of one lane seen from above: 80 wide (4 m) and `rows` long (0.1 m each), far end first, starting at z0. Gives back how much of it lies in the picture.
float fs_above(const FSLane *l, int which, const uint8_t *Y, int ys, int w, int h, float f, float cam, float roll, float z0, int rows, uint8_t *out);
/// Eight metres of that, made even in brightness for the arrow reader.
void fs_even(const uint8_t *in, float *out);
int fs_tint(const FSDet *d, const uint8_t *Y, int ys, const uint8_t *UV, int us, int w, int h);
void fs_lines(const FSLane *l, const uint8_t *Y, int ys, const uint8_t *UV, int us, int w, int h, float f, float cam, float roll, float *out);
int fs_level(const FSDet *d, int n, int h, float f, float cam, float *pitch);
void fs_lane(FSCtx *, const uint8_t *Y, int w, int h, int stride, float f, float cam, float roll, float speed, float dt, FSLane *out);
/* the same with the road surface D from the network (same size as Y) */
void fs_lane2(FSCtx *, const uint8_t *Y, const uint8_t *D, int w, int h, int stride, float f, float cam, float roll, float speed, float dt, FSLane *out);
int fs_high(const FSDet *d, int n, int w, int h, float f, float pitch, float *out, int max);
void fs_road(const float *p, int nw, int nh, float y0, float yh, int cols, float *top);
int fs_track(FSCtx *, const FSDet *d, int n, const uint8_t *Y, int ys, const uint8_t *UV, int uvs, int w, int h, float f, float cam, float roll, double t, FSObj *o, int max);
#ifdef __cplusplus
}
#endif
#endif

#ifndef DEPTH_H
#define DEPTH_H
#ifdef __cplusplus
extern "C" {
#endif
typedef struct { float x, z, w, h, area; } FSBlock;            // metres: to the side of the camera's way, ahead, size
typedef struct { int ok; float mid, roll, slope, share; int n; FSBlock b[6]; } FSDepth; // mid: height of the horizon in the middle of the picture, pixels
/// Reads a map of nearness (dw x dh, for the picture part ox,oy,ow,oh). Finds the road, the horizon, the distance of every box, and what stands on my lane and has no name.
/// box: x y w h of n things; zd gets their distance or 0. lane: left, right, heading, bend; lon: is it known.
int fs_depth(const float *D, int dw, int dh, float ox, float oy, float ow, float oh, int w, int h, float f, float cam, float pitch, float yaw, int lon, const float *lane, const float *box, int n, float *zd, FSDepth *o);
#ifdef __cplusplus
}
#endif
#endif

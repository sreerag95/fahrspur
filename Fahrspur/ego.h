// Finds how the phone sits in its holder from the moving picture alone: while the car drives straight,
// everything flows out of one point, and that point is where the car is going.
#ifndef EGO_H
#define EGO_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct FSEgo FSEgo;
typedef struct { int n; float yaw, pitch, spread; int points, fit; } FSAim; // n: good measurements so far; angles in radians
FSEgo *fs_ego_new(void);
void fs_ego_free(FSEgo *);
/// rates: turning of the phone in picture axes, rad/s (right-hand turn, look up). Returns 1 if this picture gave a measurement.
int fs_ego(FSEgo *, const uint8_t *Y, int w, int h, int stride, float f, float roll, float speed, float ratex, float ratey, double t, FSAim *out);
/// how often the picture showed that the phone was turned in its holder
int fs_ego_moved(FSEgo *);
#ifdef __cplusplus
}
#endif
#endif

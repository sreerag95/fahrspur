// Clears haze and lifts darkness in a camera picture. Only strengthens what the camera caught; nothing is invented.
#ifndef CLEAR_H
#define CLEAR_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct {
  float fog;     // 0 clear .. 1 thick
  float dark;    // 0 day .. 1 night
  float light;   // mean brightness 0..255
  float sharp;   // fine detail in the road area; low = blurred, dirty glass or thick fog
  float glare;   // share of burnt-out picture
  float air, amount;
} FSView;
typedef struct FSClear FSClear;
FSClear *fs_clear_new(void);
void fs_clear_free(FSClear *);
/// Looks at the picture and prepares the correction. horizon in pixels.
void fs_clear_look(FSClear *, const uint8_t *Y, int ys, const uint8_t *UV, int uvs, int w, int h, float horizon, float dt, FSView *v);
/// Writes the corrected picture, same size and format.
void fs_clear_draw(const FSClear *, const uint8_t *Y, int ys, const uint8_t *UV, int uvs, int w, int h, uint8_t *oY, int oys, uint8_t *oUV, int ouvs);
#ifdef __cplusplus
}
#endif
#endif

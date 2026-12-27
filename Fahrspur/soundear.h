#ifndef SOUNDEAR_H
#define SOUNDEAR_H
#include <stdint.h>
#define EAR_SOUNDS 32
/// Loads the speech model. `map` says for each of its letters, in every script, which of our 32 sounds it is.
int ear_load(const char *model, const uint8_t *map, int mapped, int threads);
void ear_free(void);
int ear_ready(void);
/// 16 kHz sound in; for every 20 ms how unlikely each sound is (0 sure, 255 not at all; 1/20 nats). Returns the number of 20 ms steps, -1 on failure. Free `out` yourself.
int ear_hear(const float *x, int n, uint8_t **out);
const char *ear_error(void);
#endif

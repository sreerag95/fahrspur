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

#ifndef WORDEAR_H
#define WORDEAR_H
#define WORD_TOP 48
/// The second ear writes English and German words. For every 80 ms the most likely pieces of words: number (2 bytes) and how unlikely (1 byte, 1/12 nats).
int word_load(const char *model, int threads);
int word_ready(void);
int word_hear(const float *x, int n, uint8_t **out);
/// Takes the steady noise of the car out of 16 kHz sound; `y` has room for n values. Returns how far the voice stands above the noise, in dB.
float sound_clean(const float *x, int n, float *y);
/// Takes the model and its list of word pieces out of the publisher's archive (.tar.bz2).
int word_unpack(const char *archive, const char *model, const char *pieces);
#endif

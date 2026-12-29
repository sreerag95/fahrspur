#include "soundear.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#ifdef __APPLE__
#include <onnxruntime/onnxruntime_c_api.h>
#else
#include "onnxruntime_c_api.h"
#endif

static const OrtApi *g;
static OrtEnv *env;
static OrtSession *ses;
static OrtMemoryInfo *mem;
static uint8_t *cls;
static int ncls;
static char why[240];

static int bad(OrtStatus *s) {
    if (!s) return 0;
    snprintf(why, sizeof why, "%s", g->GetErrorMessage(s));
    g->ReleaseStatus(s);
    return 1;
}
const char *ear_error(void) { return why; }
int ear_ready(void) { return ses != 0; }
void ear_free(void) { if (ses) { g->ReleaseSession(ses); ses = 0; } }

int ear_load(const char *model, const uint8_t *map, int mapped, int threads) {
    if (ses) return 1;
    if (!g) g = OrtGetApiBase()->GetApi(ORT_API_VERSION);
    if (!g) { snprintf(why, sizeof why, "no engine"); return 0; }
    if (!env && bad(g->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "ear", &env))) return 0;
    if (!mem && bad(g->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &mem))) return 0;
    OrtSessionOptions *o = 0;
    if (bad(g->CreateSessionOptions(&o))) return 0;
    OrtStatus *s = g->SetIntraOpNumThreads(o, threads); if (s) g->ReleaseStatus(s);
    // memory is given back after each recording
    s = g->DisableCpuMemArena(o); if (s) g->ReleaseStatus(s);
    s = g->DisableMemPattern(o); if (s) g->ReleaseStatus(s);
    s = g->AddSessionConfigEntry(o, "session.intra_op.allow_spinning", "0"); if (s) g->ReleaseStatus(s);
    int ok = !bad(g->CreateSession(env, model, o, &ses));
    g->ReleaseSessionOptions(o);
    if (!ok) { ses = 0; return 0; }
    free(cls); cls = malloc((size_t)mapped); memcpy(cls, map, (size_t)mapped); ncls = mapped;
    return 1;
}

int ear_hear(const float *x, int n, uint8_t **out) {
    *out = 0;
    if (!ses || n < 1600) return -1;
    double m = 0, v = 0;
    for (int i = 0; i < n; i++) m += x[i];
    m /= n;
    for (int i = 0; i < n; i++) v += (x[i] - m) * (x[i] - m);
    float k = (float)(1 / (sqrt(v / n) + 1e-5));
    float *y = malloc(sizeof(float) * (size_t)n);
    if (!y) return -1;
    for (int i = 0; i < n; i++) y[i] = (float)(x[i] - m) * k;
    int64_t dim[2] = {1, n};
    OrtValue *a = 0, *r = 0;
    const char *in[] = {"x"}, *on[] = {"logits"};
    int T = -1;
    if (!bad(g->CreateTensorWithDataAsOrtValue(mem, y, sizeof(float) * (size_t)n, dim, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &a))
        && !bad(g->Run(ses, 0, in, (const OrtValue *const *)&a, 1, on, 1, &r))) {
        OrtTensorTypeAndShapeInfo *q = 0; int64_t d[3] = {0, 0, 0}; float *L = 0;
        if (!bad(g->GetTensorTypeAndShape(r, &q)) && !bad(g->GetDimensions(q, d, 3)) && !bad(g->GetTensorMutableData(r, (void **)&L)) && d[1] > 0 && d[2] == ncls) {
            int N = (int)d[1], C = (int)d[2];
            uint8_t *z = malloc((size_t)N * EAR_SOUNDS);
            if (z) {
                for (int t = 0; t < N; t++) {
                    const float *l = L + (size_t)t * (size_t)C;
                    float top = -1e30f; double s[EAR_SOUNDS] = {0}, all = 0;
                    for (int c = 0; c < C; c++) if (cls[c] < EAR_SOUNDS && l[c] > top) top = l[c];
                    for (int c = 0; c < C; c++) if (cls[c] < EAR_SOUNDS && l[c] > top - 14) { double e = exp(l[c] - top); s[cls[c]] += e; all += e; }
                    for (int c = 0; c < EAR_SOUNDS; c++) { double p = -20 * log(s[c] / all + 1e-9); z[t * EAR_SOUNDS + c] = (uint8_t)(p > 220 ? 220 : p < 0 ? 0 : p + .5); }
                }
                *out = z; T = N;
            }
        } else if (!why[0]) snprintf(why, sizeof why, "unexpected answer");
        if (q) g->ReleaseTensorTypeAndShapeInfo(q);
    }
    if (a) g->ReleaseValue(a);
    if (r) g->ReleaseValue(r);
    free(y);
    return T;
}

// MARK: the second ear (FastConformer by NVIDIA, reads 80 bands of a spectrum)

static OrtSession *wses;
int word_ready(void) { return wses != 0; }
int word_load(const char *model, int threads) {
    if (wses) return 1;
    if (!g) g = OrtGetApiBase()->GetApi(ORT_API_VERSION);
    if (!g) return 0;
    if (!env && bad(g->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "ear", &env))) return 0;
    if (!mem && bad(g->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &mem))) return 0;
    OrtSessionOptions *o = 0;
    if (bad(g->CreateSessionOptions(&o))) return 0;
    OrtStatus *s = g->SetIntraOpNumThreads(o, threads); if (s) g->ReleaseStatus(s);
    s = g->DisableCpuMemArena(o); if (s) g->ReleaseStatus(s);
    s = g->AddSessionConfigEntry(o, "session.intra_op.allow_spinning", "0"); if (s) g->ReleaseStatus(s);
    int ok = !bad(g->CreateSession(env, model, o, &wses));
    g->ReleaseSessionOptions(o);
    if (!ok) wses = 0;
    return ok;
}

#define NF 512
#define NB 80
static void fft(float *re, float *im) {
    for (int i = 1, j = 0; i < NF; i++) { int b = NF >> 1; for (; j & b; b >>= 1) j ^= b; j ^= b; if (i < j) { float t = re[i]; re[i] = re[j]; re[j] = t; t = im[i]; im[i] = im[j]; im[j] = t; } }
    for (int l = 2; l <= NF; l <<= 1) {
        double a = -2 * M_PI / l;
        for (int k = 0; k < l / 2; k++) {
            float c = (float)cos(a * k), s = (float)sin(a * k);
            for (int i = k; i < NF; i += l) { int j = i + l / 2; float r = re[j] * c - im[j] * s, m = re[j] * s + im[j] * c; re[j] = re[i] - r; im[j] = im[i] - m; re[i] += r; im[i] += m; }
        }
    }
}
static double hz2mel(double f) { return f < 1000 ? f * 3 / 200 : 15 + log(f / 1000) * 27 / log(6.4); }
static double mel2hz(double m) { return m < 15 ? m * 200 / 3 : 1000 * exp((m - 15) * log(6.4) / 27); }

int word_hear(const float *x, int n, uint8_t **out) {
    *out = 0;
    if (!wses || n < 3200) return -1;
    static float W[NB][NF / 2 + 1], han[400]; static int made;
    if (!made) {
        double p[NB + 2];
        for (int i = 0; i < NB + 2; i++) p[i] = mel2hz(hz2mel(8000) * i / (NB + 1));
        for (int b = 0; b < NB; b++) for (int k = 0; k <= NF / 2; k++) {
            double f = k * 16000.0 / NF, u = (f - p[b]) / (p[b + 1] - p[b]), d = (p[b + 2] - f) / (p[b + 2] - p[b + 1]), v = u < d ? u : d;
            W[b][k] = v > 0 ? (float)(v * 2 / (p[b + 2] - p[b])) : 0;
        }
        for (int i = 0; i < 400; i++) han[i] = (float)(.5 - .5 * cos(2 * M_PI * i / 399));
        made = 1;
    }
    int F = n / 160 + 1;
    float *S = calloc((size_t)F * NB, sizeof(float)), *y = malloc(sizeof(float) * (size_t)n);
    if (!S || !y) { free(S); free(y); return -1; }
    y[0] = x[0]; for (int i = 1; i < n; i++) y[i] = x[i] - .97f * x[i - 1];
    float re[NF], im[NF];
    for (int t = 0; t < F; t++) {
        memset(re, 0, sizeof re); memset(im, 0, sizeof im);
        for (int i = 0; i < 400; i++) { int k = t * 160 - 200 + i; if (k >= 0 && k < n) re[i + 56] = y[k] * han[i]; }
        fft(re, im);
        for (int b = 0; b < NB; b++) { double e = 0; for (int k = 0; k <= NF / 2; k++) if (W[b][k] > 0) e += W[b][k] * (re[k] * re[k] + im[k] * im[k]); S[b * F + t] = (float)log(e + 5.9604645e-8); }
    }
    free(y);
    for (int b = 0; b < NB; b++) { double m = 0, v = 0; for (int t = 0; t < F; t++) m += S[b * F + t]; m /= F; for (int t = 0; t < F; t++) v += (S[b * F + t] - m) * (S[b * F + t] - m); double k = 1 / (sqrt(v / (F > 1 ? F - 1 : 1)) + 1e-5); for (int t = 0; t < F; t++) S[b * F + t] = (float)((S[b * F + t] - m) * k); }
    int64_t dim[3] = {1, NB, F}, one[1] = {1}, len[1] = {F};
    OrtValue *a[2] = {0, 0}, *r = 0; const char *in[] = {"audio_signal", "length"}, *on[] = {"logprobs"};
    int T = -1;
    if (!bad(g->CreateTensorWithDataAsOrtValue(mem, S, sizeof(float) * (size_t)F * NB, dim, 3, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &a[0]))
        && !bad(g->CreateTensorWithDataAsOrtValue(mem, len, sizeof len, one, 1, ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &a[1]))
        && !bad(g->Run(wses, 0, in, (const OrtValue *const *)a, 2, on, 1, &r))) {
        OrtTensorTypeAndShapeInfo *q = 0; int64_t d[3] = {0, 0, 0}; float *L = 0;
        if (!bad(g->GetTensorTypeAndShape(r, &q)) && !bad(g->GetDimensions(q, d, 3)) && !bad(g->GetTensorMutableData(r, (void **)&L)) && d[1] > 0) {
            int N = (int)d[1], C = (int)d[2];
            uint8_t *z = malloc((size_t)N * WORD_TOP * 3);
            char *used = malloc((size_t)C);
            if (z && used) {
                for (int t = 0; t < N; t++) {
                    const float *l = L + (size_t)t * (size_t)C; memset(used, 0, (size_t)C);
                    for (int k = 0; k < WORD_TOP; k++) {
                        int b = -1; if (k == 0) b = C - 1; // silence always comes first
                        else for (int c = 0; c < C - 1; c++) if (!used[c] && (b < 0 || l[c] > l[b])) b = c;
                        used[b] = 1; double p = -12 * l[b]; uint8_t *o = z + (t * WORD_TOP + k) * 3;
                        o[0] = (uint8_t)(b & 255); o[1] = (uint8_t)(b >> 8); o[2] = (uint8_t)(p > 250 ? 250 : p < 0 ? 0 : p + .5);
                    }
                }
                *out = z; T = N;
            } else free(z);
            free(used);
        }
        if (q) g->ReleaseTensorTypeAndShapeInfo(q);
    }
    for (int i = 0; i < 2; i++) if (a[i]) g->ReleaseValue(a[i]);
    if (r) g->ReleaseValue(r);
    free(S);
    return T;
}

// MARK: the archive

#include <bzlib.h>
static int ends(const char *s, const char *e) { size_t a = strlen(s), b = strlen(e); return a >= b && !strcmp(s + a - b, e); }
int word_unpack(const char *archive, const char *model, const char *pieces) {
    FILE *f = fopen(archive, "rb");
    if (!f) { snprintf(why, sizeof why, "no archive"); return 0; }
    int e = BZ_OK, found = 0; BZFILE *b = BZ2_bzReadOpen(&e, f, 0, 0, 0, 0);
    enum { N = 1 << 18 };
    char *buf = malloc(N), h[512]; size_t have = 0; long long left = 0, pad = 0; FILE *o = 0;
    while (b && buf && e == BZ_OK) {
        int n = BZ2_bzRead(&e, b, buf, N);
        if (e != BZ_OK && e != BZ_STREAM_END) break;
        for (int i = 0; i < n;) {
            if (left > 0) { long long k = n - i < left ? n - i : left; if (o && fwrite(buf + i, 1, (size_t)k, o) != (size_t)k) { fclose(o); o = 0; found = -9; } left -= k; i += (int)k; if (!left && o) { fclose(o); o = 0; found++; } continue; }
            if (pad > 0) { long long k = n - i < pad ? n - i : pad; pad -= k; i += (int)k; continue; }
            size_t k = 512 - have; if (k > (size_t)(n - i)) k = (size_t)(n - i);
            memcpy(h + have, buf + i, k); have += k; i += (int)k;
            if (have < 512) continue;
            have = 0;
            if (!h[0]) continue;
            char name[101]; memcpy(name, h, 100); name[100] = 0;
            char sz[13]; memcpy(sz, h + 124, 12); sz[12] = 0;
            left = strtoll(sz, 0, 8); pad = (512 - left % 512) % 512;
            const char *to = strstr(name, "._") ? 0 : ends(name, "/model.int8.onnx") ? model : ends(name, "/tokens.txt") ? pieces : 0;
            if (to && (h[156] == '0' || !h[156])) { o = fopen(to, "wb"); if (!o) found = -9; }
        }
    }
    if (o) fclose(o);
    if (b) { int c; BZ2_bzReadClose(&c, b); }
    fclose(f); free(buf);
    if (found != 2) snprintf(why, sizeof why, "archive: %d parts, state %d", found, e);
    return found == 2;
}

/// Takes the steady noise of the driving car out of a recording. The whole recording is there already, so the noise in every
/// tone is simply what is left in its quietest moments. Gentle on purpose: the ears hear worse when too much is taken away.
static int byv(const void *a, const void *b) { float d = *(const float *)a - *(const float *)b; return d < 0 ? -1 : d > 0; }
float sound_clean(const float *x, int n, float *y) {
    enum { HOP = 128, K = NF / 2 + 1 };
    int len = n + NF * 3, T = (len - NF) / HOP;
    float win[NF], *z = calloc((size_t)len, 4), *o = calloc((size_t)len, 4), *R = malloc((size_t)T * K * 4), *I = malloc((size_t)T * K * 4), *S = malloc((size_t)T * K * 4), *q = malloc((size_t)T * 4);
    memcpy(y, x, sizeof(float) * (size_t)n);
    if (!z || !o || !R || !I || !S || !q || n < 4000) { free(z); free(o); free(R); free(I); free(S); free(q); return 0; }
    memcpy(z + NF, x, sizeof(float) * (size_t)n);
    for (int i = 0; i < NF; i++) win[i] = (float)sqrt(.5 - .5 * cos(2 * M_PI * i / NF));
    float re[NF], im[NF], s[K];
    for (int t = 0; t < T; t++) {
        for (int i = 0; i < NF; i++) { re[i] = z[t * HOP + i] * win[i]; im[i] = 0; }
        fft(re, im);
        memcpy(R + t * K, re, sizeof(float) * K); memcpy(I + t * K, im, sizeof(float) * K);
    }
    for (int k = 0; k < K; k++) { int a = (T > 4 ? 4 : 0) * K + k; s[k] = R[a] * R[a] + I[a] * I[a]; }
    for (int t = 0; t < T; t++) for (int k = 0; k < K; k++) { int a = t * K + k; s[k] = .75f * s[k] + .25f * (R[a] * R[a] + I[a] * I[a] + 1e-12f); S[a] = s[k]; }
    int t0 = T > 40 ? 8 : 0, t1 = T > 40 ? T - 12 : T, m = t1 - t0;
    double voice = 0, noise = 0;
    for (int k = 0; k < K; k++) {
        for (int t = 0; t < m; t++) { float *p = S + (t + t0) * K; q[t] = (p[k ? k - 1 : 0] + 2 * p[k] + p[k < K - 1 ? k + 1 : k]) / 4; }
        qsort(q, (size_t)m, 4, byv);
        float N = q[m * 18 / 100] + 1e-12f, pre = 0, hz = k * 16000.f / NF, low = hz < 90 ? 0 : hz > 160 ? 1 : (hz - 90) / 70;
        if (hz > 200 && hz < 4000) { voice += q[m * 9 / 10]; noise += N; }
        for (int t = 0; t < T; t++) {
            int a = t * K + k; float P = R[a] * R[a] + I[a] * I[a] + 1e-12f, r = P / N - 1;
            float xi = .95f * pre / N + .05f * (r > 0 ? r : 0); if (xi < .003f) xi = .003f;
            float w = xi / (1 + xi), u = (w > .35f ? w : .35f) * low; pre = w * w * P; R[a] *= u; I[a] *= u;
        }
    }
    for (int t = 0; t < T; t++) {
        // back to sound: the same transform with the sign of the second part turned
        for (int k = 0; k < K; k++) { re[k] = R[t * K + k]; im[k] = -I[t * K + k]; }
        for (int k = K; k < NF; k++) { re[k] = re[NF - k]; im[k] = -im[NF - k]; }
        fft(re, im);
        for (int i = 0; i < NF; i++) o[t * HOP + i] += re[i] / NF * win[i] / 2;
    }
    memcpy(y, o + NF, sizeof(float) * (size_t)n);
    free(z); free(o); free(R); free(I); free(S); free(q);
    return (float)(10 * log10((voice + 1e-9) / (noise + 1e-9)));
}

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

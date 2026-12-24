#import "Catch.h"
#include <execinfo.h>
#include <fcntl.h>
#include <signal.h>
#include <string.h>
#include <unistd.h>
#include <mach-o/dyld.h>

NSString *FSCatch(void (NS_NOESCAPE ^block)(void)) {
    @try { block(); return nil; }
    @catch (NSException *e) { return [NSString stringWithFormat:@"%@: %@", e.name, e.reason]; }
}

static int out = -1;
static void put(const char *s) { if (out >= 0) (void)write(out, s, strlen(s)); }
static void hex(unsigned long v) {
    char b[19]; b[0] = '0'; b[1] = 'x'; b[18] = 0;
    for (int i = 17; i > 1; i--) { b[i] = "0123456789abcdef"[v & 15]; v >>= 4; }
    put(b);
}
static unsigned long base;
static void stopped(int sig) {
    signal(sig, SIG_DFL);
    put("\nCRASH signal "); char n[4] = {'0' + sig / 10, '0' + sig % 10, '\n', 0}; put(n);
    put("app starts at "); hex(base); put("\n");
    void *f[64]; int k = backtrace(f, 64); if (out >= 0) backtrace_symbols_fd(f, k, out);
    raise(sig);
}
static void thrown(NSException *e) {
    NSString *s = [NSString stringWithFormat:@"\nCRASH %@: %@\n%@\n", e.name, e.reason, [e.callStackSymbols componentsJoinedByString:@"\n"]];
    put(s.UTF8String);
}
void FSWatchCrashes(const char *path) {
    out = open(path, O_WRONLY | O_CREAT | O_APPEND, 0644);
    base = (unsigned long)_dyld_get_image_header(0);
    void *warm[2]; backtrace(warm, 2);
    NSSetUncaughtExceptionHandler(&thrown);
    int s[] = {SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE};
    for (int i = 0; i < 6; i++) signal(s[i], stopped);
}

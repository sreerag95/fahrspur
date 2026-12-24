#import <Foundation/Foundation.h>
/// Runs a block and returns the reason if it throws. Apple's audio classes throw instead of returning errors.
NSString * _Nullable FSCatch(void (NS_NOESCAPE ^ _Nonnull block)(void));
/// Writes the reason and the calls into a file when the app stops by itself.
void FSWatchCrashes(const char * _Nonnull path);

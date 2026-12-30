#import "GPPrefs.h"
#import "GPMotion.h"

static double number(CFStringRef key, double fallback) {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue(key, GP_DOMAIN));
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : fallback;
}

void GPNote(CFStringRef key, NSString *text) {
    NSLog(@"[Swallow] %@: %@", key, text);
}

@implementation GPPrefs

+ (instancetype)shared {
    static GPPrefs *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [self new];
        [shared reload];
    });
    return shared;
}

- (void)reload {
    CFPreferencesAppSynchronize(GP_DOMAIN);
    self.enabled = number(CFSTR("enabled"), 1) != 0;
    self.connect = number(CFSTR("connect"), 1) != 0;
    self.pinch = number(CFSTR("pinch"), 1) != 0;
    self.hold = number(CFSTR("hold"), 0) != 0; // easy to set off by accident
    self.undo = number(CFSTR("undo"), 1) != 0;
    self.keepPlaying = number(CFSTR("keepPlaying"), 1) != 0;
    self.haptics = number(CFSTR("haptics"), 1) != 0;
    self.animation = MIN(MAX((NSInteger)number(CFSTR("animation"), 0), 0), GP_EFFECTS - 1);
    self.motion = MIN(MAX((NSInteger)number(CFSTR("motion"), GPBounce), 0), GP_MOTIONS - 1);
    self.surprise = number(CFSTR("surprise"), 0) != 0;
    self.speed = MIN(MAX(number(CFSTR("speed"), 1), 0.25), 3);
}

@end

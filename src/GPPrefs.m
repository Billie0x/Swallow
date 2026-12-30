#import "GPPrefs.h"
#import "GPMotion.h"

static double number(CFStringRef key, double fallback) {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue(key, GP_DOMAIN));
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : fallback;
}

void GPNote(CFStringRef key, NSString *text) {
    NSLog(@"[Swallow] %@: %@", key, text);
}

static NSDictionary *dictionary(id value) { return [value isKindOfClass:NSDictionary.class] ? value : @{}; }

void GPCount(NSSet<NSString *> *apps, NSInteger by) {
    if (!apps.count) return;
    NSDictionary *old = dictionary(CFBridgingRelease(CFPreferencesCopyAppValue(GP_STATS, GP_DOMAIN)));
    NSMutableDictionary *each = [dictionary(old[@"apps"]) mutableCopy];
    for (NSString *app in apps) {
        NSInteger times = [each[app] integerValue] + by;
        each[app] = times > 0 ? @(times) : nil;
    }
    NSInteger total = MAX([old[@"total"] integerValue] + (NSInteger)apps.count * by, 0);
    CFPreferencesSetAppValue(GP_STATS, (__bridge CFPropertyListRef)@{@"total": @(total), @"apps": each}, GP_DOMAIN);
    CFPreferencesAppSynchronize(GP_DOMAIN);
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
    self.spitBack = number(CFSTR("spitBack"), 1) != 0;
    self.blackHole = number(CFSTR("blackHole"), 1) != 0;
    self.colors = number(CFSTR("colors"), 1) != 0;
    self.belly = number(CFSTR("belly"), 1) != 0;
    self.sounds = number(CFSTR("sounds"), 0) != 0;
    self.perApp = dictionary(CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("perApp"), GP_DOMAIN)));
    self.animation = MIN(MAX((NSInteger)number(CFSTR("animation"), 0), 0), GP_EFFECTS - 1);
    self.motion = MIN(MAX((NSInteger)number(CFSTR("motion"), GPBounce), 0), GP_MOTIONS - 1);
    self.surprise = number(CFSTR("surprise"), 0) != 0;
    self.speed = MIN(MAX(number(CFSTR("speed"), 1), 0.25), 3);
}

@end

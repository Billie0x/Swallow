#import "GPPlayer.h"
#import <QuartzCore/QuartzCore.h>
#import "../GPPrefs.h"

NSNotificationName const GPMoved = @"GPMoved", GPChanged = @"GPChanged";

UIColor *GPAccent(void) { // Midnight
    return [UIColor colorWithRed:0.298 green:0.49 blue:1 alpha:1];
}

NSString *GPEffectName(GPEffect effect) {
    return @[@"Liquid", @"Vortex", @"Noodles", @"Pixels", @"Ink", @"Fold"][effect];
}

void GPSave(NSString *key, id value) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, GP_DOMAIN);
    CFPreferencesAppSynchronize(GP_DOMAIN);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), GP_CHANGED, NULL, NULL, YES);
}

static double stored(CFStringRef key, double fallback) {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue(key, GP_DOMAIN));
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : fallback;
}

typedef NS_ENUM(NSInteger, GPMode) { GPResting, GPGoing, GPAway, GPReturning, GPInHand };

@implementation GPPlayer {
    CADisplayLink *_link;
    CFTimeInterval _last;
    double _since, _from; // seconds in this mode; t when the finger came down
    GPMode _mode;
}

+ (instancetype)shared {
    static GPPlayer *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [self new];
        [shared load];
    });
    return shared;
}

- (void)load {
    CFPreferencesAppSynchronize(GP_DOMAIN);
    _effect = (GPEffect)MIN(MAX((NSInteger)stored(CFSTR("animation"), 0), 0), GP_EFFECTS - 1);
    _surprise = stored(CFSTR("surprise"), 0) != 0;
    _speed = stored(CFSTR("speed"), 1);
    [NSNotificationCenter.defaultCenter postNotificationName:GPMoved object:nil];
}

- (void)choose:(GPEffect)effect {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    GPSave(@"animation", @(effect));
    _effect = effect;
    if (_surprise) { // picking one means wanting that one
        _surprise = NO;
        GPSave(@"surprise", @NO);
        [NSNotificationCenter.defaultCenter postNotificationName:GPChanged object:nil];
    }
    [self play];
}

- (void)play {
    _t = 0;
    [self go:GPGoing];
}

- (void)go:(GPMode)mode {
    _mode = mode;
    _since = 0;
}

- (void)grab {
    _from = _mode == GPAway ? 1 : _t;
    [self go:GPInHand];
}

- (void)drag:(double)amount {
    if (_mode == GPInHand) _t = MIN(MAX(_from + amount, 0), 1);
}

- (void)letGo {
    if (_mode == GPInHand) [self go:_t > 0.28 ? GPGoing : GPReturning];
}

- (void)start {
    if (_link) return;
    _last = CACurrentMediaTime();
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)stop {
    [_link invalidate];
    _link = nil;
    _t = 0;
    [self go:GPResting];
}

- (void)tick {
    CFTimeInterval now = CACurrentMediaTime();
    double step = MIN(now - _last, 0.05), was = _t;
    _last = now;
    _since += step;
    double move = step * MAX(_speed, 0.25) / (GPDuration(_effect) * 1.6); // slower than in the App Switcher, to see it well
    switch (_mode) {
        case GPGoing:
            _t = MIN(_t + move, 1);
            if (_t >= 1) [self go:GPAway];
            break;
        case GPAway: if (_since > 0.55) [self go:GPReturning]; break;
        case GPReturning:
            _t = MAX(_t - move * 0.85, 0);
            if (_t <= 0) {
                [self go:GPResting];
                if (_surprise) {
                    _effect = (GPEffect)((_effect + 1 + arc4random_uniform(GP_EFFECTS - 1)) % GP_EFFECTS);
                    was = -1;
                }
            }
            break;
        case GPResting: if (_since > 1.3 && !UIAccessibilityIsReduceMotionEnabled()) [self go:GPGoing]; break;
        case GPInHand: was = -1; break;
    }
    if (_t != was) [NSNotificationCenter.defaultCenter postNotificationName:GPMoved object:nil];
}

@end
#import "GPPlayer.h"
#import <QuartzCore/QuartzCore.h>
#import "../GPPrefs.h"

NSNotificationName const GPMoved = @"GPMoved", GPChanged = @"GPChanged";

UIColor *GPAccent(void) { // Midnight
    return [UIColor colorWithRed:0.298 green:0.49 blue:1 alpha:1];
}

NSString *GPEffectName(GPEffect effect) {
    return @[@"Liquid", @"Vortex", @"Noodles", @"Pixels", @"Ink", @"Fold", @"Burn", @"Shatter", @"Genie", @"Glitch", @"Smoke"][effect];
}

NSString *GPMotionName(GPMotion motion) {
    return @[@"Smooth", @"Bounce", @"Elastic", @"Snap"][motion];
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

static const GPPose kRest = {0, 0, 1, 1};

@implementation GPPlayer {
    CADisplayLink *_link;
    CFTimeInterval _last;
    double _since, _from; // seconds in this mode; how far it was when the mode began
    GPSpring _spring;
    GPMode _mode;
}

+ (instancetype)shared {
    static GPPlayer *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [self new];
        shared->_pose = kRest;
        [shared load];
    });
    return shared;
}

- (void)load {
    CFPreferencesAppSynchronize(GP_DOMAIN);
    _effect = (GPEffect)MIN(MAX((NSInteger)stored(CFSTR("animation"), 0), 0), GP_EFFECTS - 1);
    _motion = (GPMotion)MIN(MAX((NSInteger)stored(CFSTR("motion"), GPBounce), 0), GP_MOTIONS - 1);
    _surprise = stored(CFSTR("surprise"), 0) != 0;
    [self loadColors];
    _speed = stored(CFSTR("speed"), 1);
    [NSNotificationCenter.defaultCenter postNotificationName:GPMoved object:nil];
}

- (void)loadColors { _colors = stored(CFSTR("colors"), 1) != 0; }

- (void)choose:(GPEffect)effect {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    GPSave(@"animation", @(effect));
    _effect = effect;
    if (_surprise) { // picking one means wanting that one
        _surprise = NO;
        GPSave(@"surprise", @NO);
    }
    [self play];
}

- (void)another { // never the same twice
    _effect = (GPEffect)((_effect + 1 + arc4random_uniform(GP_EFFECTS - 1)) % GP_EFFECTS);
}

- (void)setSurprise:(BOOL)surprise {
    GPSave(@"surprise", @(surprise));
    [self load]; // the chosen one, if it is off again
    if (surprise) [self another];
    [self play];
}

- (void)setMotion:(GPMotion)motion {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    GPSave(@"motion", @(motion));
    _motion = motion;
    [self play];
}

- (double)bulge { return _spring.bulge; }

- (void)play {
    _pose = kRest;
    [self go:GPGoing];
}

- (void)go:(GPMode)mode {
    _mode = mode;
    _since = 0;
    _from = _pose.t;
}

- (void)grab {
    [self go:GPInHand];
}

- (void)drag:(double)amount {
    if (_mode == GPInHand) _pose = (GPPose){MIN(MAX(_from + amount, 0), 1), 0, 1, 1};
}

- (void)letGo {
    if (_mode == GPInHand) [self go:_pose.t > 0.28 ? GPGoing : GPReturning];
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
    _pose = kRest;
    _spring = (GPSpring){0, 0};
    [self go:GPResting];
}

- (void)tick {
    CFTimeInterval now = CACurrentMediaTime();
    double step = MIN(now - _last, 0.05), was = _pose.t;
    _last = now;
    _since += step;
    BOOL moved = _mode == GPGoing || _mode == GPReturning || _mode == GPInHand;
    if (_mode == GPGoing || _mode == GPReturning) {
        BOOL back = _mode == GPReturning;
        double done = back ? 1 - _from : _from;
        double p = _since * MAX(_speed, 0.25) / (GPSeconds(_motion, _effect, back, done) * 1.6); // slower than in the App Switcher, to see it well
        _pose = GPPoseAt(_motion, _effect, back, done, p);
        if (p >= 1) [self go:back ? GPResting : GPAway];
        if (p >= 1 && back && _surprise) [self another];
    } else if (_mode == GPAway) {
        if (_since > 0.7) [self go:GPReturning];
    } else if (_mode == GPResting) {
        if (_since > 1.3 && !UIAccessibilityIsReduceMotionEnabled()) [self go:GPGoing];
    }
    double arrival = MAX(GPArrival(_effect), 0.45), t = _pose.t; // seen from this far, the island shouldn't move before the card is there
    if ((was < arrival) != (t < arrival)) GPSpringKick(&_spring, _motion);
    GPSpringStep(&_spring, _motion, t > arrival && t < 1 ? 1 : 0, step);
    moved |= fabs(_spring.bulge) > 0.005 || fabs(_spring.speed) > 0.05;
    if (moved) [NSNotificationCenter.defaultCenter postNotificationName:GPMoved object:nil];
}

@end
#import "GPStage.h"
#import <QuartzCore/QuartzCore.h>
#import "GPFigure.h"
#import "GPMotion.h"
#import "GPPrefs.h"
#import "GPSound.h"
#import "GPColor.h"

static const CFTimeInterval kStagger = 0.075, kPhoneGap = 0.09;
static const int kFull = 3; // cards that make it burp

static CGFloat displayCorner(void) {
    static CGFloat corner;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        @try { corner = [[UIScreen.mainScreen valueForKey:@"_displayCornerRadius"] doubleValue]; }
        @catch (NSException *e) { corner = 0; }
    });
    return corner;
}

typedef NS_ENUM(NSInteger, GPKind) { GPKindIsland, GPKindNotch, GPKindPlain };

// Phones are told apart by the roundness of the screen, since SpringBoard's own windows report no safe area.
static GPKind kind(void) {
    CGFloat corner = displayCorner();
    if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad || corner < 30) return GPKindPlain;
    return corner > 54 ? GPKindIsland : GPKindNotch;
}

// Where the cards go. Phones without an island or notch get a small drop at the top edge.
static CGRect island(CGSize screen) {
    CGFloat middle = screen.width / 2;
    switch (kind()) {
        case GPKindIsland: {
            CGFloat y = displayCorner() < 60 ? 11.3 : screen.width > 415 && screen.width < 425 ? 20 : 14; // iPhone Air sits lower
            return CGRectMake(middle - 63, y, 126, 37.3);
        }
        case GPKindNotch: return CGRectMake(middle - 80, -18, 160, 48);
        case GPKindPlain: return CGRectMake(middle - 60, 8, 120, 32);
    }
}

@implementation GPCard

+ (CGRect)frameOfView:(UIView *)view {
    return [view.window convertRect:[view convertRect:view.bounds toView:nil] toWindow:nil];
}

+ (instancetype)cardOfView:(UIView *)view {
    if (!view.window || view.bounds.size.width < 40 || view.bounds.size.height < 40) return nil;
    CGRect frame = [self frameOfView:view];
    if (!CGRectIntersectsRect(frame, view.window.screen.bounds)) return nil;
    UIView *picture = [view snapshotViewAfterScreenUpdates:NO];
    if (!picture) { // the slower way
        UIImage *image = [[[UIGraphicsImageRenderer alloc] initWithSize:view.bounds.size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [view drawViewHierarchyInRect:view.bounds afterScreenUpdates:NO];
        }];
        picture = [[UIImageView alloc] initWithImage:image];
    }
    GPCard *card = [self new];
    card.picture = picture;
    card.frame = frame;
    card.view = view;
    return card;
}

// Where the real card is on the screen right now, also in the middle of an animation
- (CGRect)liveFrame {
    UIView *view = self.view;
    UIWindow *window = view.window;
    if (!window) return self.frame;
    CALayer *shown = view.layer.presentationLayer, *root = window.layer.presentationLayer;
    CGRect r = shown && root ? [window convertRect:[shown convertRect:shown.bounds toLayer:root] toWindow:nil] : [GPCard frameOfView:view];
    BOOL usable = isfinite(r.origin.x) && isfinite(r.origin.y) && r.size.width > 40 && r.size.height > 40 && r.size.height < 1e4;
    return usable ? r : self.frame;
}

@end

#pragma mark - One card

@interface GPDrop : GPFigure
@property (nonatomic) CFTimeInterval start, duration;
@property (nonatomic) BOOL reversed, thumped, finished;
@property (nonatomic) GPMotion motion;
@property (nonatomic) double from;          // how far it was when let go
@property (nonatomic) int place, count;     // on its orbit
@property (nonatomic) double end;           // when the last one is in, on Black hole's clock
@property (nonatomic) BOOL hole, sounded, inHole; // inHole: was already circling in the hand
@property (nonatomic) BOOL held, relaxing; // in the hand; on the way back to a plain card
@property (nonatomic) double pull, goal;   // how far it is stretched, and should be
@property (nonatomic, copy) void (^done)(void);
@property (nonatomic, strong) GPCard *source;
@end

@implementation GPDrop {
    CGRect _rest; // where the card is without the motion
}

- (instancetype)initWithCard:(GPCard *)card island:(CGRect)island bounds:(CGRect)bounds effect:(GPEffect)effect {
    CGRect f = card.frame;
    CGFloat corner = MAX(displayCorner(), 24) * MIN(f.size.width / MIN(bounds.size.width, bounds.size.height), 1);
    self = [super initWithPicture:card.picture back:[UIColor colorWithWhite:0.93 alpha:1] card:f island:island corner:corner effect:effect bounds:bounds];
    if (!self) return nil;
    _source = card;
    _rest = f;
    return self;
}

- (void)follow {
    self.card = _rest = _source.liveFrame;
    if (self.hole) [self orbitAt:self.pull / GP_HELD * GP_REACH];
}

- (GPRect)orbitAt:(double)seconds {
    CGRect i = [GPStage islandIn:self.bounds.size];
    GPOrbit at = GPOrbitAt((GPRect){_rest.origin.x, _rest.origin.y, _rest.size.width, _rest.size.height},
        (GPRect){i.origin.x, i.origin.y, i.size.width, i.size.height}, MIN(self.bounds.size.width, self.bounds.size.height), self.place, self.count, seconds);
    self.card = CGRectMake(at.card.x, at.card.y, at.card.w, at.card.h);
    self.layer.zPosition = at.depth * 4 - self.place * 0.01; // those in front cover the others; the island is above all
    return at.card;
}

- (double)plungeTime { return GPSeconds(self.motion, self.effect, NO, 0) * 0.75; }

// Black hole, `gone` seconds after it began. Returns how far it is.
- (double)circle:(double)gone {
    double own = GPPlunge(self.place) + self.plungeTime, now;
    if (self.reversed) {
        now = self.end - gone;
        if (now <= 0) { // back in its place
            double settle = GPSettle(self.motion), s = settle > 0 ? -now / settle : 1;
            self.finished = s >= 1;
            GPRect r = GPPosed((GPRect){_rest.origin.x, _rest.origin.y, _rest.size.width, _rest.size.height}, GPSettleAt(self.motion, s));
            self.card = CGRectMake(r.x, r.y, r.w, r.h);
            return 0;
        }
    } else {
        now = gone + (self.inHole ? self.from / GP_HELD * GP_REACH : 0);
        self.finished = now >= own;
    }
    GPRect orbit = [self orbitAt:now];
    GPPose pose = GPPoseAt(self.motion, self.effect, NO, 0, (now - GPPlunge(self.place)) / self.plungeTime);
    GPRect r = GPPosed(orbit, pose);
    self.card = CGRectMake(r.x, r.y, r.w, r.h);
    double stretched = self.inHole || self.reversed ? 0 : self.from * MAX(1 - gone / 0.25, 0); // it was stuck to the island in the hand
    return MAX(pose.t, stretched);
}

// Returns how far it is.
- (double)poseAt:(double)p {
    GPPose pose = GPPoseAt(self.motion, self.effect, self.reversed, self.from, p);
    GPRect r = GPPosed((GPRect){_rest.origin.x, _rest.origin.y, _rest.size.width, _rest.size.height}, pose);
    self.card = CGRectMake(r.x, r.y, r.w, r.h);
    return pose.t;
}

@end

#pragma mark - The stage

@interface GPWindow : UIWindow
@end
@implementation GPWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event { return nil; } // touches go to what's below
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)_canBecomeKeyWindow { return NO; }
- (BOOL)_canAffectStatusBarAppearance { return NO; }
@end

// iOS draws its own island above everything. While that shows something (a recording, music) it has a gray rim, and
// what grows behind it would look like a second island. So the real one grows along.
static NSArray<UIWindow *> *realIslands(void) {
    NSMutableArray *found = [NSMutableArray new];
    if (kind() != GPKindIsland) return found;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in [(UIWindowScene *)scene windows]) {
            if ([NSStringFromClass(window.class) isEqualToString:@"SBSystemApertureWindow"]) [found addObject:window];
        }
    }
    return found;
}

static void growReal(NSArray<UIWindow *> *windows, CGRect rest, CGRect now) {
    CGFloat taller = now.size.height - rest.size.height;
    BOOL same = fabs(taller) < 0.05 && fabs(now.size.width - rest.size.width) < 0.05;
    CGFloat x = 1 + (now.size.width / rest.size.width - 1) * 0.5; // it is wider already when it shows something
    CGFloat y = 1 + (taller + MIN(MAX(taller, 0), 1.5)) / rest.size.height; // a little past ours, which stays hidden
    for (UIWindow *window in windows) {
        CGRect b = window.bounds;
        CGPoint middle = CGPointMake(CGRectGetMidX(b) + window.frame.origin.x, CGRectGetMidY(b) + window.frame.origin.y);
        CATransform3D t = CATransform3DMakeScale(x, y, 1); // around the middle of its top edge
        t.m41 = (1 - x) * (CGRectGetMidX(rest) - middle.x);
        t.m42 = (1 - y) * (rest.origin.y - middle.y);
        window.layer.sublayerTransform = same ? CATransform3DIdentity : t;
    }
}

@implementation GPStage {
    GPWindow *_window;
    NSArray<UIWindow *> *_real;    CAShapeLayer *_island;
    CADisplayLink *_link;
    NSMutableArray<GPDrop *> *_drops;
    CFTimeInterval _last;
    GPSpring _spring;
    double _shown; // of the drop on phones without an island
    void (^_back)(void);
    GPEffect _effect; // of the cards that went last, without one of their own
    int _belly;       // cards eaten
    double _fat;      // how much of it shows
    CFTimeInterval _fed, _burped;
    BOOL _pressed;
}

+ (instancetype)shared {
    static GPStage *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

- (instancetype)init {
    if ((self = [super init])) _drops = [NSMutableArray new];
    return self;
}

// Before cards start moving
- (void)chooseEffect {
    GPPrefs *prefs = GPPrefs.shared;
    if (prefs.surprise) _effect = (GPEffect)((_effect + 1 + arc4random_uniform(GP_EFFECTS - 1)) % GP_EFFECTS); // never the same twice
    else _effect = (GPEffect)prefs.animation;
}

+ (CGRect)islandIn:(CGSize)screen { return island(screen); }

- (void)openInScene:(UIWindowScene *)scene {
    if (!_window || (scene && _window.windowScene != scene && !_drops.count)) {
        _window.hidden = YES;
        _window = scene ? [[GPWindow alloc] initWithWindowScene:scene] : [[GPWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
        _window.windowLevel = UIWindowLevelStatusBar + 20;
        _window.backgroundColor = UIColor.clearColor;
        _window.userInteractionEnabled = NO;
        _island = [CAShapeLayer layer];
        _island.fillColor = UIColor.blackColor.CGColor;
        _island.zPosition = 10;
        [_window.layer addSublayer:_island];
    }
    _window.frame = scene ? scene.coordinateSpace.bounds : UIScreen.mainScreen.bounds;
    _window.hidden = NO;
    if (_link) return;
    _real = realIslands();
    _last = CACurrentMediaTime();
    _spring = (GPSpring){0, 0};
    _shown = 0;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

// Puts them on the stage, each below the one before.
- (NSArray<GPDrop *> *)add:(NSArray<GPCard *> *)cards below:(GPDrop *)above {
    NSMutableArray *added = [NSMutableArray new];
    for (GPCard *card in cards) {
        if (!card.effect) {
            id own = card.bundle ? GPPrefs.shared.perApp[card.bundle] : nil;
            NSInteger effect = [own respondsToSelector:@selector(integerValue)] ? [own integerValue] : -1;
            card.effect = effect >= 0 && effect < GP_EFFECTS ? @(effect) : @(_effect);
        }
        GPDrop *drop = [[GPDrop alloc] initWithCard:card island:island(_window.bounds.size) bounds:_window.bounds effect:(GPEffect)card.effect.intValue];
        if (GPPrefs.shared.colors) drop.tint = GPAppColor(card.bundle);
        if (above) [_window insertSubview:drop belowSubview:above];
        else [_window addSubview:drop];
        above = drop;
        [added addObject:drop];
        [_drops addObject:drop];
    }
    return added;
}

- (void)send:(NSArray<GPDrop *> *)drops done:(void (^)(void))done {
    if (!drops.count) {
        if (done) done();
        return;
    }
    double speed = GPPrefs.shared.speed;
    CFTimeInterval start = CACurrentMediaTime();
    for (GPDrop *drop in drops) {
        drop.motion = (GPMotion)GPPrefs.shared.motion;
        drop.from = drop.pull;
        drop.duration = GPSeconds(drop.motion, drop.effect, NO, drop.from) / speed;
        drop.start = start;
        start += kStagger / speed;
    }
    [self when:drops done:done];
    [self draw:CACurrentMediaTime()];
}

// The animations differ in length, so the last to start may not be the last to end.
- (void)when:(NSArray<GPDrop *> *)drops done:(void (^)(void))done {
    __block NSUInteger left = drops.count;
    if (done) for (GPDrop *drop in drops) drop.done = ^{ if (!--left) done(); };
}

- (void)placeOnOrbit:(NSArray<GPDrop *> *)drops {
    [drops enumerateObjectsUsingBlock:^(GPDrop *drop, NSUInteger i, BOOL *stop) {
        drop.hole = YES;
        drop.place = (int)i;
        drop.count = (int)drops.count;
    }];
}

- (void)swallow:(NSArray<GPCard *> *)cards inScene:(UIWindowScene *)scene done:(void (^)(void))done {
    if (cards.count) [self openInScene:scene];
    if (!self.held.count) [self chooseEffect];
    [self send:[self add:cards below:nil] done:done];
}

- (void)pour:(NSArray<GPCard *> *)cards inScene:(UIWindowScene *)scene landed:(void (^)(NSUInteger))landed {
    [self openInScene:scene];
    for (GPCard *card in cards) card.frame = card.view.window ? [GPCard frameOfView:card.view] : card.frame; // it may have moved
    NSArray<GPDrop *> *drops = [self add:cards below:nil];
    double speed = GPPrefs.shared.speed;
    CFTimeInterval start = CACurrentMediaTime() + kPhoneGap; // the island bulges first
    BOOL hole = cards.firstObject.hole;
    double end = 0;
    if (hole) {
        [self placeOnOrbit:drops];
        for (GPDrop *drop in drops) {
            drop.motion = (GPMotion)GPPrefs.shared.motion;
            end = MAX(end, GPPlunge(drop.place) + drop.plungeTime);
        }
    }
    [drops enumerateObjectsWithOptions:NSEnumerationReverse usingBlock:^(GPDrop *drop, NSUInteger i, BOOL *stop) {
        drop.reversed = YES;
        drop.end = end;
        drop.start = start + (hole ? 0 : (drops.count - 1 - i) * kStagger / speed); // the front one lands last, on top
        drop.motion = (GPMotion)GPPrefs.shared.motion;
        drop.duration = GPSeconds(drop.motion, drop.effect, YES, 0) / speed;
        drop.done = ^{ landed(i); };
    }];
    [self draw:CACurrentMediaTime()];
}

#pragma mark In the hand

- (NSArray<GPDrop *> *)held {
    NSMutableArray *held = [NSMutableArray new];
    for (GPDrop *drop in _drops) if (drop.held) [held addObject:drop];
    return held;
}

- (void)hold:(NSArray<GPCard *> *)cards all:(BOOL)all inScene:(UIWindowScene *)scene {
    [self dropHeld];
    [self openInScene:scene];
    [self chooseEffect];
    NSArray<GPDrop *> *drops = [self add:cards below:nil];
    for (GPDrop *drop in drops) drop.held = YES;
    if (all && GPPrefs.shared.blackHole) {
        [self placeOnOrbit:drops];
        for (GPDrop *drop in drops) drop.inHole = YES;
    }
    [self draw:CACurrentMediaTime()];
}

- (void)pull:(double)amount {
    _back = nil;
    for (GPDrop *drop in self.held) {
        drop.relaxing = NO;
        drop.goal = MIN(MAX(amount, 0), 1) * GP_HELD;
    }
}

- (void)letGo:(void (^)(void))back {
    _back = [back copy]; // called by the next tick at the latest
    for (GPDrop *drop in self.held) {
        drop.relaxing = YES;
        drop.goal = 0;
    }
}

- (void)dropHeld {
    _back = nil;
    for (GPDrop *drop in self.held) {
        [drop removeFromSuperview];
        [_drops removeObject:drop];
    }
}

- (void)swallowHeldAnd:(NSArray<GPCard *> *)others all:(BOOL)all inScene:(UIWindowScene *)scene done:(void (^)(void))done {
    NSArray<GPDrop *> *held = self.held;
    _back = nil;
    for (GPDrop *drop in held) drop.held = drop.relaxing = drop.thumped = NO;
    if (held.count || others.count) [self openInScene:scene];
    if (!held.count) [self chooseEffect];
    NSArray<GPDrop *> *drops = [held arrayByAddingObjectsFromArray:[self add:others below:held.lastObject]];
    if (!all || !GPPrefs.shared.blackHole) {
        [self send:drops done:done];
        return;
    }
    if (!drops.count) {
        if (done) done();
        return;
    }
    [self placeOnOrbit:drops];
    double speed = GPPrefs.shared.speed;
    CFTimeInterval start = CACurrentMediaTime();
    for (GPDrop *drop in drops) {
        drop.source.hole = YES;
        drop.motion = (GPMotion)GPPrefs.shared.motion;
        drop.from = drop.pull;
        drop.start = start;
        drop.duration = 1 / speed;
    }
    [self when:drops done:done];
    [self draw:CACurrentMediaTime()];
}

- (void)tick {
    CFTimeInterval now = CACurrentMediaTime();
    [self draw:now];
    for (GPDrop *drop in _drops.copy) {
        if (!drop.finished) continue;
        [_drops removeObject:drop];
        if (!drop.held) {
            _belly = GPPrefs.shared.belly ? MAX(_belly + (drop.reversed ? -1 : 1), 0) : 0;
            _fed = now;
        }
        if (drop.reversed) {
            [UIView animateWithDuration:0.2 delay:0.05 options:UIViewAnimationOptionCurveEaseOut
                animations:^{ drop.alpha = 0; } completion:^(BOOL finished) { [drop removeFromSuperview]; [self closeIfIdle]; }];
        } else {
            [drop removeFromSuperview];
        }
        if (drop.done) drop.done();
    }
    void (^back)(void) = _back;
    if (back && !self.held.count) {
        _back = nil;
        back();
    }
    [self closeIfIdle];
}

- (void)closeIfIdle {
    if (_drops.count || _belly || _pressed || _fat > 0.01 || fabs(_spring.bulge) > 0.01 || fabs(_spring.speed) > 0.05 || (kind() == GPKindPlain && _shown > 0.01)) return;
    [_link invalidate];
    _link = nil;
    growReal(_real, CGRectMake(0, 0, 1, 1), CGRectMake(0, 0, 1, 1)); // as iOS made it
    _real = nil;
    BOOL fading = NO;
    for (UIView *view in _window.subviews) fading |= [view isKindOfClass:GPDrop.class];
    if (!fading) _window.hidden = YES;
}

- (void)press:(BOOL)pressed inScene:(UIWindowScene *)scene {
    _pressed = pressed;
    if (pressed) [self openInScene:scene];
}

- (void)digest {
    if (_belly && _belly < kFull) _belly = 0; // a full one still burps
}

- (void)burpAt:(CFTimeInterval)now {
    _belly = 0;
    _burped = now;
    _spring.speed = 34;
    GPPlay(GP_BURP);
    if (GPPrefs.shared.haptics) [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleRigid] impactOccurred];
    GPNote(CFSTR("belly"), @"burped");
}

- (void)draw:(CFTimeInterval)now {
    double step = MIN(MAX(now - _last, 0), 0.05);
    _last = now;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    BOOL full = NO;
    GPMotion motion = (GPMotion)GPPrefs.shared.motion;
    for (GPDrop *drop in _drops) {
        double t;
        if (drop.held) {
            drop.pull += (drop.goal - drop.pull) * (1 - exp(-step * (drop.relaxing ? 14 : 26)));
            if (drop.relaxing && drop.pull < 0.004) {
                drop.pull = 0;
                drop.finished = YES;
            }
            t = drop.pull;
            [drop follow];
            if (t < 0.2) drop.thumped = NO; // so it is felt again the next time it sticks
        } else if (drop.hole) {
            t = [drop circle:MAX(now - drop.start, 0) * GPPrefs.shared.speed];
        } else {
            double p = (now - drop.start) / drop.duration;
            drop.finished = p >= 1;
            t = [drop poseAt:p];
        }
        [drop show:t];
        if (!drop.held && !drop.sounded && !drop.reversed && now >= drop.start && (!drop.hole || t > 0.02)) {
            drop.sounded = YES;
            GPPlay(drop.effect);
        }
        double arrival = GPArrival(drop.effect);
        full |= t > arrival && !drop.finished;
        if (!drop.thumped && (drop.reversed ? t < MAX(arrival, 0.7) : t > arrival + 0.03)) {
            drop.thumped = YES;
            GPSpringKick(&_spring, motion);
            [self thump];
            if (drop.reversed) GPPlay(GP_POP);
        }
    }

    if (_belly && !_drops.count) {
        if (_belly >= kFull && now - _fed > 0.7) [self burpAt:now];
        else if (now - _fed > 6) _belly = 0;
    }
    _fat += (MIN(_belly, 6) / 6.0 - _fat) * (1 - exp(-step * (_belly ? 9 : 16)));
    GPSpringStep(&_spring, now - _burped < 1.2 ? GPElastic : motion, full || _pressed ? 1 : 0, step);
    _shown += ((_drops.count || _belly || _pressed ? 1 : 0) - _shown) * (1 - exp(-step * 28));

    CGRect rest = island(_window.bounds.size), at = rest;
    at = CGRectInset(at, -at.size.width * 0.05 * _spring.bulge, 0);
    at.size.height *= 1 + 0.16 * _spring.bulge;
    at = CGRectInset(at, -34 * _fat, 0);
    at.size.height += 24 * _fat;
    if (kind() == GPKindPlain) at.origin.y -= (1 - _shown) * (CGRectGetMaxY(at) + 2);
    CGFloat round = MIN(at.size.height, at.size.width) / 2;
    if (kind() == GPKindNotch) round = MIN(round, 20);
    CGPathRef path = CGPathCreateWithRoundedRect(at, MAX(round, 0), MAX(round, 0), NULL);
    _island.path = path;
    CGPathRelease(path);
    growReal(_real, rest, at);

    [CATransaction commit];
}

- (void)thump {
    if (!GPPrefs.shared.haptics) return;
    static UIImpactFeedbackGenerator *generator;
    if (!generator) generator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft];
    [generator impactOccurred];
    [generator prepare];
}

@end

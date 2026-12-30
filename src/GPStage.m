#import "GPStage.h"
#import <QuartzCore/QuartzCore.h>
#import "GPFigure.h"
#import "GPMotion.h"
#import "GPPrefs.h"

static const CFTimeInterval kStagger = 0.075, kPhoneGap = 0.09;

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
@property (nonatomic) BOOL held, relaxing; // in the hand; on the way back to a plain card
@property (nonatomic) double pull, goal;   // how far it is stretched, and should be
@property (nonatomic, copy) void (^done)(void);
@end

@implementation GPDrop {
    GPCard *_source;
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

@implementation GPStage {
    GPWindow *_window;
    CAShapeLayer *_island;
    CADisplayLink *_link;
    NSMutableArray<GPDrop *> *_drops;
    CFTimeInterval _last;
    GPSpring _spring;
    double _shown; // of the drop on phones without an island
    void (^_back)(void);
    GPEffect _effect; // of the cards that went last, which is also how they come back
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
        GPDrop *drop = [[GPDrop alloc] initWithCard:card island:island(_window.bounds.size) bounds:_window.bounds effect:_effect];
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
    drops.lastObject.done = done;
    [self draw:CACurrentMediaTime()];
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
    [drops enumerateObjectsWithOptions:NSEnumerationReverse usingBlock:^(GPDrop *drop, NSUInteger i, BOOL *stop) {
        drop.reversed = YES;
        drop.start = start + (drops.count - 1 - i) * kStagger / speed; // the front one lands last, on top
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

- (void)hold:(NSArray<GPCard *> *)cards inScene:(UIWindowScene *)scene {
    [self dropHeld];
    [self openInScene:scene];
    [self chooseEffect];
    for (GPDrop *drop in [self add:cards below:nil]) drop.held = YES;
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

- (void)swallowHeldAnd:(NSArray<GPCard *> *)others inScene:(UIWindowScene *)scene done:(void (^)(void))done {
    NSArray<GPDrop *> *held = self.held;
    _back = nil;
    for (GPDrop *drop in held) drop.held = drop.relaxing = drop.thumped = NO;
    if (held.count || others.count) [self openInScene:scene];
    if (!held.count) [self chooseEffect];
    [self send:[held arrayByAddingObjectsFromArray:[self add:others below:held.lastObject]] done:done];
}

- (void)tick {
    CFTimeInterval now = CACurrentMediaTime();
    [self draw:now];
    for (GPDrop *drop in _drops.copy) {
        if (!drop.finished) continue;
        [_drops removeObject:drop];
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
    if (_drops.count || fabs(_spring.bulge) > 0.01 || fabs(_spring.speed) > 0.05 || (kind() == GPKindPlain && _shown > 0.01)) return;
    [_link invalidate];
    _link = nil;
    BOOL fading = NO;
    for (UIView *view in _window.subviews) fading |= [view isKindOfClass:GPDrop.class];
    if (!fading) _window.hidden = YES;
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
        } else {
            double p = (now - drop.start) / drop.duration;
            drop.finished = p >= 1;
            t = [drop poseAt:p];
        }
        [drop show:t];
        double arrival = GPArrival(drop.effect);
        full |= t > arrival && !drop.finished;
        if (!drop.thumped && (drop.reversed ? t < MAX(arrival, 0.7) : t > arrival + 0.03)) {
            drop.thumped = YES;
            GPSpringKick(&_spring, motion);
            [self thump];
        }
    }

    GPSpringStep(&_spring, motion, full ? 1 : 0, step);
    _shown += ((_drops.count ? 1 : 0) - _shown) * (1 - exp(-step * 28));

    CGRect at = island(_window.bounds.size);
    at = CGRectInset(at, -at.size.width * 0.05 * _spring.bulge, 0);
    at.size.height *= 1 + 0.16 * _spring.bulge;
    if (kind() == GPKindPlain) at.origin.y -= (1 - _shown) * (CGRectGetMaxY(at) + 2);
    CGFloat round = MIN(at.size.height, at.size.width) / 2;
    if (kind() == GPKindNotch) round = MIN(round, 20);
    CGPathRef path = CGPathCreateWithRoundedRect(at, MAX(round, 0), MAX(round, 0), NULL);
    _island.path = path;
    CGPathRelease(path);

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

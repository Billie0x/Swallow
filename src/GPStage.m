#import "GPStage.h"
#import <QuartzCore/QuartzCore.h>
#import "GPPrefs.h"
#import "GPShape.h"

// Private parts of QuartzCore, the same from iOS 15 to 26.
typedef struct { CGFloat x, y, z; } GPPoint3D;
typedef struct { CGPoint from; GPPoint3D to; } GPMeshVertex;
typedef struct { unsigned int indices[4]; float w[4]; } GPMeshFace;

@interface CAMeshTransform : NSObject
+ (instancetype)meshTransformWithVertexCount:(NSUInteger)vertexCount vertices:(const GPMeshVertex *)vertices
    faceCount:(NSUInteger)faceCount faces:(const GPMeshFace *)faces depthNormalization:(NSString *)normalization;
@end

@interface CALayer (GPPrivate)
@property (copy) CAMeshTransform *meshTransform;
@end

static const CFTimeInterval kSwallowTime = 0.32, kPourTime = 0.42, kStagger = 0.075, kPhoneGap = 0.09;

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

@interface GPDrop : UIView
@property (nonatomic) CFTimeInterval start, duration;
@property (nonatomic) BOOL reversed, thumped, finished;
@property (nonatomic) BOOL held, relaxing; // in the hand; on the way back to a plain card
@property (nonatomic) double pull, goal;   // how far it is stretched, and should be
@property (nonatomic, copy) void (^done)(void);
@end

@implementation GPDrop {
    UIView *_warped;
    CAShapeLayer *_outline;
    CAGradientLayer *_shade;
    GPCard *_source;
    CGRect _card;
    GPSetup _setup;
}

- (instancetype)initWithCard:(GPCard *)card island:(CGRect)island bounds:(CGRect)bounds {
    if (!(self = [super initWithFrame:bounds])) return nil;
    _source = card;
    CGRect f = _card = card.frame;
    CGFloat corner = MAX(displayCorner(), 24) * MIN(f.size.width / MIN(bounds.size.width, bounds.size.height), 1);
    _setup = (GPSetup){{f.origin.x, f.origin.y, f.size.width, f.size.height},
                       {island.origin.x, island.origin.y, island.size.width, island.size.height}, corner};

    _warped = [[UIView alloc] initWithFrame:f];
    card.picture.frame = _warped.bounds;
    [_warped addSubview:card.picture];
    [self addSubview:_warped];

    _shade = [CAGradientLayer layer];
    _shade.locations = @[@0, @0.35, @1];
    [self.layer addSublayer:_shade];

    _outline = [CAShapeLayer layer];
    self.layer.mask = _outline;
    return self;
}

- (void)follow {
    CGRect f = _source.liveFrame;
    _setup.card = (GPRect){f.origin.x, f.origin.y, f.size.width, f.size.height};
}

- (void)show:(double)t {
    GPShape shape = GPShapeAt(&_setup, t);

    GPPoint edge[GP_OUTLINE_POINTS];
    GPOutline(&_setup, &shape, edge);
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, edge[0].x, edge[0].y);
    for (int i = 1; i < GP_OUTLINE_POINTS; i++) CGPathAddLineToPoint(path, NULL, edge[i].x, edge[i].y);
    CGPathCloseSubpath(path);
    _outline.path = path;
    CGPathRelease(path);

    [self bend:&shape];

    _shade.frame = CGRectMake(0, shape.top, self.bounds.size.width, shape.bottom - shape.top);
    double middle = shape.darkBottom + (shape.darkTop - shape.darkBottom) * 0.25;
    _shade.colors = @[(id)[UIColor colorWithWhite:0 alpha:shape.darkTop].CGColor,
                      (id)[UIColor colorWithWhite:0 alpha:middle].CGColor,
                      (id)[UIColor colorWithWhite:0 alpha:shape.darkBottom].CGColor];
}

- (void)bend:(const GPShape *)shape {
    static Class mesh;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        mesh = NSClassFromString(@"CAMeshTransform");
        if (![mesh respondsToSelector:@selector(meshTransformWithVertexCount:vertices:faceCount:faces:depthNormalization:)] ||
            ![CALayer instancesRespondToSelector:@selector(setMeshTransform:)]) mesh = nil;
    });
    if (!mesh) { // without it the picture only gets smaller, and the outline still bends
        _warped.frame = CGRectMake(shape->bodyX - shape->body, shape->top, shape->body * 2, shape->bottom - shape->top);
        _warped.subviews.firstObject.frame = _warped.bounds;
        return;
    }

    enum { kVertices = (GP_ROWS + 1) * (GP_COLS + 1), kFaces = GP_ROWS * GP_COLS };
    GPPoint grid[kVertices];
    GPGrid(shape, grid);
    GPMeshVertex vertices[kVertices];
    for (int i = 0; i < kVertices; i++) {
        vertices[i].from = CGPointMake((CGFloat)(i % (GP_COLS + 1)) / GP_COLS, (CGFloat)(i / (GP_COLS + 1)) / GP_ROWS);
        vertices[i].to = (GPPoint3D){(grid[i].x - _card.origin.x) / _card.size.width, (grid[i].y - _card.origin.y) / _card.size.height, 0};
    }
    GPMeshFace faces[kFaces];
    for (int i = 0; i < kFaces; i++) {
        unsigned int a = (unsigned int)(i / GP_COLS * (GP_COLS + 1) + i % GP_COLS), below = a + GP_COLS + 1;
        faces[i] = (GPMeshFace){{a, a + 1, below + 1, below}, {0, 0, 0, 0}};
    }
    _warped.layer.meshTransform = [mesh meshTransformWithVertexCount:kVertices vertices:vertices
        faceCount:kFaces faces:faces depthNormalization:@"none"];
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
    double _bulge, _bulgeSpeed; // a spring: 0 = the island at rest, 1 = mouth full
    double _shown;              // of the drop on phones without an island
    void (^_back)(void);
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
    _bulge = _bulgeSpeed = _shown = 0;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

// Puts them on the stage, each below the one before.
- (NSArray<GPDrop *> *)add:(NSArray<GPCard *> *)cards below:(GPDrop *)above {
    NSMutableArray *added = [NSMutableArray new];
    for (GPCard *card in cards) {
        GPDrop *drop = [[GPDrop alloc] initWithCard:card island:island(_window.bounds.size) bounds:_window.bounds];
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
        drop.duration = kSwallowTime / speed;
        drop.start = start - drop.pull * drop.duration;
        start += kStagger / speed;
    }
    drops.lastObject.done = done;
    [self draw:CACurrentMediaTime()];
}

- (void)swallow:(NSArray<GPCard *> *)cards inScene:(UIWindowScene *)scene done:(void (^)(void))done {
    if (cards.count) [self openInScene:scene];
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
        drop.duration = kPourTime / speed;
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
    if (_drops.count || fabs(_bulge) > 0.01 || fabs(_bulgeSpeed) > 0.05 || (kind() == GPKindPlain && _shown > 0.01)) return;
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
            t = (now - drop.start) / drop.duration;
            drop.finished = t >= 1;
            t = MIN(MAX(t, 0), 1);
            t = drop.reversed ? (1 - t) * (1 - t * 0.35) : MAX(t, drop.pull); // slower as it lands; goes on from the hand
        }
        [drop show:t];
        full |= t > 0.25 && !drop.finished;
        if (!drop.thumped && (drop.reversed ? t < 0.7 : t > 0.28)) {
            drop.thumped = YES;
            [self thump];
        }
    }

    double goal = full ? 1 : 0;
    for (double left = step; left > 0; left -= 1 / 240.0) { // small steps keep the spring steady at any frame rate
        double dt = MIN(left, 1 / 240.0);
        _bulgeSpeed += (700 * (goal - _bulge) - 30 * _bulgeSpeed) * dt;
        _bulge += _bulgeSpeed * dt;
    }
    _shown += ((_drops.count ? 1 : 0) - _shown) * (1 - exp(-step * 28));

    CGRect at = island(_window.bounds.size);
    at = CGRectInset(at, -at.size.width * 0.05 * _bulge, 0);
    at.size.height *= 1 + 0.16 * _bulge;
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

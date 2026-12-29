#import "GPHeaderView.h"
#import <QuartzCore/QuartzCore.h>
#import "../src/GPShape.h"

UIColor *GPAccent(void) {
    return [UIColor colorWithRed:0.45 green:0.27 blue:1 alpha:1];
}

static UIColor *rgb(double r, double g, double b) { return [UIColor colorWithRed:r green:g blue:b alpha:1]; }

static UILabel *makeLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = font;
    l.textColor = color;
    l.numberOfLines = 0;
    return l;
}

#pragma mark - The small phone

static const CGSize kPhone = {124, 188};
static const GPSetup kSetup = {{22, 46, 80, 142}, {40, 9, 44, 13}, 13};

@interface GPDemo : UIControl
- (void)play;
@end

@implementation GPDemo {
    CAGradientLayer *_app;
    CAShapeLayer *_outline, *_island;
    CADisplayLink *_link;
    CFTimeInterval _last;
    double _t, _goal, _wait; // where the app is, where it goes, and how long it stays away
    double _lift;
    BOOL _dragging;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.clipsToBounds = YES;
    self.layer.cornerRadius = 24;
    self.layer.cornerCurve = kCACornerCurveContinuous;

    // The same scene as the icon
    CAGradientLayer *sky = [CAGradientLayer layer];
    sky.frame = CGRectMake(0, 0, kPhone.width, kPhone.height);
    sky.colors = @[(id)UIColor.whiteColor.CGColor, (id)rgb(0.85, 0.87, 1).CGColor];
    [self.layer addSublayer:sky];
    [self addApp:rgb(1, 0.62, 0.26) x:-50 icon:2];
    [self addApp:rgb(0.18, 0.78, 1) x:110 icon:112];

    _app = [CAGradientLayer layer];
    _app.frame = CGRectMake(0, 0, kPhone.width, kPhone.height);
    _app.colors = @[(id)UIColor.blackColor.CGColor, (id)rgb(0.42, 0.24, 1).CGColor, (id)rgb(1, 0.37, 0.64).CGColor];
    _outline = [CAShapeLayer layer];
    _app.mask = _outline;
    [self.layer addSublayer:_app];
    _island = [CAShapeLayer layer];
    _island.fillColor = UIColor.blackColor.CGColor;
    [self.layer addSublayer:_island];

    [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)]];
    [self addTarget:self action:@selector(play) forControlEvents:UIControlEventTouchUpInside];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Preview";
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self draw];
    return self;
}

// An app next to the one in the middle, with its icon above
- (void)addApp:(UIColor *)color x:(CGFloat)x icon:(CGFloat)iconX {
    for (int i = 0; i < 2; i++) {
        CALayer *layer = [CALayer layer];
        layer.frame = i ? CGRectMake(iconX, 45, 10, 10) : CGRectMake(x, 60, 64, 150);
        layer.cornerRadius = i ? 3 : 13;
        layer.cornerCurve = kCACornerCurveContinuous;
        layer.backgroundColor = color.CGColor;
        [self.layer addSublayer:layer];
    }
}

- (void)dragged:(UIPanGestureRecognizer *)pan {
    double lift = MAX(-[pan translationInView:self].y, 0);
    if (pan.state == UIGestureRecognizerStateBegan) {
        if (_wait > 0 || _goal >= 1) return;
        _dragging = YES;
    }
    if (!_dragging) return;
    if (pan.state == UIGestureRecognizerStateChanged) {
        _lift = MIN(lift, 60) * 0.6;
        _goal = MIN(lift / 40, 1) * GP_HELD;
    } else if (pan.state != UIGestureRecognizerStateBegan) {
        _dragging = NO;
        if (lift > 45 || [pan velocityInView:self].y < -250) _goal = 1;
        else _goal = _lift = 0;
    }
    [self run];
}

- (void)play {
    if (_dragging || _wait > 0 || _goal >= 1) return;
    _goal = 1;
    [self run];
}

- (void)run {
    if (_link) return;
    _last = CACurrentMediaTime();
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)didMoveToWindow { // the link keeps this view alive, so it has to end with the page
    [super didMoveToWindow];
    if (self.window) return;
    [_link invalidate];
    _link = nil;
    _t = _goal = _wait = _lift = 0;
    _dragging = NO;
    [self draw];
}

- (void)tick {
    CFTimeInterval now = CACurrentMediaTime();
    double step = MIN(now - _last, 0.05);
    _last = now;
    if (_wait > 0) {
        _wait -= step;
        if (_wait <= 0) _goal = _lift = 0;
    } else if (_goal >= 1) { // in, as fast as in the App Switcher
        _t += step / 0.42;
        if (_t >= 1) {
            _t = 1;
            _wait = 0.7;
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft] impactOccurred];
        }
    } else {
        _t += (_goal - _t) * (1 - exp(-step * (_dragging ? 26 : 9)));
        if (!_dragging && _t < 0.002) {
            _t = 0;
            [_link invalidate];
            _link = nil;
        }
    }
    [self draw];
}

- (void)draw {
    GPSetup setup = kSetup;
    setup.card.y -= _lift;
    GPShape shape = GPShapeAt(&setup, _t);
    GPPoint edge[GP_OUTLINE_POINTS];
    GPOutline(&setup, &shape, edge);
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, edge[0].x, edge[0].y);
    for (int i = 1; i < GP_OUTLINE_POINTS; i++) CGPathAddLineToPoint(path, NULL, edge[i].x, edge[i].y);
    CGPathCloseSubpath(path);

    double full = _t > 0.25 && _t < 1 ? 1 : 0;
    CGRect at = CGRectInset(CGRectMake(kSetup.island.x, kSetup.island.y, kSetup.island.w, kSetup.island.h), -2 * full, -0.5 * full);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _outline.path = path;
    // Black where it touches the island
    double stop = shape.top / kPhone.height, dark = shape.darkTop;
    _app.locations = @[@(stop), @(stop + 0.02 + 0.28 * dark), @1];
    _app.colors = @[(id)rgb(0.42 * (1 - dark), 0.24 * (1 - dark), 1 - dark).CGColor, _app.colors[1], _app.colors[2]];
    CGPathRef pill = CGPathCreateWithRoundedRect(at, at.size.height / 2, at.size.height / 2, NULL);
    _island.path = pill;
    [CATransaction commit];
    CGPathRelease(pill);
    CGPathRelease(path);
}

@end

#pragma mark - The header

@implementation GPHeaderView {
    UIView *_card;
    CAGradientLayer *_background;
    UILabel *_title, *_subtitle, *_version;
    GPDemo *_demo;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _card = [UIView new];
    _card.clipsToBounds = YES;
    _card.layer.cornerRadius = 26;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_card];

    _background = [CAGradientLayer layer];
    _background.colors = @[(id)rgb(0.42, 0.24, 1).CGColor, (id)rgb(0.66, 0.27, 0.88).CGColor, (id)rgb(1, 0.37, 0.64).CGColor];
    _background.startPoint = CGPointZero;
    _background.endPoint = CGPointMake(1, 1);
    [_card.layer addSublayer:_background];

    NSBundle *bundle = [NSBundle bundleForClass:self.class];
    UIFont *heavy = [UIFont systemFontOfSize:34 weight:UIFontWeightHeavy];
    UIFontDescriptor *rounded = [heavy.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    _title = makeLabel([bundle objectForInfoDictionaryKey:@"CFBundleDisplayName"], rounded ? [UIFont fontWithDescriptor:rounded size:34] : heavy, UIColor.whiteColor);
    _title.numberOfLines = 1;
    _title.adjustsFontSizeToFitWidth = YES;
    _subtitle = makeLabel(@"Feed your apps\nto the island.", [UIFont systemFontOfSize:15 weight:UIFontWeightMedium], [UIColor colorWithWhite:1 alpha:0.9]);
    _version = makeLabel([@"Version " stringByAppendingString:[bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?"],
        [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold], UIColor.whiteColor);
    _version.textAlignment = NSTextAlignmentCenter;
    _version.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    _version.layer.cornerRadius = 12;
    _version.clipsToBounds = YES;
    _demo = [[GPDemo alloc] initWithFrame:(CGRect){CGPointZero, kPhone}];
    for (UIView *v in @[_title, _subtitle, _version, _demo]) [_card addSubview:v];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _card.frame = CGRectInset(self.bounds, 16, 10);
    CGSize size = _card.bounds.size;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _background.frame = _card.bounds;
    [CATransaction commit];
    CGFloat textWidth = size.width - 22 - kPhone.width - 32;
    _title.frame = CGRectMake(22, 48, textWidth, 42);
    _subtitle.frame = CGRectMake(22, 92, textWidth, 40);
    _version.frame = CGRectMake(22, 148, 104, 24);
    _demo.frame = (CGRect){{size.width - kPhone.width - 18, (size.height - kPhone.height) / 2}, kPhone};
}

- (void)play {
    [_demo play];
}

@end

#pragma mark - The credit

@implementation GPCreditView

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    UIImageView *avatar = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"avatar"
        inBundle:[NSBundle bundleForClass:self.class] compatibleWithTraitCollection:nil]];
    avatar.contentMode = UIViewContentModeScaleAspectFill;
    avatar.clipsToBounds = YES;
    avatar.layer.cornerRadius = 24;
    avatar.layer.borderWidth = 2;
    avatar.layer.borderColor = GPAccent().CGColor;
    [avatar.widthAnchor constraintEqualToConstant:48].active = YES;
    [avatar.heightAnchor constraintEqualToConstant:48].active = YES;
    UILabel *name = makeLabel(@"Made By Billie", [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold], UIColor.labelColor);

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[avatar, name]];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 12;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:row];
    [row.centerXAnchor constraintEqualToAnchor:self.centerXAnchor].active = YES;
    [row.centerYAnchor constraintEqualToAnchor:self.centerYAnchor].active = YES;
    return self;
}

@end

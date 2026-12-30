#import "GPHeaderView.h"
#import <QuartzCore/QuartzCore.h>
#import "GPMini.h"
#import "GPPlayer.h"

static UIColor *rgb(double r, double g, double b) { return [UIColor colorWithRed:r / 255 green:g / 255 blue:b / 255 alpha:1]; }

static UILabel *makeLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = font;
    l.textColor = color;
    l.numberOfLines = 0;
    return l;
}

static UIImage *resource(NSString *name) {
    return [UIImage imageNamed:name inBundle:[NSBundle bundleForClass:GPHeaderView.class] compatibleWithTraitCollection:nil];
}

#pragma mark - The live preview

static const CGSize kDemo = {190, 216};
static const CGFloat kDemoScale = 0.8;

@interface GPDemo : UIControl <UIGestureRecognizerDelegate>
@end

@implementation GPDemo {
    GPMini *_mini;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _mini = [[GPMini alloc] initWithSize:kDemo scale:kDemoScale middle:kDemo.width * 0.6 top:2
        back:[UIColor colorWithWhite:0.91 alpha:1] picture:^{ return GPAppPicture(0); }];
    [self addSubview:_mini];
    for (int side = -1; side <= 1; side += 2) {
        UIView *app = GPAppPicture(side < 0 ? 1 : 2);
        app.frame = CGRectMake(GPMiniCard.origin.x + 2 + side * 93, GPMiniCard.origin.y + 5, GPMiniCard.size.width * 0.95, GPMiniCard.size.height * 0.95);
        app.clipsToBounds = YES;
        app.layer.cornerRadius = 10.5;
        app.layer.cornerCurve = kCACornerCurveContinuous;
        app.alpha = 0.82;
        [_mini.behind addSubview:app];
    }
    CAGradientLayer *fade = [CAGradientLayer layer]; // the left app gives way to the title
    fade.frame = self.bounds;
    fade.startPoint = CGPointMake(0, 0.5);
    fade.endPoint = CGPointMake(0.36, 0.5);
    fade.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor];
    self.layer.mask = fade;

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    pan.delegate = self;
    [self addGestureRecognizer:pan];
    [self addTarget:GPPlayer.shared action:@selector(play) forControlEvents:UIControlEventTouchUpInside];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Preview";
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(draw) name:GPMoved object:nil];
    [self draw];
    return self;
}

- (void)draw {
    static UIColor *green;
    if (!green) green = rgb(52, 199, 89); // it is Messages
    _mini.tint = GPPlayer.shared.colors ? green : nil;
    [_mini show:GPPlayer.shared.pose of:GPPlayer.shared.effect bulge:GPPlayer.shared.bulge];
}

// Dragging the card up shouldn't scroll the page. Dragging down does.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    if (![recognizer isKindOfClass:UIPanGestureRecognizer.class]) return [super gestureRecognizerShouldBegin:recognizer];
    CGPoint v = [(UIPanGestureRecognizer *)recognizer velocityInView:self];
    return v.y < 0 && fabs(v.y) > fabs(v.x);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)mine shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return [other.view isKindOfClass:UIScrollView.class];
}

- (void)dragged:(UIPanGestureRecognizer *)pan {
    GPPlayer *player = GPPlayer.shared;
    switch (pan.state) {
        case UIGestureRecognizerStateBegan: [player grab]; break;
        case UIGestureRecognizerStateChanged: [player drag:-[pan translationInView:self].y / 120]; break;
        default: [player letGo]; break;
    }
}

@end

#pragma mark - The banner

@implementation GPHeaderView {
    UIView *_card;
    CAGradientLayer *_background;
    UIImageView *_logo;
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
    _background.colors = @[(id)rgb(53, 87, 184).CGColor, (id)rgb(21, 36, 84).CGColor, (id)rgb(4, 6, 15).CGColor];
    _background.locations = @[@0, @0.52, @1];
    _background.startPoint = CGPointZero;
    _background.endPoint = CGPointMake(1, 1);
    [_card.layer addSublayer:_background];

    NSBundle *bundle = [NSBundle bundleForClass:self.class];
    _logo = [[UIImageView alloc] initWithImage:resource(@"logo")];
    UIFont *heavy = [UIFont systemFontOfSize:34 weight:UIFontWeightHeavy];
    UIFontDescriptor *rounded = [heavy.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    _title = makeLabel([bundle objectForInfoDictionaryKey:@"CFBundleDisplayName"], rounded ? [UIFont fontWithDescriptor:rounded size:34] : heavy, UIColor.whiteColor);
    _title.numberOfLines = 1;
    _title.adjustsFontSizeToFitWidth = YES;
    _subtitle = makeLabel(@"Swipe it up.\nWatch it go.", [UIFont systemFontOfSize:15 weight:UIFontWeightMedium], [UIColor colorWithWhite:1 alpha:0.75]);
    _version = makeLabel([@"Version " stringByAppendingString:[bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?"],
        [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold], UIColor.whiteColor);
    _version.textAlignment = NSTextAlignmentCenter;
    _version.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    _version.layer.cornerRadius = 11;
    _version.clipsToBounds = YES;
    _demo = [[GPDemo alloc] initWithFrame:(CGRect){CGPointZero, kDemo}];
    for (UIView *v in @[_demo, _logo, _title, _subtitle, _version]) [_card addSubview:v];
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
    CGFloat textWidth = MIN(size.width - kDemo.width * 0.72 - 22, 200);
    _logo.frame = CGRectMake(22, 20, 56, 56);
    _title.frame = CGRectMake(22, 82, textWidth, 42);
    _subtitle.frame = CGRectMake(22, 122, textWidth, 38);
    _version.frame = CGRectMake(22, 172, 98, 22);
    _demo.frame = CGRectMake(size.width - kDemo.width, 0, kDemo.width, kDemo.height);
}

- (void)didMoveToWindow { // the player keeps itself alive, so it has to end with the page
    [super didMoveToWindow];
    if (self.window) [GPPlayer.shared start];
    else [GPPlayer.shared stop];
}

@end
#pragma mark - The credit

@implementation GPCreditView

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    UIImageView *avatar = [[UIImageView alloc] initWithImage:resource(@"avatar")];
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

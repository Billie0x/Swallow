#import "GPPill.h"

static UIVisualEffect *glass(void) {
    Class liquid = NSClassFromString(@"UIGlassEffect");
    return liquid ? [liquid new] : [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark];
}

@implementation GPPill {
    UIVisualEffectView *_back;
    UIImageView *_symbol;
    UILabel *_text;
    void (^_action)(void);
}

+ (instancetype)pillWithSymbol:(NSString *)symbol text:(NSString *)text action:(void (^)(void))action {
    GPPill *pill = [self buttonWithType:UIButtonTypeCustom];
    pill->_action = [action copy];
    [pill setSymbol:symbol text:text];
    return pill;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _back = [[UIVisualEffectView alloc] initWithEffect:glass()];
    _back.userInteractionEnabled = NO;
    _back.clipsToBounds = YES;
    _back.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _symbol = [UIImageView new];
    _symbol.tintColor = UIColor.whiteColor;
    _symbol.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold];
    _text = [UILabel new];
    _text.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _text.textColor = UIColor.whiteColor;
    [_back.contentView addSubview:_symbol];
    [_back.contentView addSubview:_text];
    [self addSubview:_back];
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)setSymbol:(NSString *)symbol text:(NSString *)text {
    _symbol.image = [UIImage systemImageNamed:symbol];
    _text.text = text;
    self.accessibilityLabel = text;
    [self setNeedsLayout];
}

- (CGSize)sizeThatFits:(CGSize)size {
    return CGSizeMake(ceil(18 + _symbol.intrinsicContentSize.width + 7 + _text.intrinsicContentSize.width + 20), 42);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = self.bounds.size.height;
    _back.frame = self.bounds;
    _back.layer.cornerRadius = h / 2;
    CGSize s = _symbol.intrinsicContentSize, t = _text.intrinsicContentSize;
    _symbol.frame = CGRectMake(18, (h - s.height) / 2, s.width, s.height);
    _text.frame = CGRectMake(18 + s.width + 7, (h - t.height) / 2, t.width, t.height);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
        animations:^{ self.transform = highlighted ? CGAffineTransformMakeScale(0.94, 0.94) : CGAffineTransformIdentity; } completion:nil];
}

- (void)tapped {
    if (_action) _action();
}

@end

#pragma mark -

@interface GPToastWindow : UIWindow
@end
@implementation GPToastWindow
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)_canBecomeKeyWindow { return NO; }
- (BOOL)_canAffectStatusBarAppearance { return NO; }
@end

static GPToastWindow *window;
static NSUInteger turn; // tells an old toast's timer that a newer one took over
static void (^whenGone)(void);

@implementation GPToast

+ (void)showInScene:(UIWindowScene *)scene count:(NSUInteger)count undo:(void (^)(void))undo gone:(void (^)(void))gone {
    [self hide];
    NSUInteger mine = ++turn;
    whenGone = [gone copy];

    CGRect screen = scene ? scene.coordinateSpace.bounds : UIScreen.mainScreen.bounds;
    CGSize size = CGSizeMake(260, 104);
    // Only as large as the toast, so the rest of the screen keeps working.
    CGRect frame = CGRectMake((screen.size.width - size.width) / 2, screen.size.height * 0.5 - size.height / 2, size.width, size.height);
    window = scene ? [[GPToastWindow alloc] initWithWindowScene:scene] : [[GPToastWindow alloc] initWithFrame:frame];
    window.frame = frame;
    window.windowLevel = UIWindowLevelStatusBar + 10;
    window.backgroundColor = UIColor.clearColor;

    UILabel *title = [UILabel new];
    title.text = count == 1 ? @"All clear · 1 app closed" : [NSString stringWithFormat:@"All clear · %lu apps closed", (unsigned long)count];
    title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    title.textColor = UIColor.whiteColor;
    title.textAlignment = NSTextAlignmentCenter;
    title.layer.shadowOpacity = 0.45;
    title.layer.shadowRadius = 5;
    title.layer.shadowOffset = CGSizeMake(0, 1);
    title.frame = CGRectMake(0, 10, size.width, 24);
    [window addSubview:title];

    GPPill *pill = [GPPill pillWithSymbol:@"arrow.counterclockwise" text:@"Bring them back" action:^{
        whenGone = nil;
        [GPToast hide];
        undo();
    }];
    [pill sizeToFit];
    pill.center = CGPointMake(size.width / 2, 70);
    [window addSubview:pill];

    window.alpha = 0;
    window.hidden = NO;
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ window.alpha = 1; } completion:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (turn == mine) [self hide];
    });
}

+ (void)hide {
    turn++;
    void (^gone)(void) = whenGone;
    whenGone = nil;
    if (gone) gone();
    GPToastWindow *old = window;
    window = nil;
    if (!old) return;
    old.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.2 animations:^{ old.alpha = 0; } completion:^(BOOL finished) { old.hidden = YES; }];
}

@end

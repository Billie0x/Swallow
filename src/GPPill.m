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

// Above the App Switcher and the Home Screen, so nothing they do can cover or remove what's in it
@interface GPClearWindow : UIWindow
@end
@implementation GPClearWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)_canBecomeKeyWindow { return NO; }
- (BOOL)_canAffectStatusBarAppearance { return NO; }
@end

@implementation GPClear {
    UILabel *_title;
    GPPill *_pill;
    GPClearWindow *_window;
    void (^_done)(void);
    BOOL _ready;
}

+ (instancetype)clearInScene:(UIWindowScene *)scene orView:(UIView *)view count:(NSUInteger)count undo:(void (^)(void))undo done:(void (^)(void))done {
    GPClear *clear = [[self alloc] initWithFrame:view.bounds count:count undo:undo done:done];
    // On iPad the App Switcher turns with the screen, and a window here wouldn't.
    if (!scene || UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        [view addSubview:clear];
        return clear;
    }
    GPClearWindow *window = clear->_window = [[GPClearWindow alloc] initWithWindowScene:scene];
    window.frame = clear.frame = scene.coordinateSpace.bounds;
    window.windowLevel = UIWindowLevelStatusBar + 15; // below the animation
    window.backgroundColor = UIColor.clearColor;
    [window addSubview:clear];
    window.hidden = NO;
    return clear;
}

- (instancetype)initWithFrame:(CGRect)frame count:(NSUInteger)count undo:(void (^)(void))undo done:(void (^)(void))done {
    if (!(self = [super initWithFrame:frame])) return nil;
    _done = [done copy];
    _title = [UILabel new];
    _title.text = count == 1 ? @"All clear · 1 app" : [NSString stringWithFormat:@"All clear · %lu apps", (unsigned long)count];
    _title.font = [UIFont systemFontOfSize:20 weight:UIFontWeightSemibold];
    _title.textColor = UIColor.whiteColor;
    _title.textAlignment = NSTextAlignmentCenter;
    _title.layer.shadowOpacity = 0.45;
    _title.layer.shadowRadius = 5;
    _title.layer.shadowOffset = CGSizeMake(0, 1);
    [self addSubview:_title];
    _pill = [GPPill pillWithSymbol:@"arrow.counterclockwise" text:@"Bring them back" action:undo];
    [_pill sizeToFit];
    _pill.userInteractionEnabled = NO;
    [self addSubview:_pill];
    _title.alpha = _pill.alpha = 0;
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _title.frame = CGRectMake(0, size.height / 2 - 48, size.width, 28);
    _pill.center = CGPointMake(size.width / 2, _small ? size.height - 150 : size.height / 2 + 18); // above the Dock
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return _small ? CGRectContainsPoint(CGRectInset(_pill.frame, -8, -8), point) : [super pointInside:point withEvent:event];
}

- (void)appear {
    _ready = YES;
    _pill.userInteractionEnabled = YES;
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_title.alpha = self->_small ? 0 : 1;
        self->_pill.alpha = 1;
    } completion:nil];
}

- (void)shrink {
    if (_small) return;
    _small = YES;
    [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_title.alpha = 0;
        [self setNeedsLayout];
        [self layoutIfNeeded];
    } completion:nil];
}

- (void)leaveSaying:(NSString *)text {
    self.userInteractionEnabled = NO;
    if (text) {
        [_pill setSymbol:@"checkmark" text:text];
        [_pill sizeToFit];
        [self setNeedsLayout];
    }
    [UIView animateWithDuration:0.15 delay:text ? 0.9 : 0 options:0 animations:^{ self.alpha = 0; } completion:^(BOOL finished) {
        [self removeFromSuperview];
        self->_window.hidden = YES;
        self->_window = nil;
    }];
}

- (void)tapped {
    if (_ready && !_small && _done) _done();
}

@end

// The rows of the settings page that iOS has no ready-made cell for.
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSTableCell.h>
#import <QuartzCore/QuartzCore.h>
#import "GPMini.h"
#import "GPPlayer.h"

#pragma mark - One animation

static const CGFloat kPicture = 92;

@interface GPTile : UIControl
@property (nonatomic) GPEffect effect;
@end

@implementation GPTile {
    UILabel *_name;
    GPMini *_mini;
    BOOL _drawn, _chosen;
    CGFloat _width;
}

- (instancetype)initWithEffect:(GPEffect)effect {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _effect = effect;
    self.layer.cornerRadius = 14;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 2;
    _name = [UILabel new];
    _name.text = GPEffectName(effect);
    _name.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_name];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = _name.text;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _name.frame = CGRectMake(3, size.height - 25, size.width - 6, 18);
    if (_width == size.width) return;
    _width = size.width;
    _drawn = NO;
    [self refresh];
}

- (void)refresh {
    GPPlayer *player = GPPlayer.shared;
    BOOL chosen = player.effect == _effect;
    if (_width < 1 || (_drawn && !chosen && !_chosen)) return;
    if (!_drawn || chosen != _chosen) [self dress:chosen];
    static const double still[GP_EFFECTS] = {0.36, 0.36, 0.46, 0.46, 0.24, 0.31, 0.36, 0.42, 0.42, 0.5, 0.36}; // where each looks most like itself
    [_mini show:chosen ? player.pose : (GPPose){still[_effect], 0, 1, 1} of:_effect bulge:chosen ? player.bulge : 0];
}

- (void)dress:(BOOL)chosen {
    _drawn = YES;
    _chosen = chosen;
    UIColor *(^either)(double, double) = ^(double light, double dark) {
        return [UIColor colorWithDynamicProvider:^(UITraitCollection *traits) {
            return [UIColor colorWithWhite:traits.userInterfaceStyle == UIUserInterfaceStyleDark ? dark : light alpha:1];
        }];
    };
    UIColor *card = chosen ? GPAccent() : either(0.67, 0.5), *ink = [UIColor colorWithWhite:1 alpha:chosen ? 0.6 : 0.4];
    UIColor *back = chosen ? [UIColor colorWithRed:0.66 green:0.75 blue:1 alpha:1] : either(0.77, 0.6);
    [_mini removeFromSuperview];
    CGFloat scale = kPicture / 256;
    _mini = [[GPMini alloc] initWithSize:CGSizeMake(_width, kPicture) scale:scale middle:_width / 2 top:3 - 3 * scale
        back:back picture:^{ return GPPlainPicture(card, ink); }];
    _mini.layer.cornerRadius = self.layer.cornerRadius; // nothing may stick out of the tile
    _mini.layer.cornerCurve = kCACornerCurveContinuous;
    _mini.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    [self addSubview:_mini];
    _name.font = [UIFont systemFontOfSize:13 weight:chosen ? UIFontWeightSemibold : UIFontWeightRegular];
    _name.textColor = chosen ? GPAccent() : UIColor.secondaryLabelColor;
    self.backgroundColor = chosen ? [GPAccent() colorWithAlphaComponent:0.13] : UIColor.tertiarySystemFillColor;
    self.layer.borderColor = (chosen ? GPAccent() : UIColor.clearColor).CGColor;
    self.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
}

@end

#pragma mark - All of them

static const int kPage = 6; // on one page, in two rows

@interface GPAnimationCell : PSTableCell <UIScrollViewDelegate>
@end

@implementation GPAnimationCell {
    NSArray<GPTile *> *_tiles;
    UIScrollView *_pages;
    UIPageControl *_dots;
    CGFloat _width;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _pages = [UIScrollView new];
    _pages.pagingEnabled = YES;
    _pages.showsHorizontalScrollIndicator = NO;
    _pages.scrollsToTop = NO;
    _pages.delegate = self;
    [self.contentView addSubview:_pages];
    _dots = [UIPageControl new];
    _dots.numberOfPages = (GP_EFFECTS + kPage - 1) / kPage;
    _dots.pageIndicatorTintColor = UIColor.tertiaryLabelColor;
    _dots.currentPageIndicatorTintColor = GPAccent();
    [_dots addTarget:self action:@selector(turned) forControlEvents:UIControlEventValueChanged];
    [self.contentView addSubview:_dots];
    NSMutableArray *tiles = [NSMutableArray new];
    for (int effect = 0; effect < GP_EFFECTS; effect++) {
        GPTile *tile = [[GPTile alloc] initWithEffect:(GPEffect)effect];
        [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [_pages addSubview:tile];
        [tiles addObject:tile];
    }
    _tiles = tiles;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:GPMoved object:nil];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    const CGFloat edge = 12, gap = 8, dots = 26;
    CGFloat w = (size.width - 2 * edge - 2 * gap) / 3, h = (size.height - edge - dots - gap) / 2;
    _pages.frame = CGRectMake(0, 0, size.width, size.height - dots);
    _pages.contentSize = CGSizeMake(size.width * _dots.numberOfPages, size.height - dots);
    _dots.frame = CGRectMake(0, size.height - dots, size.width, dots);
    [_tiles enumerateObjectsUsingBlock:^(GPTile *tile, NSUInteger i, BOOL *stop) {
        NSUInteger place = i % kPage;
        tile.frame = CGRectMake(i / kPage * size.width + edge + (place % 3) * (w + gap), edge + (place / 3) * (h + gap), w, h);
    }];
    [self.contentView bringSubviewToFront:_pages]; // above the cell's own empty label
    [self.contentView bringSubviewToFront:_dots];
    if (_width == size.width) return;
    _width = size.width;
    _dots.currentPage = GPPlayer.shared.effect / kPage; // opens on the chosen one
    _pages.contentOffset = CGPointMake(_dots.currentPage * size.width, 0);
}

- (void)scrollViewDidScroll:(UIScrollView *)scroll {
    if (_width > 0 && (scroll.isDragging || scroll.isDecelerating)) _dots.currentPage = lround(scroll.contentOffset.x / _width);
}

- (void)turned { [_pages setContentOffset:CGPointMake(_dots.currentPage * _width, 0) animated:YES]; }
- (void)tapped:(GPTile *)tile { [GPPlayer.shared choose:tile.effect]; }

- (void)refresh { for (GPTile *tile in _tiles) [tile refresh]; }

@end

#pragma mark - Surprise Me

// One die that rolls
@interface GPDie : UIView
@property (nonatomic) int face; // 1 to 6
@property (nonatomic, strong) UIColor *pips;
@end

@implementation GPDie

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.opaque = NO;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = YES;
    self.layer.cornerRadius = frame.size.width * 0.24;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _face = 5;
    return self;
}

- (void)drawRect:(CGRect)rect {
    static const unsigned places[] = {0020, 0104, 0124, 0505, 0525, 0555}; // which of 3 x 3 are pips, as octal rows
    CGFloat side = self.bounds.size.width, r = side * 0.095;
    [_pips setFill];
    for (int i = 0; i < 9; i++) {
        if (!(places[_face - 1] >> i & 1)) continue;
        CGPoint at = CGPointMake(side * (0.26 + 0.24 * (i % 3)), side * (0.26 + 0.24 * (i / 3)));
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(at.x - r, at.y - r, 2 * r, 2 * r)] fill];
    }
}

- (void)roll {
    int before = _face;
    while (_face == before) _face = 1 + (int)arc4random_uniform(6);
    [self setNeedsDisplay];
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    CASpringAnimation *turn = [CASpringAnimation animationWithKeyPath:@"transform.rotation"];
    turn.fromValue = @(-2 * M_PI);
    turn.toValue = @0;
    turn.damping = 13;
    turn.stiffness = 90;
    turn.duration = turn.settlingDuration;
    CAKeyframeAnimation *hop = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.y"];
    hop.values = @[@0, @(-9), @0, @(-3), @0];
    hop.duration = 0.55;
    [self.layer addAnimation:turn forKey:@"turn"];
    [self.layer addAnimation:hop forKey:@"hop"];
}

@end

// A button that stays on. While it is on, the die rolls for every new animation.
@interface GPSurpriseButton : UIControl
@end

@implementation GPSurpriseButton {
    GPDie *_die;
    UILabel *_name;
    GPEffect _last;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.layer.cornerRadius = 14;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _die = [[GPDie alloc] initWithFrame:CGRectMake(0, 0, 26, 26)];
    [self addSubview:_die];
    _name = [UILabel new];
    _name.text = @"Surprise Me";
    _name.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [self addSubview:_name];
    [self addTarget:self action:@selector(pressed) forControlEvents:UIControlEventTouchUpInside];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = _name.text;
    _last = GPPlayer.shared.effect;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(moved) name:GPMoved object:nil];
    [self dress];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    [_name sizeToFit];
    CGFloat all = 26 + 10 + _name.bounds.size.width, x = (size.width - all) / 2;
    _die.center = CGPointMake(x + 13, size.height / 2);
    _name.center = CGPointMake(x + 36 + _name.bounds.size.width / 2, size.height / 2);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.15 animations:^{ self.transform = highlighted ? CGAffineTransformMakeScale(0.97, 0.97) : CGAffineTransformIdentity; }];
}

- (void)pressed {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    GPPlayer.shared.surprise = !GPPlayer.shared.surprise;
    [_die roll];
    _last = GPPlayer.shared.effect;
}

- (void)moved {
    GPPlayer *player = GPPlayer.shared;
    if (player.surprise != self.selected) [self dress];
    if (player.surprise && player.effect != _last) [_die roll];
    _last = player.effect;
}

- (void)dress {
    BOOL on = self.selected = GPPlayer.shared.surprise;
    self.backgroundColor = on ? GPAccent() : [GPAccent() colorWithAlphaComponent:0.13];
    _name.textColor = on ? UIColor.whiteColor : GPAccent();
    _die.backgroundColor = on ? UIColor.whiteColor : GPAccent();
    _die.pips = on ? GPAccent() : UIColor.whiteColor;
    [_die setNeedsDisplay];
    self.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
}

@end

@interface GPSurpriseCell : PSTableCell
@end

@implementation GPSurpriseCell {
    GPSurpriseButton *_button;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _button = [[GPSurpriseButton alloc] initWithFrame:CGRectZero];
    [self.contentView addSubview:_button];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGAffineTransform pressed = _button.transform;
    _button.transform = CGAffineTransformIdentity;
    _button.frame = CGRectInset(self.contentView.bounds, 12, 11);
    _button.transform = pressed;
    [self.contentView bringSubviewToFront:_button];
}

@end

#pragma mark - Motion

// A line that shows how high the card is while it comes back out of the island
@interface GPMotionTile : UIControl
@property (nonatomic) GPMotion motion;
@end

@implementation GPMotionTile {
    UILabel *_name;
    CAShapeLayer *_line;
}

- (instancetype)initWithMotion:(GPMotion)motion {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _motion = motion;
    self.layer.cornerRadius = 14;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 2;
    _line = [CAShapeLayer layer];
    _line.fillColor = nil;
    _line.lineWidth = 2.5;
    _line.lineCap = kCALineCapRound;
    _line.lineJoin = kCALineJoinRound;
    [self.layer addSublayer:_line];
    _name = [UILabel new];
    _name.text = GPMotionName(motion);
    _name.textAlignment = NSTextAlignmentCenter;
    _name.adjustsFontSizeToFitWidth = YES;
    [self addSubview:_name];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = _name.text;
    [self refresh];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _name.frame = CGRectMake(3, size.height - 25, size.width - 6, 18);
    CGRect r = CGRectMake(14, 13, size.width - 28, size.height - 25 - 13 - 12);
    if (r.size.width < 1) return;
    double whole = 0;
    for (int m = 0; m < GP_MOTIONS; m++) whole = MAX(whole, GPSeconds((GPMotion)m, GPLiquid, YES, 0));
    double own = GPSeconds(_motion, GPLiquid, YES, 0);
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (int i = 0; i <= 90; i++) {
        GPPose pose = GPPoseAt(_motion, GPLiquid, YES, 0, i / 90.0 * whole / own);
        double high = pose.t - 4 * pose.down - 1.5 * MAX(pose.tall - 1, -1) * (_motion == GPElastic);
        CGPoint point = CGPointMake(r.origin.x + r.size.width * i / 90, r.origin.y + r.size.height * (1 - 0.72 * high - 0.28));
        if (i) [path addLineToPoint:point];
        else [path moveToPoint:point];
    }
    _line.path = path.CGPath;
}

- (void)refresh {
    BOOL chosen = GPPlayer.shared.motion == _motion;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _line.strokeColor = (chosen ? GPAccent() : UIColor.systemGrayColor).CGColor;
    [CATransaction commit];
    _name.font = [UIFont systemFontOfSize:13 weight:chosen ? UIFontWeightSemibold : UIFontWeightRegular];
    _name.textColor = chosen ? GPAccent() : UIColor.secondaryLabelColor;
    self.backgroundColor = chosen ? [GPAccent() colorWithAlphaComponent:0.13] : UIColor.tertiarySystemFillColor;
    self.layer.borderColor = (chosen ? GPAccent() : UIColor.clearColor).CGColor;
    self.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
}

@end

@interface GPMotionCell : PSTableCell
@end

@implementation GPMotionCell {
    NSArray<GPMotionTile *> *_tiles;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    NSMutableArray *tiles = [NSMutableArray new];
    for (int motion = 0; motion < GP_MOTIONS; motion++) {
        GPMotionTile *tile = [[GPMotionTile alloc] initWithMotion:(GPMotion)motion];
        [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:tile];
        [tiles addObject:tile];
    }
    _tiles = tiles;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:GPChanged object:nil];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    const CGFloat edge = 12, gap = 8;
    CGFloat w = (size.width - 2 * edge - (GP_MOTIONS - 1) * gap) / GP_MOTIONS;
    [_tiles enumerateObjectsUsingBlock:^(GPMotionTile *tile, NSUInteger i, BOOL *stop) {
        tile.frame = CGRectMake(edge + i * (w + gap), edge, w, size.height - 2 * edge);
        [self.contentView bringSubviewToFront:tile]; // above the cell's own empty label
    }];
}

- (void)tapped:(GPMotionTile *)tile {
    GPPlayer.shared.motion = tile.motion;
    [self refresh];
}

- (void)refresh { for (GPMotionTile *tile in _tiles) [tile refresh]; }

@end

#pragma mark - Speed

@interface GPSpeedCell : PSTableCell
@end

@implementation GPSpeedCell {
    UISegmentedControl *_control;
}

static const double kSpeeds[] = {0.5, 1, 1.5};

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _control = [[UISegmentedControl alloc] initWithItems:@[@"Slow", @"Normal", @"Fast"]];
    _control.accessibilityLabel = @"Speed";
    [_control sizeToFit];
    CGRect r = _control.bounds;
    r.size.width = MAX(r.size.width, 186);
    _control.bounds = r;
    [_control addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
    [self.contentView addSubview:_control]; // iOS 26 takes an accessory view away again
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:GPChanged object:nil];
    [self refresh];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    _control.center = CGPointMake(size.width - 16 - _control.bounds.size.width / 2, size.height / 2);
    [self.contentView bringSubviewToFront:_control];
}

- (void)refresh {
    double speed = GPPlayer.shared.speed;
    _control.selectedSegmentIndex = speed < 0.75 ? 0 : speed > 1.25 ? 2 : 1;
}

- (void)changed {
    double speed = kSpeeds[_control.selectedSegmentIndex];
    GPSave(@"speed", @(speed));
    GPPlayer.shared.speed = speed;
    [GPPlayer.shared play];
}

@end
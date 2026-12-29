// The rows of the settings page that iOS has no ready-made cell for.
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSTableCell.h>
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
    static const double still[GP_EFFECTS] = {0.36, 0.36, 0.46, 0.46, 0.24, 0.31}; // where each looks most like itself
    [_mini show:chosen ? player.t : still[_effect] of:_effect];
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

@interface GPAnimationCell : PSTableCell
@end

@implementation GPAnimationCell {
    NSArray<GPTile *> *_tiles;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    NSMutableArray *tiles = [NSMutableArray new];
    for (int effect = 0; effect < GP_EFFECTS; effect++) {
        GPTile *tile = [[GPTile alloc] initWithEffect:(GPEffect)effect];
        [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:tile];
        [tiles addObject:tile];
    }
    _tiles = tiles;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:GPMoved object:nil];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    const CGFloat edge = 12, gap = 8;
    CGFloat w = (size.width - 2 * edge - 2 * gap) / 3, h = (size.height - 2 * edge - gap) / 2;
    [_tiles enumerateObjectsUsingBlock:^(GPTile *tile, NSUInteger i, BOOL *stop) {
        tile.frame = CGRectMake(edge + (i % 3) * (w + gap), edge + (i / 3) * (h + gap), w, h);
        [self.contentView bringSubviewToFront:tile]; // above the cell's own empty label
    }];
}

- (void)tapped:(GPTile *)tile { [GPPlayer.shared choose:tile.effect]; }

- (void)refresh { for (GPTile *tile in _tiles) [tile refresh]; }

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
    self.accessoryView = _control;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:GPChanged object:nil];
    [self refresh];
    return self;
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
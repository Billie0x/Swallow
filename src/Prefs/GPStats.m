// How many apps the island has swallowed
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSTableCell.h>
#import "GPApps.h"
#import "GPPlayer.h"
#import "../GPPrefs.h"

@interface GPStatsCell : PSTableCell
@end

@implementation GPStatsCell {
    UILabel *_number, *_apps, *_title, *_name;
    UIImageView *_icon;
}

static UILabel *label(UIFont *font, UIColor *color) {
    UILabel *l = [UILabel new];
    l.font = font;
    l.textColor = color;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.6;
    return l;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    UIFont *heavy = [UIFont systemFontOfSize:34 weight:UIFontWeightHeavy];
    UIFontDescriptor *round = [heavy.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    _number = label(round ? [UIFont fontWithDescriptor:round size:34] : heavy, GPAccent());
    _apps = label([UIFont systemFontOfSize:13], UIColor.secondaryLabelColor);
    _title = label([UIFont systemFontOfSize:13], UIColor.secondaryLabelColor);
    _title.text = @"Favorite snack";
    _name = label([UIFont systemFontOfSize:17 weight:UIFontWeightSemibold], UIColor.labelColor);
    _icon = [UIImageView new];
    for (UIView *view in @[_number, _apps, _icon, _title, _name]) [self.contentView addSubview:view];
    for (NSNotificationName name in @[GPChanged, UIApplicationDidBecomeActiveNotification])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:name object:nil];
    [self refresh];
    return self;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self refresh];
}

- (void)refresh {
    CFPreferencesAppSynchronize(GP_DOMAIN);
    NSDictionary *stats = CFBridgingRelease(CFPreferencesCopyAppValue(GP_STATS, GP_DOMAIN));
    if (![stats isKindOfClass:NSDictionary.class]) stats = nil;
    NSDictionary<NSString *, NSNumber *> *each = [stats[@"apps"] isKindOfClass:NSDictionary.class] ? stats[@"apps"] : nil;
    NSInteger total = [stats[@"total"] integerValue];
    _number.text = [NSNumberFormatter localizedStringFromNumber:@(total) numberStyle:NSNumberFormatterDecimalStyle];
    _apps.text = total == 1 ? @"app swallowed" : @"apps swallowed";
    NSString *favorite = nil, *name = nil;
    for (NSString *bundle in [each keysSortedByValueUsingComparator:^(NSNumber *a, NSNumber *b) { return [b compare:a]; }]) {
        if ((name = GPAppName(bundle))) { // it may be gone by now
            favorite = bundle;
            break;
        }
    }
    _name.text = name ?: @"Still hungry";
    _icon.image = favorite ? GPAppIcon(favorite) : nil;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGFloat half = size.width * 0.48, side = _icon.image ? 29 : 0, x = half + (side ? side + 10 : 0);
    _number.frame = CGRectMake(16, 14, half - 28, 40);
    _apps.frame = CGRectMake(16, 54, half - 28, 18);
    _icon.frame = CGRectMake(half, (size.height - 29) / 2, side, 29);
    _title.frame = CGRectMake(x, size.height / 2 - 21, size.width - x - 14, 18);
    _name.frame = CGRectMake(x, size.height / 2 - 2, size.width - x - 14, 22);
    for (UIView *view in @[_number, _apps, _icon, _title, _name]) [self.contentView bringSubviewToFront:view];
}

@end

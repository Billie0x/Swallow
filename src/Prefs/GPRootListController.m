#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import "GPApps.h"
#import "GPHeaderView.h"
#import "GPPlayer.h"
#import "../GPPrefs.h"

static const CGFloat kHeader = 236, kCredit = 96;

// Symbol and tile color for each row that has an icon.
static NSDictionary<NSString *, NSArray *> *rowIcons(void) {
    return @{
        @"enabled": @[@"power", UIColor.systemGreenColor],
        @"connect": @[@"drop.fill", UIColor.systemBlueColor],
        @"pinch": @[@"arrow.down.right.and.arrow.up.left", UIColor.systemRedColor],
        @"hold": @[@"arrow.up.to.line", UIColor.systemOrangeColor],
        @"undo": @[@"arrow.counterclockwise", UIColor.systemGrayColor],
        @"keepPlaying": @[@"music.note", UIColor.systemPinkColor],
        @"haptics": @[@"waveform", UIColor.systemCyanColor],
        @"perAppRow": @[@"square.grid.2x2.fill", UIColor.systemBlueColor],
        @"colors": @[@"paintpalette.fill", UIColor.systemOrangeColor],
        @"spitBack": @[@"arrow.uturn.down", UIColor.systemTealColor],
        @"belly": @[@"mouth.fill", UIColor.systemRedColor],
        @"sounds": @[@"speaker.wave.2.fill", UIColor.systemPinkColor],
        @"blackHole": @[@"hurricane", [UIColor colorWithWhite:0.22 alpha:1]],
        @"speedRow": @[@"gauge", UIColor.systemOrangeColor],
    };
}

static UIImage *iconTile(NSString *symbol, UIColor *color) {
    CGRect r = CGRectMake(0, 0, 29, 29);
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
    UIImage *glyph = [[UIImage systemImageNamed:symbol withConfiguration:config] imageWithTintColor:UIColor.whiteColor
        renderingMode:UIImageRenderingModeAlwaysOriginal];
    return [[[UIGraphicsImageRenderer alloc] initWithSize:r.size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [color setFill];
        [[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:7] fill];
        CGSize s = glyph.size;
        [glyph drawAtPoint:CGPointMake((r.size.width - s.width) / 2, (r.size.height - s.height) / 2)];
    }];
}

@interface GPRootListController : PSListController
@end

@implementation GPRootListController {
    GPHeaderView *_header;
    GPCreditView *_credit;
}

- (UITableViewStyle)tableViewStyle {
    return UITableViewStyleInsetGrouped;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.view.tintColor = GPAccent();
    _header = [[GPHeaderView alloc] initWithFrame:CGRectMake(0, 0, 320, kHeader)];
    _credit = [[GPCreditView alloc] initWithFrame:CGRectMake(0, 0, 320, kCredit)];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // A table only notices a header's new width when the header is set again.
    CGFloat width = self.table.bounds.size.width;
    if (self.table.tableHeaderView != _header || _header.frame.size.width != width) {
        _header.frame = CGRectMake(0, 0, width, kHeader);
        self.table.tableHeaderView = _header;
    }
    if (self.table.tableFooterView != _credit || _credit.frame.size.width != width) {
        _credit.frame = CGRectMake(0, 0, width, kCredit);
        self.table.tableFooterView = _credit;
    }
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] mutableCopy];
        NSDictionary *icons = rowIcons();
        for (PSSpecifier *s in _specifiers) {
            NSArray *icon = icons[[s propertyForKey:@"key"] ?: [s propertyForKey:@"id"] ?: @""];
            if (icon) [s setProperty:iconTile(icon[0], icon[1]) forKey:@"iconImage"];
        }
    }
    return _specifiers;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    PSSpecifier *s = [self specifierAtIndex:[self indexForIndexPath:path]];
    if (![[s propertyForKey:@"id"] isEqual:@"perAppRow"]) {
        [super tableView:table didSelectRowAtIndexPath:path];
        return;
    }
    [table deselectRowAtIndexPath:path animated:YES];
    [self.navigationController pushViewController:[GPAppsController new] animated:YES];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];
    if (![[specifier propertyForKey:@"key"] isEqual:@"colors"]) return;
    [GPPlayer.shared loadColors];
    [NSNotificationCenter.defaultCenter postNotificationName:GPMoved object:nil];
}

- (void)resetStats {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reset Stats?"
        message:@"The island forgets every app it has swallowed." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        GPSave((__bridge NSString *)GP_STATS, nil);
        [NSNotificationCenter.defaultCenter postNotificationName:GPChanged object:nil];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)resetSettings {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reset Settings?"
        message:@"Everything on this page goes back to how it was at first, also the animation of each app. The stats stay." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        for (PSSpecifier *s in self.specifiers) {
            NSString *key = [s propertyForKey:@"key"];
            if (key) CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, GP_DOMAIN);
        }
        GPSave(@"animation", nil); // these have rows of their own kind
        GPSave(@"perApp", nil);
        GPSave(@"motion", nil);
        GPSave(@"surprise", nil);
        GPSave(@"speed", nil);
        [GPPlayer.shared load];
        [NSNotificationCenter.defaultCenter postNotificationName:GPChanged object:nil];
        [self reloadSpecifiers];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

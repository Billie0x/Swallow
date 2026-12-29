#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSControlTableCell.h>
#import <sys/utsname.h>
#import "GPHeaderView.h"
#import "../src/GPPrefs.h"

static const CGFloat kHeader = 236, kCredit = 96;

static NSString *note(NSString *key) {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, GP_DOMAIN));
    return [value isKindOfClass:NSString.class] ? value : @"nothing yet";
}

// Symbol and tile color for each row that has an icon.
static NSDictionary<NSString *, NSArray *> *rowIcons(void) {
    return @{
        @"enabled": @[@"power", UIColor.systemGreenColor],
        @"connect": @[@"drop.fill", UIColor.systemBlueColor],
        @"pinch": @[@"arrow.down.right.and.arrow.up.left", UIColor.systemPurpleColor],
        @"hold": @[@"hand.draw.fill", UIColor.systemOrangeColor],
        @"undo": @[@"arrow.counterclockwise", UIColor.systemTealColor],
        @"keepPlaying": @[@"music.note", UIColor.systemPinkColor],
        @"haptics": @[@"waveform", UIColor.systemIndigoColor],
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

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadSpecifiers]; // shows the latest status
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [_header play];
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

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [super tableView:table cellForRowAtIndexPath:path];
    if ([cell respondsToSelector:@selector(control)]) {
        id control = [(PSControlTableCell *)cell control];
        if ([control isKindOfClass:UISwitch.class]) [control setOnTintColor:GPAccent()];
    }
    return cell;
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] mutableCopy];
        NSDictionary *icons = rowIcons();
        for (PSSpecifier *s in _specifiers) {
            NSArray *icon = icons[[s propertyForKey:@"key"] ?: @""];
            if (icon) [s setProperty:iconTile(icon[0], icon[1]) forKey:@"iconImage"];
        }
        CFPreferencesAppSynchronize(GP_DOMAIN);
        struct utsname phone;
        uname(&phone);
        PSSpecifier *status = [PSSpecifier groupSpecifierWithName:@"Status"];
        [status setProperty:[NSString stringWithFormat:@"iOS %@, %s\nHooks: %@\nLast swipe: %@\nLast close all: %@",
            UIDevice.currentDevice.systemVersion, phone.machine, note(@"hooks"), note(@"lastSwipe"), note(@"lastAll")] forKey:@"footerText"];
        [_specifiers addObject:status];
    }
    return _specifiers;
}

- (void)resetSettings {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reset Settings?"
        message:@"Everything on this page goes back to how it was at first." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        for (PSSpecifier *s in self.specifiers) {
            NSString *key = [s propertyForKey:@"key"];
            if (key) CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, GP_DOMAIN);
        }
        CFPreferencesAppSynchronize(GP_DOMAIN);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), GP_CHANGED, NULL, NULL, YES);
        [self reloadSpecifiers];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

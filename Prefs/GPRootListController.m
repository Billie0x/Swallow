#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <sys/utsname.h>

static NSString *note(NSString *key) {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR("com.swallow.tweak")));
    return [value isKindOfClass:NSString.class] ? value : @"nothing yet";
}

@interface GPRootListController : PSListController
@end

@implementation GPRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] mutableCopy];
        CFPreferencesAppSynchronize(CFSTR("com.swallow.tweak"));
        struct utsname phone;
        uname(&phone);
        PSSpecifier *status = [PSSpecifier groupSpecifierWithName:@"Status"];
        [status setProperty:[NSString stringWithFormat:@"Swallow %@ on iOS %@, %s\nHooks: %@\nLast swipe: %@",
            [[NSBundle bundleForClass:self.class] objectForInfoDictionaryKey:@"CFBundleShortVersionString"],
            UIDevice.currentDevice.systemVersion, phone.machine, note(@"hooks"), note(@"lastSwipe")] forKey:@"footerText"];
        [_specifiers addObject:status];
    }
    return _specifiers;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadSpecifiers]; // shows the latest status
}

@end

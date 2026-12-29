#import <Preferences/PSListController.h>

@interface GPRootListController : PSListController
@end

@implementation GPRootListController

- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

@end

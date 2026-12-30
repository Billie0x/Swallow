#import <Preferences/PSSpecifier.h>
@interface PSListController : UIViewController {
    NSMutableArray *_specifiers;
}
@property (nonatomic, retain) NSArray *specifiers;
- (UITableView *)table;
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
- (void)reloadSpecifiers;
- (void)reloadSpecifierID:(NSString *)identifier animated:(BOOL)animated;
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier;
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path;
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path;
- (NSInteger)indexForIndexPath:(NSIndexPath *)path;
- (PSSpecifier *)specifierAtIndex:(NSInteger)index;
@end

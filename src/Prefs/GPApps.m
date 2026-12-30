#import "GPApps.h"
#import "GPPlayer.h"
#import "../GPPrefs.h"

@interface UIImage (GPPrivate)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundle format:(int)format scale:(CGFloat)scale;
@end

@interface NSObject (GPInstalled) // LSApplicationWorkspace and LSApplicationProxy
+ (id)defaultWorkspace;
- (NSArray *)allInstalledApplications;
+ (id)applicationProxyForIdentifier:(NSString *)bundle;
- (NSString *)applicationIdentifier;
- (NSString *)applicationType;
- (NSString *)localizedName;
- (NSArray *)appTags;
- (BOOL)isLaunchProhibited;
@end

static NSString *nameOf(id app) {
    NSString *name = [app respondsToSelector:@selector(localizedName)] ? [app localizedName] : nil;
    return name.length ? name : nil;
}

NSString *GPAppName(NSString *bundle) {
    Class proxy = NSClassFromString(@"LSApplicationProxy");
    return [proxy respondsToSelector:@selector(applicationProxyForIdentifier:)] ? nameOf([proxy applicationProxyForIdentifier:bundle]) : nil;
}

UIImage *GPAppIcon(NSString *bundle) {
    if (![UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) return nil;
    return [UIImage _applicationIconImageForBundleIdentifier:bundle format:0 scale:UIScreen.mainScreen.scale];
}

// The apps someone can open, as {identifier: name}
static NSDictionary<NSString *, NSString *> *installed(void) {
    NSMutableDictionary *found = [NSMutableDictionary new];
    Class cls = NSClassFromString(@"LSApplicationWorkspace");
    id workspace = [cls respondsToSelector:@selector(defaultWorkspace)] ? [cls defaultWorkspace] : nil;
    NSArray *all = [workspace respondsToSelector:@selector(allInstalledApplications)] ? [workspace allInstalledApplications] : nil;
    for (id app in all) {
        NSString *bundle = [app respondsToSelector:@selector(applicationIdentifier)] ? [app applicationIdentifier] : nil, *name = nameOf(app);
        NSString *type = [app respondsToSelector:@selector(applicationType)] ? [app applicationType] : nil;
        NSArray *tags = [app respondsToSelector:@selector(appTags)] ? [app appTags] : nil;
        BOOL shown = [type isEqual:@"User"] || [type isEqual:@"System"];
        if ([tags isKindOfClass:NSArray.class] && [tags containsObject:@"hidden"]) shown = NO;
        if ([app respondsToSelector:@selector(isLaunchProhibited)] && [app isLaunchProhibited]) shown = NO;
        if (shown && bundle && name) found[bundle] = name;
    }
    return found;
}

// The whole row opens the menu.
@interface GPAppCell : UITableViewCell
@property (nonatomic, readonly) UIButton *button;
@end

@implementation GPAppCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:identifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _button = [UIButton buttonWithType:UIButtonTypeCustom];
    _button.showsMenuAsPrimaryAction = YES;
    [self.contentView addSubview:_button];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _button.frame = self.contentView.bounds;
    [self.contentView bringSubviewToFront:_button];
}

@end

@interface GPAppsController () <UISearchResultsUpdating>
@end

@implementation GPAppsController {
    NSDictionary<NSString *, NSString *> *_names;
    NSMutableDictionary<NSString *, NSNumber *> *_own;
    NSArray<NSArray<NSString *> *> *_sections; // those with their own animation, and the others
    NSCache<NSString *, UIImage *> *_icons;
    NSString *_wanted;
}

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Animation per App";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.view.tintColor = GPAccent();
    _icons = [NSCache new];
    id saved = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("perApp"), GP_DOMAIN));
    _own = [saved isKindOfClass:NSDictionary.class] ? [saved mutableCopy] : [NSMutableDictionary new];
    [self.tableView registerClass:GPAppCell.class forCellReuseIdentifier:@"app"];
    UISearchController *search = [[UISearchController alloc] initWithSearchResultsController:nil];
    search.searchResultsUpdater = self;
    search.obscuresBackgroundDuringPresentation = NO;
    search.hidesNavigationBarDuringPresentation = NO;
    self.navigationItem.searchController = search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    _names = installed();
    [self sort];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)search {
    _wanted = search.searchBar.text;
    [self sort];
}

- (void)sort {
    NSMutableArray *own = [NSMutableArray new], *others = [NSMutableArray new];
    NSArray *all = [_names keysSortedByValueUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    for (NSString *bundle in all) {
        if (_wanted.length && ![_names[bundle] localizedCaseInsensitiveContainsString:_wanted]) continue;
        [_own[bundle] ? own : others addObject:bundle];
    }
    _sections = @[own, others];
    [self.tableView reloadData];
}

- (NSNumber *)effectOf:(NSString *)bundle {
    id effect = _own[bundle];
    return [effect isKindOfClass:NSNumber.class] && [effect integerValue] >= 0 && [effect integerValue] < GP_EFFECTS ? effect : nil;
}

- (void)give:(NSNumber *)effect to:(NSString *)bundle {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    _own[bundle] = effect;
    GPSave(@"perApp", _own.count ? _own : nil);
    [self sort];
}

- (UIMenu *)menuFor:(NSString *)bundle {
    NSNumber *now = [self effectOf:bundle];
    __weak GPAppsController *me = self;
    UIAction *usual = [UIAction actionWithTitle:@"Same as the Others" image:nil identifier:nil handler:^(UIAction *a) { [me give:nil to:bundle]; }];
    usual.state = now ? UIMenuElementStateOff : UIMenuElementStateOn;
    NSMutableArray *effects = [NSMutableArray new];
    for (int i = 0; i < GP_EFFECTS; i++) {
        UIAction *action = [UIAction actionWithTitle:GPEffectName((GPEffect)i) image:nil identifier:nil handler:^(UIAction *a) { [me give:@(i) to:bundle]; }];
        action.state = now && now.intValue == i ? UIMenuElementStateOn : UIMenuElementStateOff;
        [effects addObject:action];
    }
    UIMenu *first = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[usual]];
    UIMenu *rest = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:effects];
    return [UIMenu menuWithTitle:@"" children:@[first, rest]];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table { return (NSInteger)_sections.count; }
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return (NSInteger)_sections[section].count; }

- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section {
    if (!_sections[section].count) return nil;
    return section ? @"All apps" : @"With their own";
}

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    return section && !_wanted.length ? @"The others use the animation you picked, or Surprise Me." : nil;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    GPAppCell *cell = [table dequeueReusableCellWithIdentifier:@"app" forIndexPath:path];
    NSString *bundle = _sections[path.section][path.row];
    NSNumber *effect = [self effectOf:bundle];
    UIImage *icon = [_icons objectForKey:bundle];
    if (!icon && (icon = GPAppIcon(bundle))) [_icons setObject:icon forKey:bundle];
    cell.imageView.image = icon;
    cell.textLabel.text = _names[bundle];
    cell.detailTextLabel.text = effect ? GPEffectName((GPEffect)effect.intValue) : nil;
    cell.detailTextLabel.textColor = GPAccent();
    cell.button.menu = [self menuFor:bundle];
    cell.button.accessibilityLabel = _names[bundle];
    cell.button.accessibilityValue = cell.detailTextLabel.text;
    return cell;
}

@end

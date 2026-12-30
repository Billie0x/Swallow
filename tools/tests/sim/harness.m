// Watches Swallow from inside the simulator's SpringBoard. Touches.swift does the touching.
#import <dlfcn.h>
#import <notify.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import "../../../src/GPPill.h"
#import "../../../src/GPPrefs.h"
#import "../../../src/GPSwitcher.h"
#import "../../../src/GPStage.h"

@interface NSObject (GPSettingsPage) // PSListController
- (UIView *)_pageView; // SBFluidSwitcherItemContainer
- (NSArray *)specifiers;
- (NSInteger)indexOfSpecifier:(id)specifier;
- (NSIndexPath *)indexPathForIndex:(NSInteger)index;
- (id)propertyForKey:(NSString *)key;
@end

void GPTestLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *line = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    const char *path = getenv("SWALLOW_LOG") ?: "/tmp/swallow.log";
    FILE *f = fopen(path, "a");
    if (!f) return;
    fprintf(f, "%.3f %s\n", CFAbsoluteTimeGetCurrent(), line.UTF8String);
    fclose(f);
}

static id coordinator(void) {
    Class c = NSClassFromString(@"SBMainSwitcherControllerCoordinator") ?: NSClassFromString(@"SBMainSwitcherViewController");
    return ((id (*)(id, SEL))objc_msgSend)(c, @selector(sharedInstance));
}

static NSArray<UIWindow *> *windows(void) {
    NSMutableArray *all = [NSMutableArray new];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes)
        if ([scene isKindOfClass:UIWindowScene.class]) [all addObjectsFromArray:[(UIWindowScene *)scene windows]];
    return all;
}

static UIView *find(UIView *view, Class cls) {
    if ([view isKindOfClass:cls]) return view;
    for (UIView *inner in view.subviews) {
        UIView *found = find(inner, cls);
        if (found) return found;
    }
    return nil;
}

static UIView *anywhere(Class cls) {
    for (UIWindow *w in windows()) {
        UIView *found = find(w, cls);
        if (found) return found;
    }
    return nil;
}

static void dump(void) {
    NSArray *recents = [coordinator() respondsToSelector:@selector(recentAppLayouts)] ? [coordinator() recentAppLayouts] : nil;
    GPTestLog(@"DUMP recents=%lu", (unsigned long)recents.count);
    for (id layout in recents) GPTestLog(@"  app %@", [[layout valueForKey:@"allItems"] valueForKey:@"bundleIdentifier"]);
    for (UIWindow *w in windows()) if (!w.hidden) GPTestLog(@"  window %@ level %.0f alpha %.1f touch %d", NSStringFromClass(w.class), w.windowLevel, w.alpha, w.userInteractionEnabled);
    UIView *clear = anywhere(GPClear.class);
    if (!clear) { GPTestLog(@"  no undo screen"); return; }
    for (UIView *v = clear; v; v = v.superview)
        GPTestLog(@"  up %@ frame %@ alpha %.2f hidden %d z %.0f touch %d at %lu/%lu", NSStringFromClass(v.class), NSStringFromCGRect(v.frame), v.alpha,
            v.hidden, v.layer.zPosition, v.userInteractionEnabled, (unsigned long)[v.superview.subviews indexOfObject:v], (unsigned long)v.superview.subviews.count);
    UIView *pill = find(clear, GPPill.class);
    CGPoint p = [pill.window convertPoint:[pill convertPoint:CGPointMake(pill.bounds.size.width / 2, pill.bounds.size.height / 2) toView:nil] toWindow:nil];
    for (UIWindow *w in windows()) {
        UIView *hit = w.hidden ? nil : [w hitTest:[w convertPoint:p fromWindow:nil] withEvent:nil];
        if (hit) GPTestLog(@"  tap at %@ in %@ level %.0f hits %@", NSStringFromCGPoint(p), NSStringFromClass(w.class), w.windowLevel, NSStringFromClass(hit.class));
    }
}

static void cards(UIView *view) { // what lies on each card, from back to front
    if ([view isKindOfClass:NSClassFromString(@"SBFluidSwitcherItemContainer")]) {
        UIView *on = [view respondsToSelector:@selector(_pageView)] ? ((id (*)(id, SEL))objc_msgSend)(view, @selector(_pageView)) : nil;
        GPTestLog(@"  card %@ page %@ %p", NSStringFromCGRect([view convertRect:view.bounds toView:nil]), on.class, on);
        for (UIView *v in on.subviews) GPTestLog(@"    %@ z %.0f alpha %.1f hidden %d %@", v.class, v.layer.zPosition, v.alpha, v.hidden, v.layer.zPosition == 100 ? @"PICTURE" : @"");
        return;
    }
    for (UIView *inner in view.subviews) cards(inner);
}

static void on(const char *name, void (^block)(void)) {
    int token;
    notify_register_dispatch([NSString stringWithFormat:@"com.swallow.test.%s", name].UTF8String, &token, dispatch_get_main_queue(), ^(int t) {
        GPTestLog(@"---- %s", name);
        @try { block(); } @catch (NSException *e) { GPTestLog(@"threw %@", e); }
    });
}

static void set(CFStringRef key, id value) {
    CFPreferencesSetAppValue(key, (__bridge CFPropertyListRef)value, GP_DOMAIN);
    CFPreferencesAppSynchronize(GP_DOMAIN);
    [GPPrefs.shared reload];
}

// The real settings page, in a window of its own
static UIWindow *page;
static void openPage(void) {
    if (!dlopen("/System/Library/PrivateFrameworks/Preferences.framework/Preferences", RTLD_NOW | RTLD_GLOBAL) &&
        !dlopen([[NSString stringWithFormat:@"%s/System/Library/PrivateFrameworks/Preferences.framework/Preferences", getenv("SIMULATOR_ROOT") ?: ""] UTF8String], RTLD_NOW | RTLD_GLOBAL))
        GPTestLog(@"no Preferences: %s", dlerror());
    if (!dlopen(getenv("SWALLOW_PREFS"), RTLD_NOW)) { GPTestLog(@"no page: %s", dlerror()); return; }
    UIWindowScene *scene = nil;
    for (UIWindow *w in windows()) scene = scene ?: w.windowScene;
    page = [[UIWindow alloc] initWithWindowScene:scene];
    page.windowLevel = 3000;
    UIViewController *root = [NSClassFromString(@"GPRootListController") new];
    root.title = @"Swallow";
    page.rootViewController = [[UINavigationController alloc] initWithRootViewController:root];
    page.hidden = NO;
    GPTestLog(@"page %@", root);
}

static void switches(UIView *view) {
    if ([view isKindOfClass:UISwitch.class]) GPTestLog(@"  %@ on %d color %@", view.class, [(UISwitch *)view isOn], [(UISwitch *)view onTintColor]);
    for (UIView *inner in view.subviews) switches(inner);
}

static UITableView *table(void) { return (UITableView *)find(page, UITableView.class); }

static void counted(void) { // frames per second while something moves
    static CFTimeInterval last;
    static int frames;
    static double slowest;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - last > 0.5) frames = 0, slowest = 0;
    else { frames++; slowest = MAX(slowest, now - last); }
    last = now;
    if (frames == 40) GPTestLog(@"  40 frames, the slowest took %.0f ms", slowest * 1000);
}

__attribute__((constructor)) static void start(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    GPTestLog(@"in SpringBoard, iOS %@", NSProcessInfo.processInfo.operatingSystemVersionString);
    on("dump", ^{ dump(); });
    on("rim", ^{ // iOS's own island as it looks during a recording, which a simulator can't do
        for (UIWindow *w in windows()) if ([NSStringFromClass(w.class) isEqualToString:@"SBSystemApertureWindow"]) {
            CGRect r = CGRectInset([GPStage islandIn:UIScreen.mainScreen.bounds.size], -20, 0.3);
            UIView *rim = [[UIView alloc] initWithFrame:r];
            rim.backgroundColor = UIColor.blackColor;
            rim.layer.cornerRadius = r.size.height / 2;
            rim.layer.borderWidth = 1;
            rim.layer.borderColor = UIColor.lightGrayColor.CGColor;
            UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(12, r.size.height / 2 - 5, 10, 10)];
            dot.backgroundColor = UIColor.redColor;
            dot.layer.cornerRadius = 5;
            [rim addSubview:dot];
            [w addSubview:rim];
            GPTestLog(@"  rim in %@ frame %@ hidden %d", w, NSStringFromCGRect(w.frame), w.hidden);
        }
    });
    on("real", ^{
        for (UIWindow *w in windows()) if ([NSStringFromClass(w.class) isEqualToString:@"SBSystemApertureWindow"])
            GPTestLog(@"  real island %@", CATransform3DIsIdentity(w.layer.sublayerTransform) ? @"as iOS made it" : NSStringFromCGAffineTransform(CATransform3DGetAffineTransform(w.layer.sublayerTransform)));
    });
    on("cards", ^{ for (UIWindow *w in windows()) cards(w); });
    for (int i = 0; i < 11; i++) {
        on([NSString stringWithFormat:@"animation%d", i].UTF8String, ^{ set(CFSTR("animation"), @(i)); set(CFSTR("speed"), @0.25); });
    }
    for (int i = 0; i < 4; i++) {
        on([NSString stringWithFormat:@"motion%d", i].UTF8String, ^{ set(CFSTR("animation"), nil); set(CFSTR("motion"), @(i)); set(CFSTR("speed"), @0.25); });
    }
    on("normal", ^{ for (NSString *key in @[@"animation", @"speed", @"motion", @"surprise", @"perApp", @"blackHole", @"sounds"]) set((__bridge CFStringRef)key, nil); });
    on("which", ^{ GPTestLog(@"  played animation %@", [GPStage.shared valueForKey:@"_effect"]); });
    for (NSString *name in @[@"GPMotionCell", @"GPStatsCell"]) on([@"to" stringByAppendingString:name].UTF8String, ^{
        id list = ((UINavigationController *)page.rootViewController).viewControllers.firstObject;
        for (id s in [list specifiers]) if ([NSStringFromClass([s propertyForKey:@"cellClass"]) ?: @"" isEqual:name] || [[s propertyForKey:@"cellClass"] isEqual:name])
            [table() scrollToRowAtIndexPath:[list indexPathForIndex:[list indexOfSpecifier:s]] atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
    });
    on("perapp", ^{ set(CFSTR("animation"), nil); set(CFSTR("speed"), @0.25); set(CFSTR("perApp"), @{@"com.apple.mobilesafari": @(6), @"com.apple.MobileAddressBook": @(10)}); });
    on("hole", ^{ set(CFSTR("blackHole"), @YES); });
    on("nohole", ^{ set(CFSTR("blackHole"), @NO); });
    on("sounds", ^{ set(CFSTR("sounds"), @YES); });
    on("stats", ^{ GPTestLog(@"  stats %@", CFBridgingRelease(CFPreferencesCopyAppValue(GP_STATS, GP_DOMAIN))); });
    on("manystats", ^{ set(GP_STATS, @{@"total": @1204, @"apps": @{@"com.apple.mobilesafari": @311, @"com.apple.Preferences": @40}}); });
    on("clearstats", ^{ set(GP_STATS, nil); });
    on("surprise", ^{ set(CFSTR("surprise"), @YES); set(CFSTR("motion"), nil); set(CFSTR("speed"), nil); });
    on("page", ^{ openPage(); });
    on("dark", ^{ page.overrideUserInterfaceStyle = UIUserInterfaceStyleDark; });
    on("light", ^{ page.overrideUserInterfaceStyle = UIUserInterfaceStyleLight; });
    on("bottom", ^{ [table() setContentOffset:CGPointMake(0, table().contentSize.height + table().adjustedContentInset.bottom - table().bounds.size.height) animated:NO]; });
    on("top", ^{ [table() setContentOffset:CGPointMake(0, -table().adjustedContentInset.top) animated:NO]; });
    on("saved", ^{ GPTestLog(@"  saved: animation %@ motion %@ surprise %@ speed %@", CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("animation"), GP_DOMAIN)),
        CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("motion"), GP_DOMAIN)),
        CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("surprise"), GP_DOMAIN)), CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("speed"), GP_DOMAIN))); });
    on("switches", ^{ switches(page); });
    on("closepage", ^{ page.hidden = YES; page.rootViewController = nil; page = nil; });
    for (int i = 0; i < 11; i++) { // stops the preview halfway, for a picture
        on([NSString stringWithFormat:@"pose%d", i].UTF8String, ^{
            id player = ((id (*)(id, SEL))objc_msgSend)(NSClassFromString(@"GPPlayer"), NSSelectorFromString(@"shared"));
            ((void (*)(id, SEL, int))objc_msgSend)(player, NSSelectorFromString(@"choose:"), i);
            ((void (*)(id, SEL))objc_msgSend)(player, NSSelectorFromString(@"grab"));
            const double at[] = {0.33, 0.4, 0.42, 0.4, 0.24, 0.3, 0.36, 0.42, 0.42, 0.5, 0.36};
            ((void (*)(id, SEL, double))objc_msgSend)(player, NSSelectorFromString(@"drag:"), at[i]);
        });
    }
    Method take = class_getClassMethod(GPCard.class, @selector(cardOfView:));
    GPCard *(*took)(id, SEL, UIView *) = (void *)method_getImplementation(take);
    method_setImplementation(take, imp_implementationWithBlock(^(id me, UIView *view) {
        CFTimeInterval began = CACurrentMediaTime();
        GPCard *card = took(me, @selector(cardOfView:), view);
        GPTestLog(@"  copied a card %@ in %.0f ms", NSStringFromCGRect(card.frame), (CACurrentMediaTime() - began) * 1000);
        return card;
    }));
    Class stage = NSClassFromString(@"GPStage");
    Method draw = class_getInstanceMethod(stage, NSSelectorFromString(@"draw:"));
    void (*old)(id, SEL, CFTimeInterval) = (void *)method_getImplementation(draw);
    method_setImplementation(draw, imp_implementationWithBlock(^(id me, CFTimeInterval now) { old(me, NSSelectorFromString(@"draw:"), now); counted(); }));
    Method send = class_getInstanceMethod(NSClassFromString(@"SpringBoard"), @selector(sendEvent:));
    void (*sent)(id, SEL, UIEvent *) = (void *)method_getImplementation(send);
    class_replaceMethod(NSClassFromString(@"SpringBoard"), @selector(sendEvent:), imp_implementationWithBlock(^(id me, UIEvent *event) {
        if (event.type == UIEventTypeTouches) for (UITouch *t in event.allTouches) {
            CGPoint p = [t.window convertPoint:[t locationInView:nil] toWindow:nil];
            if (p.y < 70 && t.phase != UITouchPhaseMoved && t.phase != UITouchPhaseStationary)
                GPTestLog(@"  touch %ld at %@ goes to %@", (long)t.phase, NSStringFromCGPoint(p), NSStringFromClass(t.window.class));
        }
        sent(me, @selector(sendEvent:), event);
    }), method_getTypeEncoding(send));
    for (NSString *name in @[@"SPIT", @"SPIT HOME", @"SWIPE", @"PINCH", @"TAP", @"PINCH AGAIN", @"PINCH AND LEAVE"]) on(name.UTF8String, ^{});
    [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *timer) { // tells when the undo screen comes and goes
        static BOOL was;
        static CFTimeInterval last;
        CFTimeInterval now = CACurrentMediaTime();
        if (last && now - last > 5) GPTestLog(@"FROZEN for %.1f s", now - last);
        last = now;
        BOOL is = anywhere(GPClear.class) != nil;
        if (is != was) { was = is; GPTestLog(@"undo screen %@", is ? @"shown" : @"gone"); if (is) dump(); }
    }];
    on("methods", ^{
        for (NSString *name in @[@"SBMainSwitcherControllerCoordinator", @"SBFluidSwitcherViewController", @"SBFluidSwitcherItemContainer", @"SBRecentAppLayouts", @"SBAppSwitcherModel"]) {
            unsigned n = 0;
            Method *m = class_copyMethodList(NSClassFromString(name), &n);
            for (unsigned i = 0; i < n; i++) GPTestLog(@"  -[%@ %@] %s", name, NSStringFromSelector(method_getName(m[i])), method_getTypeEncoding(m[i]));
            free(m);
        }
    });
}
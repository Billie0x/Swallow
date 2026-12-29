// Watches Swallow from inside the simulator's SpringBoard. Touches.swift does the touching.
#import <notify.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "../../../src/GPPill.h"
#import "../../../src/GPSwitcher.h"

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

static void on(const char *name, void (^block)(void)) {
    int token;
    notify_register_dispatch([NSString stringWithFormat:@"com.swallow.test.%s", name].UTF8String, &token, dispatch_get_main_queue(), ^(int t) {
        GPTestLog(@"---- %s", name);
        @try { block(); } @catch (NSException *e) { GPTestLog(@"threw %@", e); }
    });
}

__attribute__((constructor)) static void start(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    GPTestLog(@"in SpringBoard, iOS %@", NSProcessInfo.processInfo.operatingSystemVersionString);
    on("dump", ^{ dump(); });
    for (NSString *name in @[@"SWIPE", @"PINCH", @"TAP", @"PINCH AGAIN", @"PINCH AND LEAVE"]) on(name.UTF8String, ^{});
    [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *timer) { // tells when the undo screen comes and goes
        static BOOL was;
        BOOL is = anywhere(GPClear.class) != nil;
        if (is != was) { was = is; GPTestLog(@"undo screen %@", is ? @"shown" : @"gone"); if (is) dump(); }
    }];
    on("methods", ^{
        for (NSString *name in @[@"SBMainSwitcherControllerCoordinator", @"SBFluidSwitcherViewController", @"SBFluidSwitcherItemContainer"]) {
            unsigned n = 0;
            Method *m = class_copyMethodList(NSClassFromString(name), &n);
            for (unsigned i = 0; i < n; i++) GPTestLog(@"  -[%@ %@] %s", name, NSStringFromSelector(method_getName(m[i])), method_getTypeEncoding(m[i]));
            free(m);
        }
    });
}
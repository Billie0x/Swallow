#import <objc/runtime.h>
#import <substrate.h>
#import "GPPrefs.h"
#import "GPSwitcher.h"

typedef SBFluidSwitcherViewController Switcher;
typedef SBFluidSwitcherItemContainer Container;

static BOOL switcherMode(id context) {
    id state = [context respondsToSelector:@selector(toLayoutState)] ? [context toLayoutState] : nil;
    return [state respondsToSelector:@selector(unlockedEnvironmentMode)] && [state unlockedEnvironmentMode] == 2;
}

#pragma mark - Hooks

static void (*origBegin)(Switcher *, SEL, id, id);
static void didBegin(Switcher *self, SEL _cmd, id transition, id context) {
    origBegin(self, _cmd, transition, context);
    if (!switcherMode(context)) [GPSwitcher.shared leaving];
}

static void (*origEnd)(Switcher *, SEL, id, id);
static void didEnd(Switcher *self, SEL _cmd, id transition, id context) {
    origEnd(self, _cmd, transition, context);
    if (switcherMode(context)) [GPSwitcher.shared opened:self];
    else [GPSwitcher.shared leaving];
}

static void (*origLayout)(Switcher *, SEL);
static void willLayout(Switcher *self, SEL _cmd) {
    origLayout(self, _cmd);
    [GPSwitcher.shared layout:self];
}

static void (*origProgress)(Switcher *, SEL, double, CGPoint, BOOL, double, Container *);
static void progressUpdated(Switcher *self, SEL _cmd, double progress, CGPoint moved, BOOL dragging, double target, Container *container) {
    origProgress(self, _cmd, progress, moved, dragging, target, container);
    if (dragging) [GPSwitcher.shared dragged:container by:progress in:self];
}

static void (*origKill)(Switcher *, SEL, Container *, long long);
static void kill_(Switcher *self, SEL _cmd, Container *container, long long reason) {
    [GPSwitcher.shared closing:container]; // does nothing if letting go already started it
    origKill(self, _cmd, container, reason);
}

static void (*origRelease)(Container *, SEL, UIScrollView *, BOOL);
static void didRelease(Container *self, SEL _cmd, UIScrollView *scrollView, BOOL decelerates) {
    origRelease(self, _cmd, scrollView, decelerates);
    [GPSwitcher.shared released:self];
}

static void (*origReuse)(Container *, SEL);
static void prepareForReuse(Container *self, SEL _cmd) {
    [GPSwitcher.shared reused:self];
    origReuse(self, _cmd);
}

#pragma mark - Setup

// Hooks a method only if it exists and takes exactly the arguments expected,
// so an iOS version that changed it keeps its normal behavior instead of crashing.
static BOOL hook(Class cls, SEL selector, const char *types, void *replacement, void *original) {
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    const char *actual = method ? method_getTypeEncoding(method) : NULL;
    char plain[128] = {0};
    size_t n = 0;
    for (const char *c = actual; c && *c && n < sizeof plain - 1; c++) {
        if (*c < '0' || *c > '9') plain[n++] = *c; // the numbers are only offsets
    }
    if (!actual || strcmp(plain, types)) {
        NSLog(@"[Swallow] not hooking %@ (%s)", NSStringFromSelector(selector), actual ?: "missing");
        return NO;
    }
    MSHookMessageEx(cls, selector, (IMP)replacement, (IMP *)original);
    return YES;
}

static void prefsChanged(CFNotificationCenterRef center, void *observer, CFNotificationName name, const void *object, CFDictionaryRef info) {
    [GPPrefs.shared reload];
    [GPSwitcher.shared settingsChanged];
}

__attribute__((constructor)) static void start(void) {
    @autoreleasepool {
        Class switcher = NSClassFromString(@"SBFluidSwitcherViewController");
        Class container = NSClassFromString(@"SBFluidSwitcherItemContainer");
        if (!switcher || !container) {
            NSLog(@"[Swallow] no App Switcher classes on this iOS version, doing nothing");
            return;
        }
        // Without this one a hidden card could stay hidden when it is used again.
        if (!hook(container, @selector(prepareForReuse), "v@:", prepareForReuse, &origReuse)) return;

        hook(container, @selector(scrollViewDidEndDragging:willDecelerate:), "v@:@B", didRelease, &origRelease);
        hook(switcher, @selector(killContainer:forReason:), "v@:@q", kill_, &origKill);
        hook(switcher, @selector(scrollViewKillingProgressUpdated:translation:isDragging:decelerationTargetProgress:forContainer:),
             "v@:d{CGPoint=dd}Bd@", progressUpdated, &origProgress);
        hook(switcher, @selector(viewWillLayoutSubviews), "v@:", willLayout, &origLayout);
        hook(switcher, @selector(layoutStateTransitionCoordinator:transitionDidBeginWithTransitionContext:), "v@:@@", didBegin, &origBegin);
        hook(switcher, @selector(layoutStateTransitionCoordinator:transitionDidEndWithTransitionContext:), "v@:@@", didEnd, &origEnd);

        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, prefsChanged, GP_CHANGED, NULL,
            CFNotificationSuspensionBehaviorCoalesce);
    }
}

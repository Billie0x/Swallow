#import <objc/runtime.h>
#import <substrate.h>
#import "GPMouth.h"
#import "GPPrefs.h"
#import "GPSound.h"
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

static void (*origKill)(Switcher *, SEL, Container *, long long);
static void kill_(Switcher *self, SEL _cmd, Container *container, long long reason) {
    [GPSwitcher.shared closing:container]; // does nothing if letting go already started it
    origKill(self, _cmd, container, reason);
}

static void (*origScroll)(Container *, SEL, UIScrollView *);
static void didScroll(Container *self, SEL _cmd, UIScrollView *scrollView) {
    origScroll(self, _cmd, scrollView);
    [GPSwitcher.shared scrolled:self with:scrollView];
}

static void (*origLetGo)(Container *, SEL, UIScrollView *, CGPoint, CGPoint *);
static void willLetGo(Container *self, SEL _cmd, UIScrollView *scrollView, CGPoint velocity, CGPoint *target) {
    origLetGo(self, _cmd, scrollView, velocity, target); // may change the target
    if (target) [GPSwitcher.shared lettingGo:self of:scrollView toward:target];
}

static void (*origSlow)(Container *, SEL, UIScrollView *);
static void willSlow(Container *self, SEL _cmd, UIScrollView *scrollView) {
    origSlow(self, _cmd, scrollView);
    [GPSwitcher.shared slowing:self];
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

// On the way to the island all of a card shows, also what the one in front covered. Leaving it out has to stop
// long before the card is copied, since waiting for a new picture then can take seconds.
static void (*origTrim)(Container *, SEL, BOOL);
static void setTrimmed(Container *self, SEL _cmd, BOOL trimmed) {
    origTrim(self, _cmd, trimmed && !GPPrefs.shared.enabled);
}

static void (*origEvent)(UIApplication *, SEL, UIEvent *);
static void sendEvent(UIApplication *self, SEL _cmd, UIEvent *event) {
    [GPMouth saw:event];
    origEvent(self, _cmd, event);
}

#pragma mark - Setup

// Hooks a method only if it exists and takes exactly the arguments expected,
// so an iOS version that changed it keeps its normal behavior instead of crashing.
static NSMutableArray *missing;
static BOOL hook(Class cls, SEL selector, const char *types, void *replacement, void *original) {
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    const char *actual = method ? method_getTypeEncoding(method) : NULL;
    char plain[128] = {0};
    size_t n = 0;
    for (const char *c = actual; c && *c && n < sizeof plain - 1; c++) {
        if (*c == 'N' && c[1] == '^') continue;    // says "inout", which changes nothing
        if (*c < '0' || *c > '9') plain[n++] = *c; // the numbers are only offsets
    }
    if (!actual || strcmp(plain, types)) {
        [missing addObject:[NSString stringWithFormat:@"%@ (%s)", NSStringFromSelector(selector), actual ?: "missing"]];
        return NO;
    }
    MSHookMessageEx(cls, selector, (IMP)replacement, (IMP *)original);
    return YES;
}

static void prefsChanged(CFNotificationCenterRef center, void *observer, CFNotificationName name, const void *object, CFDictionaryRef info) {
    GPPrefs *prefs = GPPrefs.shared;
    BOOL sounded = prefs.sounds;
    NSInteger was = prefs.animation;
    [prefs reload];
    if (prefs.sounds && (!sounded || was != prefs.animation)) GPPlay((int)prefs.animation); // so it can be heard while choosing
    [GPSwitcher.shared settingsChanged];
}

__attribute__((constructor)) static void start(void) {
    @autoreleasepool {
        Class switcher = NSClassFromString(@"SBFluidSwitcherViewController");
        Class container = NSClassFromString(@"SBFluidSwitcherItemContainer");
        if (!switcher || !container) {
            GPNote(CFSTR("hooks"), @"no App Switcher classes");
            return;
        }
        missing = [NSMutableArray new];
        // Without this one a hidden card could stay hidden when it is used again.
        if (!hook(container, @selector(prepareForReuse), "v@:", prepareForReuse, &origReuse)) {
            GPNote(CFSTR("hooks"), missing.firstObject);
            return;
        }

        hook(container, @selector(scrollViewDidEndDragging:willDecelerate:), "v@:@B", didRelease, &origRelease);
        hook(switcher, @selector(killContainer:forReason:), "v@:@q", kill_, &origKill);
        hook(container, @selector(scrollViewDidScroll:), "v@:@", didScroll, &origScroll);
        hook(container, @selector(scrollViewWillEndDragging:withVelocity:targetContentOffset:), "v@:@{CGPoint=dd}^{CGPoint=dd}", willLetGo, &origLetGo);
        hook(container, @selector(scrollViewWillBeginDecelerating:), "v@:@", willSlow, &origSlow);
        hook(switcher, @selector(viewWillLayoutSubviews), "v@:", willLayout, &origLayout);
        hook(switcher, @selector(layoutStateTransitionCoordinator:transitionDidBeginWithTransitionContext:), "v@:@@", didBegin, &origBegin);
        hook(switcher, @selector(layoutStateTransitionCoordinator:transitionDidEndWithTransitionContext:), "v@:@@", didEnd, &origEnd);

        hook(NSClassFromString(@"SpringBoard"), @selector(sendEvent:), "v@:@", sendEvent, &origEvent);

        if ([container instancesRespondToSelector:@selector(setClipsToUnobscuredMargin:)])
            hook(container, @selector(setClipsToUnobscuredMargin:), "v@:B", setTrimmed, &origTrim);

        GPNote(CFSTR("hooks"), missing.count ? [missing componentsJoinedByString:@", "] : @"all found");

        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, prefsChanged, GP_CHANGED, NULL,
            CFNotificationSuspensionBehaviorCoalesce);
    }
}

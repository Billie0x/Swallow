#import "GPSwitcher.h"
#import <objc/runtime.h>
#import "GPPill.h"
#import "GPPrefs.h"
#import "GPStage.h"

static const CGFloat kHoldLift = 50;         // how far up the finger has to be, in points
static const CGFloat kHoldStill = 5;         // how much it may move meanwhile
static const NSTimeInterval kHoldTime = 0.6;
static const NSUInteger kMostCards = 8;      // more than this are never visible at once
static NSString *const kHidden = @"com.swallow.hidden";

static char swallowedKey;

static void after(NSTimeInterval delay, void (^block)(void)) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), block);
}

static SBMainSwitcherControllerCoordinator *coordinator(void) {
    Class c = NSClassFromString(@"SBMainSwitcherControllerCoordinator") ?: NSClassFromString(@"SBMainSwitcherViewController");
    return [c respondsToSelector:@selector(sharedInstance)] ? [c sharedInstance] : nil;
}

static NSArray<SBAppLayout *> *recents(void) {
    id c = coordinator();
    NSArray *all = [c respondsToSelector:@selector(recentAppLayouts)] ? [c recentAppLayouts] : nil;
    return [all isKindOfClass:NSArray.class] ? all.copy : nil;
}

static NSSet<NSString *> *bundles(SBAppLayout *layout) {
    NSMutableSet *found = [NSMutableSet new];
    if (![layout respondsToSelector:@selector(allItems)]) return found;
    for (SBDisplayItem *item in layout.allItems) {
        NSString *bundle = [item respondsToSelector:@selector(bundleIdentifier)] ? item.bundleIdentifier : nil;
        if (bundle) [found addObject:bundle];
    }
    return found;
}

static NSString *playingApp(void) {
    Class media = NSClassFromString(@"SBMediaController");
    SBMediaController *c = [media respondsToSelector:@selector(sharedInstance)] ? [media sharedInstance] : nil;
    if (![c respondsToSelector:@selector(isPlaying)] || ![c respondsToSelector:@selector(nowPlayingApplication)] || !c.isPlaying) return nil;
    SBApplication *app = c.nowPlayingApplication;
    return [app respondsToSelector:@selector(bundleIdentifier)] ? app.bundleIdentifier : nil;
}

// An animation hides the card whatever SpringBoard sets on it meanwhile, and leaves no trace once removed.
static void hide(UIView *container) {
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
    a.fromValue = a.toValue = @0;
    a.duration = 1;
    a.fillMode = kCAFillModeForwards;
    a.removedOnCompletion = NO;
    [container.layer addAnimation:a forKey:kHidden];
    objc_setAssociatedObject(container, &swallowedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void unhide(UIView *container) {
    [container.layer removeAnimationForKey:kHidden];
    objc_setAssociatedObject(container, &swallowedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL swallowed(UIView *container) {
    return objc_getAssociatedObject(container, &swallowedKey) != nil;
}

static UIView *pageOf(SBFluidSwitcherItemContainer *container) {
    UIView *page = [container respondsToSelector:@selector(_pageView)] ? [container _pageView] : nil;
    return page ?: container;
}

static BOOL headedOut(SBFluidSwitcherItemContainer *container) {
    return [container respondsToSelector:@selector(isDeceleratingTowardsKillZone)] && container.isDeceleratingTowardsKillZone;
}

@implementation GPSwitcher {
    __weak SBFluidSwitcherViewController *_switcher;
    __weak UIWindowScene *_scene;
    GPPill *_pill;
    BOOL _open, _closing;

    __weak SBFluidSwitcherItemContainer *_held;
    CGFloat _heldAt, _lastOffset;
    NSUInteger _hold; // tells an old timer that the finger has moved since
    BOOL _armed;

    // For bringing the apps back
    NSArray<SBAppLayout *> *_before, *_closed;
    GPCard *_front;
}

+ (instancetype)shared {
    static GPSwitcher *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

#pragma mark - The button

- (void)opened:(SBFluidSwitcherViewController *)switcher {
    _switcher = switcher;
    _scene = switcher.viewIfLoaded.window.windowScene ?: _scene;
    _open = YES;
    [GPToast hide];
    [self updatePill];
}

- (void)leaving {
    _open = NO;
    [self disarm];
    [self updatePill];
}

- (void)settingsChanged {
    if (!GPPrefs.shared.enabled) [self disarm];
    [self updatePill];
}

- (void)updatePill {
    SBFluidSwitcherViewController *switcher = _switcher;
    GPPrefs *prefs = GPPrefs.shared;
    BOOL some = [switcher respondsToSelector:@selector(appLayouts)] && switcher.appLayouts.count > 0;
    BOOL show = prefs.enabled && _open && !_closing && some && (prefs.button || _armed);
    if (!show) {
        GPPill *old = _pill;
        _pill = nil;
        old.userInteractionEnabled = NO;
        [UIView animateWithDuration:0.15 animations:^{ old.alpha = 0; } completion:^(BOOL finished) { [old removeFromSuperview]; }];
        return;
    }
    BOOL fresh = !_pill;
    if (fresh) {
        __weak GPSwitcher *me = self;
        _pill = [GPPill pillWithSymbol:@"xmark" text:@"Close All" action:^{
            GPSwitcher *strong = me;
            if (strong) [strong closeAll:strong->_switcher];
        }];
        _pill.alpha = 0;
    }
    if (_pill.superview != switcher.view) [switcher.view addSubview:_pill];
    [_pill setSymbol:_armed ? @"arrow.up.to.line" : @"xmark" text:_armed ? @"Let go to close all" : @"Close All"];
    [self layout:switcher];
    GPPill *pill = _pill;
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
        animations:^{ pill.alpha = 1; } completion:nil];
}

- (void)layout:(SBFluidSwitcherViewController *)switcher {
    if (!_pill || _pill.superview != switcher.view) return;
    CGSize size = switcher.view.bounds.size, own = [_pill sizeThatFits:size];
    BOOL pad = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad;
    // The Dock covers the bottom on iPad. Phones with a Home button have less room there.
    CGFloat y = pad ? 28 + own.height / 2 : size.height - own.height / 2 - (size.height / MAX(size.width, 1) > 1.9 ? 30 : 10);
    _pill.bounds = CGRectMake(0, 0, own.width, own.height);
    _pill.center = CGPointMake(size.width / 2, y);
    if (switcher.view.subviews.lastObject != _pill) [switcher.view bringSubviewToFront:_pill];
}

#pragma mark - One card

- (BOOL)animates:(SBFluidSwitcherItemContainer *)container {
    if (!GPPrefs.shared.enabled || !container.window) return NO;
    CGSize size = container.window.bounds.size; // the island is at the side of a phone held sideways
    return UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad || size.height > size.width;
}

- (void)closing:(SBFluidSwitcherItemContainer *)container {
    [self swallow:container because:@"closed"];
}

- (void)swallow:(SBFluidSwitcherItemContainer *)container because:(NSString *)reason {
    if (_closing || !container || swallowed(container) || ![self animates:container]) return;
    GPCard *card = [GPCard cardOfView:pageOf(container)];
    GPNote(CFSTR("lastSwipe"), [reason stringByAppendingString:card ? @"" : @", too late"]);
    if (!card) return;
    _scene = container.window.windowScene ?: _scene;
    hide(container);
    // iOS goes on closing the card by itself; only its look is replaced.
    [GPStage.shared swallow:@[card] inScene:_scene done:nil];
    __weak SBFluidSwitcherItemContainer *weak = container;
    after(1.5, ^{ // if iOS kept it after all, show it again
        SBFluidSwitcherItemContainer *left = weak;
        if (left && !self->_closing) unhide(left);
        [self updatePill];
    });
}

- (void)reused:(SBFluidSwitcherItemContainer *)container {
    unhide(container);
}

#pragma mark - Following the finger

// The finger lets go, and iOS has decided where the card goes: back, or off the screen.
- (void)lettingGo:(SBFluidSwitcherItemContainer *)container of:(UIScrollView *)scrollView toward:(CGPoint)target {
    if (_armed || !container.window) return;
    CGFloat scale = [scrollView convertRect:CGRectMake(0, 0, 100, 100) toView:nil].size.height / 100; // cards are drawn smaller
    CGFloat bottom = CGRectGetMaxY([GPCard frameOfView:pageOf(container)]) - (target.y - scrollView.contentOffset.y) * scale;
    if (bottom < container.window.bounds.size.height * 0.15) [self swallow:container because:@"let go"];
}

- (void)slowing:(SBFluidSwitcherItemContainer *)container {
    if (!_armed && headedOut(container)) [self swallow:container because:@"slowing"];
}

- (void)scrolled:(SBFluidSwitcherItemContainer *)container with:(UIScrollView *)scrollView {
    CGFloat offset = scrollView.contentOffset.y;
    BOOL up = offset > _lastOffset;
    _lastOffset = offset;
    if (scrollView.isTracking) {
        [self held:container at:-[scrollView.panGestureRecognizer translationInView:nil].y];
    } else if (scrollView.isDecelerating && up && !_closing && !swallowed(container) && container.window) {
        // In case letting go didn't tell: catch the card before it is gone.
        CGFloat bottom = CGRectGetMaxY([GPCard frameOfView:pageOf(container)]);
        if (headedOut(container) || bottom < container.window.bounds.size.height * 0.4) [self swallow:container because:@"flying"];
    }
}

#pragma mark - Holding a card up

- (void)held:(SBFluidSwitcherItemContainer *)container at:(CGFloat)lift {
    if (!GPPrefs.shared.enabled || !GPPrefs.shared.hold || _closing) return;
    if (_armed) {
        if (lift < kHoldLift * 0.6) [self disarm]; // pulled back down
        return;
    }
    if (lift < kHoldLift) {
        _hold++;
        _held = nil;
        return;
    }
    if (_held == container && fabs(lift - _heldAt) < kHoldStill) return;
    _held = container;
    _heldAt = lift;
    NSUInteger mine = ++_hold;
    after(kHoldTime, ^{
        if (self->_hold != mine || !self->_held || self->_closing) return;
        self->_armed = YES;
        if (GPPrefs.shared.haptics) [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy] impactOccurred];
        [self updatePill];
    });
}

- (void)disarm {
    _hold++;
    _held = nil;
    if (!_armed) return;
    _armed = NO;
    [self updatePill];
}

- (void)released:(SBFluidSwitcherItemContainer *)container {
    BOOL all = _armed;
    [self disarm];
    if (all) [self closeAll:_switcher];
    else if (headedOut(container)) [self swallow:container because:@"released"];
}

#pragma mark - All of them

- (void)closeAll:(SBFluidSwitcherViewController *)switcher {
    if (_closing || !GPPrefs.shared.enabled || !switcher) return;
    NSArray<SBAppLayout *> *all = recents();
    if (!all.count && [switcher respondsToSelector:@selector(appLayouts)]) all = switcher.appLayouts.copy;
    NSString *playing = GPPrefs.shared.keepPlaying ? playingApp() : nil;
    NSMutableArray<SBAppLayout *> *closing = [NSMutableArray new];
    for (SBAppLayout *layout in all) {
        if (!playing || ![bundles(layout) containsObject:playing]) [closing addObject:layout];
    }
    if (!closing.count) return;

    _closing = YES;
    _scene = switcher.view.window.windowScene ?: _scene;
    [self updatePill];

    // The cards on the screen, from front to back
    NSMutableArray<SBFluidSwitcherItemContainer *> *visible = [NSMutableArray new];
    for (SBAppLayout *layout in closing) {
        SBFluidSwitcherItemContainer *container = [self containerFor:layout in:switcher];
        if (container && !swallowed(container) && [self animates:container]) [visible addObject:container];
    }
    [visible sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        if (a.superview != b.superview) return NSOrderedSame;
        NSArray *order = a.superview.subviews;
        return [@([order indexOfObjectIdenticalTo:b]) compare:@([order indexOfObjectIdenticalTo:a])];
    }];
    NSMutableArray<GPCard *> *cards = [NSMutableArray new];
    for (SBFluidSwitcherItemContainer *container in visible) {
        GPCard *card = cards.count < kMostCards ? [GPCard cardOfView:pageOf(container)] : nil;
        if (card) [cards addObject:card];
    }
    for (UIView *container in visible) hide(container);

    _before = all;
    _closed = closing;
    _front = cards.firstObject;
    [GPStage.shared swallow:cards inScene:_scene done:^{ [self finishClosing:switcher keeping:all.count - closing.count]; }];
}

- (SBFluidSwitcherItemContainer *)containerFor:(SBAppLayout *)layout in:(SBFluidSwitcherViewController *)switcher {
    return [switcher respondsToSelector:@selector(_itemContainerForAppLayoutIfExists:)] ? [switcher _itemContainerForAppLayoutIfExists:layout] : nil;
}

- (void)finishClosing:(SBFluidSwitcherViewController *)switcher keeping:(NSUInteger)kept {
    NSArray<SBAppLayout *> *closing = _closed;
    BOOL kills = [switcher respondsToSelector:@selector(killContainer:forReason:)];
    @try {
        NSArray *now = recents();
        for (SBAppLayout *layout in closing) {
            if (now && ![now containsObject:layout]) continue; // iOS closed it already
            SBFluidSwitcherItemContainer *container = kills ? [self containerFor:layout in:switcher] : nil;
            if (container) [switcher killContainer:container forReason:0]; // as if swiped away
            else [self remove:layout];
        }
    } @catch (NSException *e) {
        NSLog(@"[Swallow] closing failed: %@", e);
    }

    after(0.6, ^{
        @try {
            NSArray *left = recents();
            for (SBAppLayout *layout in closing) {
                if ([left containsObject:layout]) [self remove:layout];
            }
            id c = coordinator();
            if (!kept && !recents().count && [self switcherVisible] &&
                [c respondsToSelector:@selector(dismissMainSwitcherNoninteractivelyAnimated:)]) {
                [c dismissMainSwitcherNoninteractivelyAnimated:YES];
            }
        } @catch (NSException *e) {
            NSLog(@"[Swallow] closing failed: %@", e);
        }
        NSArray *left = recents();
        NSMutableArray *gone = [NSMutableArray new];
        for (SBAppLayout *layout in closing) {
            SBFluidSwitcherItemContainer *container = [self containerFor:layout in:switcher];
            if (container) unhide(container); // iOS kept this one, so it has to be visible
            if (![left containsObject:layout]) [gone addObject:layout];
        }
        self->_closed = gone;
        self->_closing = NO;
        [self updatePill];
        BOOL canUndo = [self recentsModel] != nil;
        if (gone.count && canUndo && GPPrefs.shared.undo) {
            [GPToast showInScene:self->_scene count:gone.count undo:^{ [self bringBack]; } gone:^{ [self forget]; }];
        } else {
            [self forget];
        }
    });
}

- (void)remove:(SBAppLayout *)layout {
    id c = coordinator();
    if ([c respondsToSelector:@selector(_removeAppLayout:forReason:)]) [c _removeAppLayout:layout forReason:0];
}

#pragma mark - And back

- (SBRecentAppLayouts *)recentsModel {
    id c = coordinator();
    id model = [c respondsToSelector:@selector(_recentAppLayoutsController)] ? [c _recentAppLayoutsController] : nil;
    return [model respondsToSelector:@selector(addAppLayout:atIndex:)] ? model : nil;
}

- (void)forget {
    _before = _closed = nil;
    _front = nil;
}

// Puts the cards back in the App Switcher. The apps start again when they are opened.
- (void)bringBack {
    NSArray<SBAppLayout *> *before = _before, *closed = _closed;
    GPCard *front = _front;
    [self forget];
    SBRecentAppLayouts *model = [self recentsModel];
    if (!model || !closed.count) return;
    @try {
        NSMutableSet *present = [NSMutableSet new]; // apps opened again in the meantime
        for (SBAppLayout *layout in recents()) [present unionSet:bundles(layout)];
        for (SBAppLayout *layout in closed) {
            if ([bundles(layout) intersectsSet:present]) continue;
            NSUInteger place = [before indexOfObjectIdenticalTo:layout], count = recents().count;
            [model addAppLayout:layout atIndex:MIN(place, count)];
        }
        id c = coordinator();
        if ([c respondsToSelector:@selector(_rebuildAppListCache)]) [c _rebuildAppListCache];
    } @catch (NSException *e) {
        NSLog(@"[Swallow] bringing back failed: %@", e);
        return;
    }
    if (front) {
        [GPStage.shared pour:front inScene:_scene landed:^{ [self openSwitcher]; }];
    } else {
        [self openSwitcher];
    }
}

- (BOOL)switcherVisible {
    id c = coordinator();
    return [c respondsToSelector:@selector(isAnySwitcherVisible)] ? [c isAnySwitcherVisible] : _open; // missing on some versions
}

- (void)openSwitcher {
    id c = coordinator();
    if ([self switcherVisible]) return; // the next call is a toggle
    if ([c respondsToSelector:@selector(toggleMainSwitcherNoninteractivelyWithSource:animated:windowScene:)] && _scene) {
        [c toggleMainSwitcherNoninteractivelyWithSource:1 animated:YES windowScene:_scene];
    } else if ([c respondsToSelector:@selector(toggleMainSwitcherNoninteractivelyWithSource:animated:)]) {
        [c toggleMainSwitcherNoninteractivelyWithSource:1 animated:YES];
    }
}

@end

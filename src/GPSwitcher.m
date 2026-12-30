#import "GPSwitcher.h"
#import <objc/runtime.h>
#import "GPMouth.h"
#import "GPPill.h"
#import "GPPrefs.h"
#import "GPStage.h"

static const CGFloat kPullFrom = 8, kPullFull = 90; // how far the finger drags a card before it reaches for the island, and is stuck to it
static const CGFloat kPinchFull = 0.5;       // how much closer the fingers get for a full pinch
static const double kPinchArm = 0.8, kPinchDisarm = 0.55;
static const CGFloat kHoldLift = 50;         // how far up the finger has to be, in points
static const CGFloat kHoldStill = 5;         // how much it may move meanwhile
static const NSTimeInterval kHoldTime = 0.6;
static const NSTimeInterval kUndoTime = 5;
static const NSTimeInterval kSpitTime = 8;    // how long a swiped app can come back out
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

@interface NSObject (GPWorkspace)
+ (id)defaultWorkspace;
- (BOOL)openApplicationWithBundleID:(NSString *)bundle;
- (void)_addAppLayoutToFront:(SBAppLayout *)layout;
- (void)_insertAppLayout:(SBAppLayout *)layout atIndex:(NSUInteger)index contentViewController:(id)controller modelMutationBlock:(void (^)(void))change completion:(void (^)(void))completion;
- (void)noteAppLayoutsDidChange;@end

static SBAppLayout *layoutOf(SBFluidSwitcherItemContainer *container) {
    return [container respondsToSelector:@selector(appLayout)] ? container.appLayout : nil;
}

static NSString *bundleOf(SBApplication *app) {
    return [app respondsToSelector:@selector(bundleIdentifier)] ? app.bundleIdentifier : nil;
}

static NSString *playingApp(void) {
    Class media = NSClassFromString(@"SBMediaController");
    SBMediaController *c = [media respondsToSelector:@selector(sharedInstance)] ? [media sharedInstance] : nil;
    if (![c respondsToSelector:@selector(isPlaying)] || ![c respondsToSelector:@selector(nowPlayingApplication)] || !c.isPlaying) return nil;
    return bundleOf(c.nowPlayingApplication);
}

static NSString *openApp(void) {
    UIApplication *board = UIApplication.sharedApplication;
    return [board respondsToSelector:@selector(_accessibilityFrontMostApplication)] ? bundleOf([board _accessibilityFrontMostApplication]) : nil;
}

// An animation hides the card whatever SpringBoard sets on it meanwhile, and leaves no trace once removed.
static void hide(UIView *container) {
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
    a.fromValue = a.toValue = @0;
    a.duration = 1;
    a.fillMode = kCAFillModeForwards;
    a.removedOnCompletion = NO;
    [container.layer addAnimation:a forKey:kHidden];
    objc_setAssociatedObject(container, &swallowedKey, [NSObject new], OBJC_ASSOCIATION_RETAIN_NONATOMIC); // a new one each time
}

static void unhide(UIView *container) {
    [container.layer removeAnimationForKey:kHidden];
    objc_setAssociatedObject(container, &swallowedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL hidden(UIView *container) {
    return objc_getAssociatedObject(container, &swallowedKey) != nil;
}

static UIView *pageOf(SBFluidSwitcherItemContainer *container) {
    UIView *page = [container respondsToSelector:@selector(_pageView)] ? [container _pageView] : nil;
    return page ?: container;
}

static GPCard *cardOf(SBFluidSwitcherItemContainer *container) {
    GPCard *card = [GPCard cardOfView:pageOf(container)];
    card.bundle = bundles(layoutOf(container)).anyObject;
    return card;
}

static char spareKey;

// For one card on its own. iOS may delete its picture of an app that closes, so this keeps one for the way back.
static GPCard *cardToKeep(SBFluidSwitcherItemContainer *container) {
    GPCard *card = cardOf(container);
    if (card && GPPrefs.shared.spitBack) objc_setAssociatedObject(card, &spareKey, [pageOf(container) snapshotViewAfterScreenUpdates:NO], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return card;
}

static BOOL headedOut(SBFluidSwitcherItemContainer *container) {
    return [container respondsToSelector:@selector(isDeceleratingTowardsKillZone)] && container.isDeceleratingTowardsKillZone;
}

// Ends any scrolling a finger has started, so that a pinch doesn't also drag cards around.
static void stopScrolling(UIView *view, int depth) {
    if ([view isKindOfClass:UIScrollView.class]) {
        UIGestureRecognizer *pan = [(UIScrollView *)view panGestureRecognizer];
        if (pan.state == UIGestureRecognizerStateBegan || pan.state == UIGestureRecognizerStateChanged) {
            pan.enabled = NO;
            pan.enabled = YES;
        }
    }
    if (depth > 0) for (UIView *inner in view.subviews) stopScrolling(inner, depth - 1);
}

// An app that was swiped away, and can still come back out
@interface GPMeal : NSObject
@property (nonatomic, strong) SBAppLayout *layout;
@property (nonatomic, strong) GPCard *card;
@property (nonatomic) CFTimeInterval at;
@property (nonatomic) NSUInteger place; // among all apps, the newest first
@property (nonatomic, strong) UIView *picture;
@end
@implementation GPMeal
@end

@interface GPSwitcher () <UIGestureRecognizerDelegate>
@end

@implementation GPSwitcher {
    __weak SBFluidSwitcherViewController *_switcher;
    __weak UIWindowScene *_scene;
    UIPinchGestureRecognizer *_pinch;
    GPPill *_hint;
    BOOL _open, _pinching;

    // The cards that are stretched toward the island right now, and their pictures
    NSArray<SBFluidSwitcherItemContainer *> *_pulled;
    NSArray<GPCard *> *_pulledCards;

    __weak SBFluidSwitcherItemContainer *_held;
    CGFloat _heldAt, _lastOffset;
    NSUInteger _hold; // tells an old timer that the finger has moved since
    BOOL _armed;      // letting go closes all

    // While closing all. The apps are only closed for real when it is too late to bring them back.
    BOOL _closing;
    NSArray<SBAppLayout *> *_toClose;
    NSArray<SBFluidSwitcherItemContainer *> *_gone;
    NSArray<GPCard *> *_goneCards;
    NSArray<UIView *> *_goneNames;
    BOOL _finishing;
    NSMutableArray<GPMeal *> *_meals; // the last one is the newest
    NSMapTable<SBFluidSwitcherItemContainer *, UIView *> *_pictures; // on cards that came back
    GPMouth *_mouth;
    GPClear *_clear;
}

+ (instancetype)shared {
    static GPSwitcher *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

#pragma mark - The App Switcher opens and closes

- (void)opened:(SBFluidSwitcherViewController *)switcher {
    BOOL again = !_open;
    _switcher = switcher;
    _scene = switcher.viewIfLoaded.window.windowScene ?: _scene;
    _open = YES;
    if (!_pinch) {
        _pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinched:)];
        _pinch.delegate = self;
    }
    if (_pinch.view != switcher.view) [switcher.view addGestureRecognizer:_pinch]; // also takes it off the old one
    if (again && _clear.small) [self closeForReal]; // back in the App Switcher without having asked for them
}

- (void)leaving {
    _open = NO;
    [self takeOffPictures:nil]; // the app itself is about to show
    [self disarm];
    if (!_closing) [self letGo];
    [_clear shrink]; // the offer stands, also on the Home Screen
    [GPStage.shared digest];
    after(0.6, ^{ if (!self->_open && openApp()) [self forgetMeals]; }); // the island belongs to that app now
}

- (void)settingsChanged {
    [self disarm];
    if (!GPPrefs.shared.enabled || !GPPrefs.shared.spitBack) [self forgetMeals];
}

- (void)layout:(SBFluidSwitcherViewController *)switcher {
    [self keepPictures];
    UIView *root = switcher.view;
    if (_hint.superview == root) {
        CGSize size = root.bounds.size, own = [_hint sizeThatFits:size];
        BOOL pad = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad;
        // The Dock covers the bottom on iPad. Phones with a Home button have less room there.
        CGFloat y = pad ? 28 + own.height / 2 : size.height - own.height / 2 - (size.height / MAX(size.width, 1) > 1.9 ? 30 : 10);
        _hint.bounds = CGRectMake(0, 0, own.width, own.height);
        _hint.center = CGPointMake(size.width / 2, y);
    }
    if (_clear.superview == root) _clear.frame = root.bounds;
    UIView *top = _clear ?: _hint;
    if (top.superview == root && root.subviews.lastObject != top) [root bringSubviewToFront:top];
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
    if (_closing || _pinching || !container) return;
    BOOL pulled = [_pulled containsObject:container];
    if ((pulled ? _pulled.count > 1 : hidden(container)) || ![self animates:container]) return;
    _scene = container.window.windowScene ?: _scene;
    // iOS goes on closing the card by itself; only its look is replaced.
    if (pulled) {
        GPNote(CFSTR("lastSwipe"), [reason stringByAppendingString:@", connected"]);
        [self ate:_pulledCards.firstObject of:container];
        _pulled = nil;
        _pulledCards = nil;
        [GPStage.shared swallowHeldAnd:@[] all:NO inScene:_scene done:nil];
    } else {
        GPCard *card = cardToKeep(container);
        GPNote(CFSTR("lastSwipe"), [reason stringByAppendingString:card ? @"" : @", too late"]);
        if (!card) return;
        hide(container);
        [self ate:card of:container];
        [GPStage.shared swallow:@[card] inScene:_scene done:nil];
    }
    __weak SBFluidSwitcherItemContainer *weak = container;
    __weak id mine = objc_getAssociatedObject(container, &swallowedKey);
    after(3, ^{ // if iOS kept it after all, show it again
        SBFluidSwitcherItemContainer *left = weak;
        id now = left ? objc_getAssociatedObject(left, &swallowedKey) : nil;
        if (now && now == mine && !self->_closing && ![self->_pulled containsObject:left]) unhide(left);
    });
}

#pragma mark - Spit it back

- (void)ate:(GPCard *)card of:(SBFluidSwitcherItemContainer *)container {
    SBAppLayout *layout = layoutOf(container);
    GPCount(bundles(layout), 1);
    if (!layout || !card || !GPPrefs.shared.spitBack) return;
    GPMeal *meal = [GPMeal new];
    meal.layout = layout;
    meal.card = card;
    meal.picture = objc_getAssociatedObject(card, &spareKey);
    meal.at = CACurrentMediaTime();
    meal.place = [recents() indexOfObject:layout];
    if (!_meals) _meals = [NSMutableArray new];
    [_meals addObject:meal];
    if (_meals.count > 5) [_meals removeObjectAtIndex:0];
    [self offerMeals];
}

- (void)offerMeals {
    GPMeal *newest = _meals.lastObject;
    if (!newest) {
        [_mouth close];
        _mouth = nil;
        return;
    }
    if (!_mouth) _mouth = [GPMouth mouthInScene:_scene held:^{ [self spit]; }];
    CFTimeInterval now = CACurrentMediaTime();
    after(kSpitTime, ^{
        if (self->_meals.lastObject == newest && CACurrentMediaTime() - now >= kSpitTime - 0.1) [self forgetMeals];
    });
}

- (void)forgetMeals {
    [_meals removeAllObjects];
    [self offerMeals];
}

- (void)spit {
    GPMeal *meal = _meals.lastObject;
    if (!meal || _closing || _pinching || _pulled) return;
    [_meals removeLastObject];
    NSTimeInterval early = 0.8 - (CACurrentMediaTime() - meal.at); // iOS may still be closing it
    after(MAX(early, 0), ^{ [self putBack:meal]; });
    [self offerMeals];
}

- (void)putBack:(GPMeal *)meal {
    if (_closing) return;
    GPCount(bundles(meal.layout), -1);
    id c = coordinator();
    if (!_open || ![c respondsToSelector:@selector(_addAppLayoutToFront:)]) {
        [self reopen:meal];
        return;
    }
    @try {
        NSArray *now = recents();
        NSUInteger place = meal.place == NSNotFound ? 0 : MIN(meal.place, now.count);
        void (^add)(void) = ^{ // where it was: iOS makes no card for a place that is off the screen
            if ([recents() containsObject:meal.layout]) return;
            [c _addAppLayoutToFront:meal.layout];
            for (NSUInteger i = place; i > 0; i--) [c _addAppLayoutToFront:now[i - 1]]; // those that were before it go before it again
        };
        if ([c respondsToSelector:@selector(_insertAppLayout:atIndex:contentViewController:modelMutationBlock:completion:)])
            [c _insertAppLayout:meal.layout atIndex:place contentViewController:_switcher modelMutationBlock:add completion:^{}];
        add(); // where that is missing, or didn't
    } @catch (NSException *e) {
        NSLog(@"[Swallow] putting back failed: %@", e);
    }
    [self wait:meal tries:20];
}

// The App Switcher makes a new card for it, which stays hidden until ours has landed on it.
- (void)wait:(GPMeal *)meal tries:(int)tries {
    SBFluidSwitcherItemContainer *container = _open ? [self containerFor:meal.layout in:_switcher] : nil;
    if (!container.window) {
        if (tries == 14 && [_switcher respondsToSelector:@selector(noteAppLayoutsDidChange)]) { // it only knows of it when told
            GPNote(CFSTR("lastSpit"), @"telling the App Switcher");
            @try { [(id)_switcher noteAppLayoutsDidChange]; } @catch (NSException *e) { NSLog(@"[Swallow] telling failed: %@", e); }
        }
        if (tries > 0 && _open) after(0.05, ^{ [self wait:meal tries:tries - 1]; });
        else if (_open && [recents() containsObject:meal.layout]) [self slip:meal];
        else [self reopen:meal];
        return;
    }
    hide(container);
    [self show:meal.picture on:container];
    after(0.3, ^{ // the others make room for it first
        CGRect place = [GPCard frameOfView:pageOf(container)];
        GPNote(CFSTR("lastSpit"), [@"back in its place " stringByAppendingString:NSStringFromCGRect(place)]);
        if (!container.window || place.size.width < 40 || self->_closing) {
            unhide(container);
            return;
        }
        meal.card.view = pageOf(container);
        [GPStage.shared pour:@[meal.card] inScene:self->_scene landed:^(NSUInteger place) { unhide(container); }];
    });
}

- (void)show:(UIView *)picture on:(SBFluidSwitcherItemContainer *)container {
    if (!picture) return;
    picture.userInteractionEnabled = NO;
    picture.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    picture.layer.zPosition = 100; // iOS adds an empty page of its own a moment later
    if (!_pictures) _pictures = [NSMapTable weakToStrongObjectsMapTable];
    [_pictures setObject:picture forKey:container];
    [self keepPictures];
    for (int i = 1; i <= 12; i++) after(i * 0.25, ^{ [self keepPictures]; });
}

// iOS may also give the card another page altogether.
- (void)keepPictures {
    for (SBFluidSwitcherItemContainer *container in _pictures.keyEnumerator.allObjects) {
        UIView *picture = [_pictures objectForKey:container], *page = pageOf(container);
        if (picture.superview == page) continue;
        picture.frame = page.bounds;
        [page addSubview:picture];
    }
}

// All of them, or the one on a card that is used for something else now
- (void)takeOffPictures:(SBFluidSwitcherItemContainer *)only {
    for (SBFluidSwitcherItemContainer *container in only ? @[only] : _pictures.keyEnumerator.allObjects) {
        [[_pictures objectForKey:container] removeFromSuperview];
        [_pictures removeObjectForKey:container];
    }
}
// It is back, but further along than what shows, so it goes off to that side.
- (void)slip:(GPMeal *)meal {
    GPNote(CFSTR("lastSpit"), @"back, off the screen");
    meal.card.view = nil;
    meal.card.frame = CGRectOffset(meal.card.frame, UIScreen.mainScreen.bounds.size.width, 0);
    [GPStage.shared pour:@[meal.card] inScene:_scene landed:^(NSUInteger place) {}];
}

// Without an App Switcher to land in, it grows to the whole screen and opens.
- (void)reopen:(GPMeal *)meal {
    NSString *bundle = meal.card.bundle;
    id workspace = [NSClassFromString(@"LSApplicationWorkspace") respondsToSelector:@selector(defaultWorkspace)] ? [NSClassFromString(@"LSApplicationWorkspace") defaultWorkspace] : nil;
    if (!bundle || ![workspace respondsToSelector:@selector(openApplicationWithBundleID:)]) return;
    GPNote(CFSTR("lastSpit"), [@"opened " stringByAppendingString:bundle]);
    meal.card.view = nil;
    meal.card.frame = _scene ? _scene.coordinateSpace.bounds : UIScreen.mainScreen.bounds;
    [GPStage.shared pour:@[meal.card] inScene:_scene landed:^(NSUInteger place) {}];
    // It waits for SpringBoard to answer, so SpringBoard's main thread must not be the one that asks.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ [workspace openApplicationWithBundleID:bundle]; });
    [self forgetMeals];
}

- (void)reused:(SBFluidSwitcherItemContainer *)container {
    if ([_pulled containsObject:container]) [self dropPulled];
    [self takeOffPictures:container];
    unhide(container);
}

#pragma mark - Connected to the island

- (void)take:(NSArray<SBFluidSwitcherItemContainer *> *)containers cards:(NSArray<GPCard *> *)cards all:(BOOL)all {
    [self dropPulled];
    if (!containers.count) return;
    _scene = containers.firstObject.window.windowScene ?: _scene;
    [GPStage.shared hold:cards all:all inScene:_scene];
    for (UIView *container in containers) hide(container);
    _pulled = containers;
    _pulledCards = cards;
}

// Back to the real cards at once
- (void)dropPulled {
    if (!_pulled) return;
    [GPStage.shared dropHeld];
    for (UIView *container in _pulled) unhide(container);
    _pulled = nil;
    _pulledCards = nil;
}

// Back to the real cards, springing
- (void)letGo {
    NSArray *mine = _pulled;
    if (!mine) return;
    [GPStage.shared letGo:^{
        if (self->_pulled != mine) return;
        for (UIView *container in mine) unhide(container);
        self->_pulled = nil;
        self->_pulledCards = nil;
    }];
}

- (GPCard *)cardOf:(SBFluidSwitcherItemContainer *)container {
    NSUInteger place = _pulled ? [_pulled indexOfObjectIdenticalTo:container] : NSNotFound;
    return place == NSNotFound ? cardOf(container) : _pulledCards[place];
}

- (void)pull:(SBFluidSwitcherItemContainer *)container by:(CGFloat)lift {
    if (!GPPrefs.shared.connect || ![self animates:container]) return;
    if (![_pulled containsObject:container]) {
        if (lift <= kPullFrom || hidden(container)) return;
        GPCard *card = cardToKeep(container);
        if (!card) return;
        [self take:@[container] cards:@[card] all:NO];
    }
    [GPStage.shared pull:(lift - kPullFrom) / (kPullFull - kPullFrom)];
}

#pragma mark - Following the finger

// The finger lets go, and iOS has decided where the card goes: back, or off the screen.
- (void)lettingGo:(SBFluidSwitcherItemContainer *)container of:(UIScrollView *)scrollView toward:(CGPoint *)target {
    if (_pinching || !container.window) return;
    if (_armed) { // all of them will close, so iOS shouldn't close this one by itself
        if ([container respondsToSelector:@selector(_contentOffsetAtRest)]) *target = [container _contentOffsetAtRest];
        return;
    }
    CGFloat scale = [scrollView convertRect:CGRectMake(0, 0, 100, 100) toView:nil].size.height / 100; // cards are drawn smaller
    CGFloat bottom = CGRectGetMaxY([GPCard frameOfView:pageOf(container)]) - (target->y - scrollView.contentOffset.y) * scale;
    if (bottom < container.window.bounds.size.height * 0.15) [self swallow:container because:@"let go"];
}

- (void)slowing:(SBFluidSwitcherItemContainer *)container {
    if (!_armed && headedOut(container)) [self swallow:container because:@"slowing"];
}

- (void)scrolled:(SBFluidSwitcherItemContainer *)container with:(UIScrollView *)scrollView {
    CGFloat offset = scrollView.contentOffset.y;
    BOOL up = offset > _lastOffset;
    _lastOffset = offset;
    if (_closing || _pinching) return;
    if (scrollView.isTracking) {
        CGFloat lift = -[scrollView.panGestureRecognizer translationInView:nil].y;
        [self pull:container by:lift];
        [self held:container at:lift];
    } else if (scrollView.isDecelerating && up && container.window && (!hidden(container) || [_pulled containsObject:container])) {
        // In case letting go didn't tell: catch the card before it is gone.
        CGFloat bottom = CGRectGetMaxY([GPCard frameOfView:pageOf(container)]);
        if (headedOut(container) || bottom < container.window.bounds.size.height * 0.4) [self swallow:container because:@"flying"];
    }
}

- (void)released:(SBFluidSwitcherItemContainer *)container {
    if (_pinching || _closing) return;
    BOOL all = _armed;
    [self disarm];
    if (all) [self closeAll:_switcher];
    else if (headedOut(container)) [self swallow:container because:@"released"];
    if (!_closing) [self letGo]; // does nothing if the card was swallowed
}

#pragma mark - Letting go will close all

- (void)arm {
    if (_armed) return;
    _armed = YES;
    if (GPPrefs.shared.haptics) [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy] impactOccurred];
    UIView *root = _switcher.view;
    if (!root) return;
    _hint = [GPPill pillWithSymbol:@"arrow.up.to.line" text:@"Let go to close all" action:nil];
    _hint.userInteractionEnabled = NO;
    _hint.alpha = 0;
    [root addSubview:_hint];
    [self layout:_switcher];
    GPPill *hint = _hint;
    [UIView animateWithDuration:0.2 animations:^{ hint.alpha = 1; }];
}

- (void)disarm {
    _hold++;
    _held = nil;
    if (!_armed) return;
    _armed = NO;
    GPPill *hint = _hint;
    _hint = nil;
    [UIView animateWithDuration:0.15 animations:^{ hint.alpha = 0; } completion:^(BOOL finished) { [hint removeFromSuperview]; }];
}

- (void)held:(SBFluidSwitcherItemContainer *)container at:(CGFloat)lift {
    if (!GPPrefs.shared.enabled || !GPPrefs.shared.hold) return;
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
        if (self->_hold == mine && self->_held && !self->_closing) [self arm];
    });
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)one shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES; // or the first finger's drag would keep the pinch from starting
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    return GPPrefs.shared.enabled && GPPrefs.shared.pinch && _open && !_closing;
}

// All the cards lean into the island as the fingers get closer.
- (void)pinched:(UIPinchGestureRecognizer *)pinch {
    SBFluidSwitcherViewController *switcher = _switcher;
    switch (pinch.state) {
        case UIGestureRecognizerStateBegan: {
            _pinching = YES;
            [self disarm];
            stopScrolling(switcher.view, 10);
            NSArray *containers = [self visible:[self closable:[self all:switcher]] in:switcher];
            NSMutableArray *with = [NSMutableArray new], *cards = [NSMutableArray new];
            for (SBFluidSwitcherItemContainer *container in containers) {
                GPCard *card = cards.count < kMostCards ? [self cardOf:container] : nil;
                if (!card) continue;
                [with addObject:container];
                [cards addObject:card];
            }
            [self take:with cards:cards all:YES];
            break;
        }
        case UIGestureRecognizerStateChanged: {
            if (!_pinching) return;
            double amount = (1 - pinch.scale) / kPinchFull;
            [GPStage.shared pull:amount];
            if (amount >= kPinchArm) [self arm];
            else if (amount < kPinchDisarm) [self disarm];
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            if (!_pinching) return;
            _pinching = NO;
            BOOL all = _armed && pinch.state == UIGestureRecognizerStateEnded;
            [self disarm];
            if (all) [self closeAll:switcher];
            if (!_closing) [self letGo];
            break;
        }
        default: break;
    }
}

#pragma mark - All of them

- (NSArray<SBAppLayout *> *)all:(SBFluidSwitcherViewController *)switcher {
    NSArray *all = recents();
    return all.count || ![switcher respondsToSelector:@selector(appLayouts)] ? all : switcher.appLayouts.copy;
}

- (NSArray<SBAppLayout *> *)closable:(NSArray<SBAppLayout *> *)all {
    NSString *playing = GPPrefs.shared.keepPlaying ? playingApp() : nil;
    NSMutableArray *closing = [NSMutableArray new];
    for (SBAppLayout *layout in all) {
        if (!playing || ![bundles(layout) containsObject:playing]) [closing addObject:layout];
    }
    return closing;
}

- (SBFluidSwitcherItemContainer *)containerFor:(SBAppLayout *)layout in:(SBFluidSwitcherViewController *)switcher {
    return [switcher respondsToSelector:@selector(_itemContainerForAppLayoutIfExists:)] ? [switcher _itemContainerForAppLayoutIfExists:layout] : nil;
}

- (NSArray<UIView *> *)namesOf:(NSArray<SBAppLayout *> *)layouts in:(SBFluidSwitcherViewController *)switcher {
    NSMutableArray *names = [NSMutableArray new];
    NSDictionary *over = [switcher respondsToSelector:@selector(visibleOverlayAccessoryViews)] ? [switcher visibleOverlayAccessoryViews] : nil;
    NSDictionary *under = [switcher respondsToSelector:@selector(visibleUnderlayAccessoryViews)] ? [switcher visibleUnderlayAccessoryViews] : nil;
    for (NSDictionary *views in @[over ?: @{}, under ?: @{}]) {
        if (![views isKindOfClass:NSDictionary.class]) continue;
        for (SBAppLayout *layout in layouts) {
            UIView *view = views[layout];
            if ([view isKindOfClass:UIView.class]) [names addObject:view];
        }
    }
    return names;
}

// The cards on the screen, from front to back
- (NSArray<SBFluidSwitcherItemContainer *> *)visible:(NSArray<SBAppLayout *> *)layouts in:(SBFluidSwitcherViewController *)switcher {
    NSMutableArray<SBFluidSwitcherItemContainer *> *visible = [NSMutableArray new];
    for (SBAppLayout *layout in layouts) {
        SBFluidSwitcherItemContainer *container = [self containerFor:layout in:switcher];
        if (container && (!hidden(container) || [_pulled containsObject:container]) && [self animates:container]) [visible addObject:container];
    }
    [visible sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        if (a.superview != b.superview) return NSOrderedSame;
        NSArray *order = a.superview.subviews;
        return [@([order indexOfObjectIdenticalTo:b]) compare:@([order indexOfObjectIdenticalTo:a])];
    }];
    return visible;
}

- (void)closeAll:(SBFluidSwitcherViewController *)switcher {
    if (_closing || !GPPrefs.shared.enabled || !switcher) return;
    NSArray<SBAppLayout *> *closing = [self closable:[self all:switcher]];
    if (!closing.count) return;
    NSArray *visible = [self visible:closing in:switcher];
    // The card in hand may be the app that stays.
    if (_pulled && ![[NSSet setWithArray:_pulled] isSubsetOfSet:[NSSet setWithArray:visible]]) {
        [self dropPulled];
        visible = [self visible:closing in:switcher];
    }

    [self forgetMeals];
    _closing = YES;
    _toClose = closing;
    _scene = switcher.view.window.windowScene ?: _scene;

    // Those already connected to the island go first.
    NSMutableArray *containers = [NSMutableArray arrayWithArray:_pulled ?: @[]], *cards = [NSMutableArray arrayWithArray:_pulledCards ?: @[]];
    NSMutableArray *others = [NSMutableArray new], *plain = [NSMutableArray new];
    for (SBFluidSwitcherItemContainer *container in visible) {
        if ([_pulled containsObject:container]) continue;
        GPCard *card = cards.count < kMostCards ? cardOf(container) : nil;
        if (!card) {
            [plain addObject:container];
            continue;
        }
        [containers addObject:container];
        [cards addObject:card];
        [others addObject:card];
    }
    [containers addObjectsFromArray:plain]; // after those that have a picture
    for (UIView *container in containers) hide(container);
    _pulled = nil;
    _pulledCards = nil;
    _gone = containers;
    _goneCards = cards;
    _goneNames = [self namesOf:closing in:switcher];
    for (UIView *name in _goneNames) hide(name);
    if (GPPrefs.shared.undo && cards.count) {
        _clear = [GPClear clearInScene:_scene orView:switcher.view count:closing.count undo:^{ [self bringBack]; } done:^{ [self closeForReal]; }];
    }
    [GPStage.shared swallowHeldAnd:others all:YES inScene:_scene done:^{
        if (self->_clear) [self offerUndo];
        else [self closeForReal];
    }];
}

// Everything looks closed now, but isn't yet.
- (void)offerUndo {
    GPClear *clear = _clear;
    [clear appear];
    GPNote(CFSTR("lastAll"), @"waiting for Bring them back");
    after(kUndoTime, ^{
        if (self->_clear == clear) [self closeForReal];
    });
}

- (void)showAgain {
    for (UIView *container in _gone) unhide(container);
    for (UIView *name in _goneNames) unhide(name);
}

// Nothing was closed yet, so the cards only have to come out again.
- (void)bringBack {
    if (!_clear) return;
    BOOL home = _clear.small;
    [_clear leaveSaying:home ? @"Still open" : nil];
    _clear = nil;
    GPNote(CFSTR("lastAll"), [NSString stringWithFormat:@"brought back %lu", (unsigned long)_toClose.count]);
    if (home) { // no App Switcher to pour them into
        [self showAgain];
        [self forget];
        return;
    }
    NSArray *containers = _gone;
    __block NSUInteger left = _goneCards.count;
    [GPStage.shared pour:_goneCards inScene:_scene landed:^(NSUInteger place) {
        unhide(containers[place]);
        if (--left) return;
        [self showAgain];
        [self forget];
    }];
}

- (void)forget {
    _toClose = nil;
    _gone = nil;
    _goneCards = nil;
    _goneNames = nil;
    _closing = _finishing = NO;
}

- (void)closeForReal {
    if (!_closing || _finishing) return;
    _finishing = YES;
    [_clear leaveSaying:nil];
    _clear = nil;
    SBFluidSwitcherViewController *switcher = _switcher;
    NSString *opened = _open ? nil : openApp(); // opened meanwhile, so it stays
    NSMutableArray<SBAppLayout *> *closing = [NSMutableArray new];
    for (SBAppLayout *layout in _toClose) {
        if (!opened || ![bundles(layout) containsObject:opened]) [closing addObject:layout];
    }
    for (SBAppLayout *layout in closing) GPCount(bundles(layout), 1);
    BOOL kills = _open && [switcher respondsToSelector:@selector(killContainer:forReason:)];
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
            if (!recents().count && [self switcherVisible] &&
                [c respondsToSelector:@selector(dismissMainSwitcherNoninteractivelyAnimated:)]) {
                [c dismissMainSwitcherNoninteractivelyAnimated:YES];
            }
        } @catch (NSException *e) {
            NSLog(@"[Swallow] closing failed: %@", e);
        }
        GPNote(CFSTR("lastAll"), [NSString stringWithFormat:@"closed %lu, %lu left", (unsigned long)closing.count, (unsigned long)recents().count]);
        [self showAgain]; // any that iOS kept have to be visible
        [self forget];
    });
}

- (void)remove:(SBAppLayout *)layout {
    id c = coordinator();
    if ([c respondsToSelector:@selector(_removeAppLayout:forReason:)]) [c _removeAppLayout:layout forReason:0];
}

- (BOOL)switcherVisible {
    id c = coordinator();
    return [c respondsToSelector:@selector(isAnySwitcherVisible)] ? [c isAnySwitcherVisible] : _open; // missing on some versions
}

@end

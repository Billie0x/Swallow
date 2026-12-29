// The private SpringBoard methods Swallow uses. Checked against headers of iOS 15.0, 16.0, 16.5 and 17.0.
// Newer versions may differ, so every use is checked first with respondsToSelector:.
#import <UIKit/UIKit.h>

@interface SBDisplayItem : NSObject
- (NSString *)bundleIdentifier;
@end

@interface SBAppLayout : NSObject
- (NSArray<SBDisplayItem *> *)allItems;
@end

@interface SBFluidSwitcherItemContainer : UIView
- (SBAppLayout *)appLayout;
- (UIView *)_pageView;
- (double)killingProgress;
- (BOOL)isDeceleratingTowardsKillZone;
- (unsigned long long)killAxis;
@end

@interface SBFluidSwitcherViewController : UIViewController
- (NSArray<SBAppLayout *> *)appLayouts;
- (SBFluidSwitcherItemContainer *)_itemContainerForAppLayoutIfExists:(SBAppLayout *)layout;
- (void)killContainer:(SBFluidSwitcherItemContainer *)container forReason:(long long)reason;
@end

@interface SBLayoutStateTransitionContext : NSObject
- (id)toLayoutState;
@end

@interface SBMainDisplayLayoutState : NSObject
- (long long)unlockedEnvironmentMode; // 1 = Home Screen, 2 = App Switcher, 3 = an app
@end

@interface SBRecentAppLayouts : NSObject
- (void)addAppLayout:(SBAppLayout *)layout atIndex:(unsigned long long)index;
@end

// SBMainSwitcherViewController on iOS 15, SBMainSwitcherControllerCoordinator from iOS 16.
@interface SBMainSwitcherControllerCoordinator : NSObject
+ (instancetype)sharedInstance;
- (NSArray<SBAppLayout *> *)recentAppLayouts;
- (SBRecentAppLayouts *)_recentAppLayoutsController;
- (void)_rebuildAppListCache;
- (void)_removeAppLayout:(SBAppLayout *)layout forReason:(long long)reason;
- (BOOL)isAnySwitcherVisible;
- (BOOL)dismissMainSwitcherNoninteractivelyAnimated:(BOOL)animated;
- (BOOL)toggleMainSwitcherNoninteractivelyWithSource:(long long)source animated:(BOOL)animated;
- (BOOL)toggleMainSwitcherNoninteractivelyWithSource:(long long)source animated:(BOOL)animated windowScene:(UIWindowScene *)scene;
@end

@interface SBApplication : NSObject
- (NSString *)bundleIdentifier;
@end

@interface SBMediaController : NSObject
+ (instancetype)sharedInstance;
- (SBApplication *)nowPlayingApplication;
- (BOOL)isPlaying;
@end

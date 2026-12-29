// The private SpringBoard methods Swallow uses. Checked against headers of iOS 15.0, 16.0, 16.5 and 17.0,
// and in the simulator of 18.6 and 26.5. Every use is still checked first with respondsToSelector:.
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
- (BOOL)isDeceleratingTowardsKillZone;
- (CGPoint)_contentOffsetAtRest;
- (void)setClipsToUnobscuredMargin:(BOOL)clips; // leaves out what the card in front covers; not on every iOS
@end

@interface SBFluidSwitcherViewController : UIViewController
- (NSArray<SBAppLayout *> *)appLayouts;
- (SBFluidSwitcherItemContainer *)_itemContainerForAppLayoutIfExists:(SBAppLayout *)layout;
// The app names above the cards, which aren't part of the cards, by app layout
- (NSDictionary *)visibleOverlayAccessoryViews;
- (NSDictionary *)visibleUnderlayAccessoryViews;
- (void)killContainer:(SBFluidSwitcherItemContainer *)container forReason:(long long)reason;
@end

@interface SBLayoutStateTransitionContext : NSObject
- (id)toLayoutState;
@end

@interface SBMainDisplayLayoutState : NSObject
- (long long)unlockedEnvironmentMode; // 1 = Home Screen, 2 = App Switcher, 3 = an app
@end

// SBMainSwitcherViewController on iOS 15, SBMainSwitcherControllerCoordinator from iOS 16.
@interface SBMainSwitcherControllerCoordinator : NSObject
+ (instancetype)sharedInstance;
- (NSArray<SBAppLayout *> *)recentAppLayouts;
- (void)_removeAppLayout:(SBAppLayout *)layout forReason:(long long)reason;
- (BOOL)isAnySwitcherVisible;
- (BOOL)dismissMainSwitcherNoninteractivelyAnimated:(BOOL)animated;
@end

@interface SBApplication : NSObject
- (NSString *)bundleIdentifier;
@end

@interface SBMediaController : NSObject
+ (instancetype)sharedInstance;
- (SBApplication *)nowPlayingApplication;
- (BOOL)isPlaying;
@end

@interface UIApplication (GPPrivate)
- (SBApplication *)_accessibilityFrontMostApplication;
@end

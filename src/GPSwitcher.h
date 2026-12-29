#import "GPSpringBoard.h"

// What Swallow does in the App Switcher. Called by the hooks in Tweak.m.
@interface GPSwitcher : NSObject
+ (instancetype)shared;

- (void)opened:(SBFluidSwitcherViewController *)switcher;
- (void)leaving;
- (void)layout:(SBFluidSwitcherViewController *)switcher;

- (void)scrolled:(SBFluidSwitcherItemContainer *)container with:(UIScrollView *)scrollView;
- (void)lettingGo:(SBFluidSwitcherItemContainer *)container of:(UIScrollView *)scrollView toward:(CGPoint *)target; // may change it
- (void)released:(SBFluidSwitcherItemContainer *)container;
- (void)slowing:(SBFluidSwitcherItemContainer *)container;
- (void)closing:(SBFluidSwitcherItemContainer *)container; // iOS is closing this card
- (void)reused:(SBFluidSwitcherItemContainer *)container;

- (void)closeAll:(SBFluidSwitcherViewController *)switcher;
- (void)settingsChanged;
@end

#import <UIKit/UIKit.h>

// A picture of an app card, and where it was on the screen.
@interface GPCard : NSObject
@property (nonatomic, strong) UIView *picture;
@property (nonatomic) CGRect frame;
@property (nonatomic, weak) UIView *view; // the real one
+ (CGRect)frameOfView:(UIView *)view; // on the screen
+ (instancetype)cardOfView:(UIView *)view; // nil if it can't be pictured or isn't on the screen
@end

// Plays the liquid animation in a window of its own, above the App Switcher.
@interface GPStage : NSObject
+ (instancetype)shared;
// The first card goes first and is on top. The others follow, a moment apart.
- (void)swallow:(NSArray<GPCard *> *)cards inScene:(UIWindowScene *)scene done:(void (^)(void))done;
// The same in reverse. `landed` runs for each card when it is in place; the picture then fades away.
- (void)pour:(NSArray<GPCard *> *)cards inScene:(UIWindowScene *)scene landed:(void (^)(NSUInteger place))landed;

// Cards in the hand: they follow the real ones and stretch toward the island. One set at a time.
- (void)hold:(NSArray<GPCard *> *)cards inScene:(UIWindowScene *)scene;
- (void)pull:(double)amount;              // 0 = plain cards, 1 = stuck to the island
- (void)letGo:(void (^)(void))back;       // springs back; `back` runs when they are plain cards again
- (void)dropHeld;                         // gone at once
- (void)swallowHeldAnd:(NSArray<GPCard *> *)others inScene:(UIWindowScene *)scene done:(void (^)(void))done;
@end

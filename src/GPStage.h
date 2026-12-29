#import <UIKit/UIKit.h>

// A picture of an app card, and where it was on the screen.
@interface GPCard : NSObject
@property (nonatomic, strong) UIView *picture;
@property (nonatomic) CGRect frame;
+ (CGRect)frameOfView:(UIView *)view; // on the screen
+ (instancetype)cardOfView:(UIView *)view; // nil if it can't be pictured or isn't on the screen
@end

// Plays the liquid animation in a window of its own, above the App Switcher.
@interface GPStage : NSObject
+ (instancetype)shared;
// The first card goes first and is on top. The others follow, a moment apart.
- (void)swallow:(NSArray<GPCard *> *)cards inScene:(UIWindowScene *)scene done:(void (^)(void))done;
// The same in reverse. `landed` runs when the card is in place; the card then fades away.
- (void)pour:(GPCard *)card inScene:(UIWindowScene *)scene landed:(void (^)(void))landed;
@end

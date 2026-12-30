#import <UIKit/UIKit.h>
#import "../GPMotion.h"

// The middle of a small App Switcher: an island and a card, drawn 150 x 290 and shown at any size.
@interface GPMini : UIView
@property (nonatomic, readonly) UIView *behind; // for other cards, below the middle one
// picture: makes the card's content, asked for again when the effect changes
- (instancetype)initWithSize:(CGSize)size scale:(CGFloat)scale middle:(CGFloat)middle top:(CGFloat)top
    back:(UIColor *)back picture:(UIView *(^)(void))picture;
@property (nonatomic, strong) UIColor *tint; // of the app
- (void)show:(GPPose)pose of:(GPEffect)effect bulge:(double)bulge;
@end

extern const CGRect GPMiniCard; // where the card is

UIView *GPAppPicture(NSInteger app);                 // 0 Messages, 1 Notes, 2 Settings
UIView *GPPlainPicture(UIColor *card, UIColor *ink); // for the tiles
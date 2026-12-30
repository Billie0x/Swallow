#import <UIKit/UIKit.h>
#import "GPEffect.h"

// One card on its way into the island, drawn as the chosen animation. Used on the screen and in the settings.
@interface GPFigure : UIView
@property (nonatomic, readonly) GPEffect effect;
@property (nonatomic) CGRect card; // where the card is without the animation; may move
// All in this view's own coordinates. `back` is the color of the card's back, seen in Fold.
- (instancetype)initWithPicture:(UIView *)picture back:(UIColor *)back card:(CGRect)card island:(CGRect)island
    corner:(CGFloat)corner effect:(GPEffect)effect bounds:(CGRect)bounds;
@property (nonatomic, strong) UIColor *tint; // of the liquid, the smoke and the embers; nil = their own colors
- (void)show:(double)t; // 0 = a resting card, 1 = swallowed
@end
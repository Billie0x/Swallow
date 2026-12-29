#import <UIKit/UIKit.h>
#import "../GPEffect.h"

// Runs the preview in the banner and in the chosen tile, so that both show the same moment.
@interface GPPlayer : NSObject
@property (nonatomic) BOOL surprise;
@property (nonatomic) double speed;
@property (nonatomic, readonly) GPEffect effect; // the one playing
@property (nonatomic, readonly) double t;        // 0 = a resting card, 1 = swallowed
+ (instancetype)shared;
- (void)load;                    // from the settings
- (void)choose:(GPEffect)effect; // saves it, and plays it
- (void)play;                    // from the start
- (void)start;
- (void)stop;
// In the hand: from where it is, up by `amount`
- (void)grab;
- (void)drag:(double)amount;
- (void)letGo;
@end

extern NSNotificationName const GPMoved;   // t or the effect is new
extern NSNotificationName const GPChanged; // the settings are new, not by a switch on the page

void GPSave(NSString *key, id value); // nil = back to the default
UIColor *GPAccent(void);
NSString *GPEffectName(GPEffect effect);
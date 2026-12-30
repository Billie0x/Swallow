#import <UIKit/UIKit.h>
#import "../GPMotion.h"

// Runs the preview in the banner and in the chosen tile, so that both show the same moment.
@interface GPPlayer : NSObject
@property (nonatomic) BOOL surprise;             // setting it saves it, and plays
@property (nonatomic) double speed;
@property (nonatomic) GPMotion motion;           // setting it saves it, and plays
@property (nonatomic, readonly) BOOL colors;      // the liquid and so on have the app's color
@property (nonatomic, readonly) GPEffect effect; // the one playing
@property (nonatomic, readonly) GPPose pose;
@property (nonatomic, readonly) double bulge;    // of the island
+ (instancetype)shared;
- (void)load;                    // from the settings
- (void)loadColors;              // only that
- (void)choose:(GPEffect)effect; // saves it, and plays it
- (void)play;                    // from the start
- (void)start;
- (void)stop;
// In the hand: from where it is, up by `amount`
- (void)grab;
- (void)drag:(double)amount;
- (void)letGo;
@end

extern NSNotificationName const GPMoved;   // the pose, the island or the effect is new
extern NSNotificationName const GPChanged; // the settings are new, not by a switch on the page

void GPSave(NSString *key, id value); // nil = back to the default
UIColor *GPAccent(void);
NSString *GPEffectName(GPEffect effect);
NSString *GPMotionName(GPMotion motion);
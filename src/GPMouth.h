#import <UIKit/UIKit.h>

// Feels a finger that rests on the island. Everything around it stays as it is.
@interface GPMouth : NSObject
+ (instancetype)mouthInScene:(UIWindowScene *)scene held:(void (^)(void))held;
- (void)close;
+ (void)saw:(UIEvent *)event; // every event SpringBoard gets
@end

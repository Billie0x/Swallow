#import <Foundation/Foundation.h>

#define GP_DOMAIN CFSTR("com.swallow.tweak")
#define GP_CHANGED CFSTR("com.swallow.tweak/changed")

// The settings. Defaults must match Prefs/Resources/Root.plist.
@interface GPPrefs : NSObject
@property (nonatomic) BOOL enabled, connect, pinch, hold, undo, keepPlaying, haptics;
@property (nonatomic) double speed; // 1 = as in the video, 2 = twice as fast
+ (instancetype)shared;
- (void)reload;
@end

// Remembers what happened last, for the status at the bottom of the settings page.
void GPNote(CFStringRef key, NSString *text);

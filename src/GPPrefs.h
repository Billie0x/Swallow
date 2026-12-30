#import <Foundation/Foundation.h>

#define GP_DOMAIN CFSTR("com.swallow.tweak")
#define GP_CHANGED CFSTR("com.swallow.tweak/changed")

// The settings. Defaults must match src/Prefs/Resources/Root.plist.
@interface GPPrefs : NSObject
@property (nonatomic) BOOL enabled, connect, pinch, hold, undo, keepPlaying, haptics, spitBack, blackHole, colors, belly, sounds;
@property (nonatomic) NSInteger animation; // a GPEffect
@property (nonatomic) NSInteger motion;    // a GPMotion
@property (nonatomic) BOOL surprise;       // another one each time
@property (nonatomic) double speed; // 2 = twice as fast
@property (nonatomic, copy) NSDictionary<NSString *, NSNumber *> *perApp; // a GPEffect, by the app's identifier
+ (instancetype)shared;
- (void)reload;
@end

// How many apps were swallowed, for the settings page: {total, apps: {identifier: times}}. It never leaves the phone.
#define GP_STATS CFSTR("stats")
void GPCount(NSSet<NSString *> *apps, NSInteger by);

// Writes what happened to the log.
void GPNote(CFStringRef key, NSString *text);

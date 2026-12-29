// Only what the settings page uses, since Xcode has no headers for it.
#import <UIKit/UIKit.h>
@interface PSSpecifier : NSObject
- (id)propertyForKey:(NSString *)key;
- (void)setProperty:(id)value forKey:(NSString *)key;
@end

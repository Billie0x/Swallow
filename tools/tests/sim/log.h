#ifdef __OBJC__
#import <Foundation/Foundation.h>
void GPTestLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
#define NSLog GPTestLog
#endif
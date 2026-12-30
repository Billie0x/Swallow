#import <UIKit/UIKit.h>

// The list of apps, each with an animation of its own if wanted
@interface GPAppsController : UITableViewController
@end

NSString *GPAppName(NSString *bundle);  // nil if it isn't installed
UIImage *GPAppIcon(NSString *bundle);

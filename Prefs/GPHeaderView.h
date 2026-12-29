#import <UIKit/UIKit.h>

UIColor *GPAccent(void);

// The card at the top, with a small phone. Drag its app up, or tap it.
@interface GPHeaderView : UIView
- (void)play;
@end

// "Made By Billie" at the bottom, with a round profile picture in front.
@interface GPCreditView : UIView
@end

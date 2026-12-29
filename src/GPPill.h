#import <UIKit/UIKit.h>

// A glass button with a symbol and a label. Liquid Glass on iOS 26, blur before that.
@interface GPPill : UIButton
+ (instancetype)pillWithSymbol:(NSString *)symbol text:(NSString *)text action:(void (^)(void))action;
- (void)setSymbol:(NSString *)symbol text:(NSString *)text;
@end

// "All clear", with a button that brings the apps back.
@interface GPToast : NSObject
+ (void)showInScene:(UIWindowScene *)scene count:(NSUInteger)count undo:(void (^)(void))undo gone:(void (^)(void))gone;
+ (void)hide;
@end

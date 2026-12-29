#import <UIKit/UIKit.h>

// A glass button with a symbol and a label. Liquid Glass on iOS 26, blur before that.
@interface GPPill : UIButton
+ (instancetype)pillWithSymbol:(NSString *)symbol text:(NSString *)text action:(void (^)(void))action;
- (void)setSymbol:(NSString *)symbol text:(NSString *)text;
@end

// "All clear" over the empty App Switcher, with a button that brings the apps back. A tap elsewhere is `done`.
@interface GPClear : UIControl
- (instancetype)initWithFrame:(CGRect)frame count:(NSUInteger)count undo:(void (^)(void))undo done:(void (^)(void))done;
@end

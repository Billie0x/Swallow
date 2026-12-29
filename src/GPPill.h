#import <UIKit/UIKit.h>

// A glass button with a symbol and a label. Liquid Glass on iOS 26, blur before that.
@interface GPPill : UIButton
+ (instancetype)pillWithSymbol:(NSString *)symbol text:(NSString *)text action:(void (^)(void))action;
- (void)setSymbol:(NSString *)symbol text:(NSString *)text;
@end

// "All clear" where the cards were, with a button that brings the apps back. A tap elsewhere is `done`.
// It is there from the start, invisible, so that no touch reaches the App Switcher meanwhile.
@interface GPClear : UIControl
@property (nonatomic, readonly) BOOL small;
+ (instancetype)clearInScene:(UIWindowScene *)scene orView:(UIView *)view count:(NSUInteger)count undo:(void (^)(void))undo done:(void (^)(void))done;
- (void)appear;
- (void)shrink; // to only the button, for when the App Switcher is gone
- (void)leaveSaying:(NSString *)text; // nil to just leave
@end

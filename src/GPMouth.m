#import "GPMouth.h"
#import "GPPrefs.h"
#import "GPStage.h"

static const NSTimeInterval kHold = 0.35;

@interface GPMouthWindow : UIWindow
@end
@implementation GPMouthWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)_canBecomeKeyWindow { return NO; }
- (BOOL)_canAffectStatusBarAppearance { return NO; }
@end

@interface GPMouthSpot : UIView // for VoiceOver, and so that nothing below takes the finger for a tap
@property (nonatomic, copy) void (^held)(void);
@end
@implementation GPMouthSpot
- (BOOL)accessibilityActivate {
    if (self.held) self.held();
    return YES;
}
@end

static __weak GPMouth *current;

@implementation GPMouth {
    GPMouthWindow *_window;
    __weak UIWindowScene *_scene;
    void (^_held)(void);
    NSUInteger _touch;
    __weak UITouch *_finger;
    CGRect _around;
}

+ (instancetype)mouthInScene:(UIWindowScene *)scene held:(void (^)(void))held {
    if (!scene) return nil;
    GPMouth *mouth = [self new];
    mouth->_held = [held copy];
    mouth->_scene = scene;
    GPMouthWindow *window = mouth->_window = [[GPMouthWindow alloc] initWithWindowScene:scene];
    window.frame = scene.coordinateSpace.bounds;
    window.windowLevel = UIWindowLevelStatusBar + 1500; // iOS has a window of its own over the island
    window.backgroundColor = UIColor.clearColor;
    CGRect island = [GPStage islandIn:window.bounds.size];
    mouth->_around = CGRectInset(island, -14, -12);
    GPMouthSpot *spot = [[GPMouthSpot alloc] initWithFrame:mouth->_around];
    spot.held = held;
    spot.isAccessibilityElement = YES;
    spot.accessibilityLabel = @"Spit it back";
    spot.accessibilityTraits = UIAccessibilityTraitButton;
    [window addSubview:spot];
    window.hidden = NO;
    current = mouth;
    return mouth;
}

// The island has a window of its own, in a scene above all others, that gets the finger first.
// So this looks at the touches on their way to any window.
+ (void)saw:(UIEvent *)event {
    GPMouth *mouth = current;
    if (mouth && event.type == UIEventTypeTouches) [mouth saw:event.allTouches];
}

- (void)saw:(NSSet<UITouch *> *)touches {
    for (UITouch *touch in touches) {
        CGPoint at = [touch locationInView:nil];
        if (touch.window) at = [touch.window convertPoint:at toWindow:nil];
        if (touch.phase == UITouchPhaseBegan) {
            if (_finger || !CGRectContainsPoint(_around, at)) continue;
            _finger = touch;
            [self down];
        } else if (touch == _finger && (touch.phase == UITouchPhaseEnded || touch.phase == UITouchPhaseCancelled || !CGRectContainsPoint(CGRectInset(_around, -20, -20), at))) {
            _finger = nil;
            [self up];
        }
    }
}

- (void)down {
    NSUInteger mine = ++_touch;
    [GPStage.shared press:YES inScene:_scene];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kHold * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self->_touch != mine) return;
        [self up];
        if (GPPrefs.shared.haptics) [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        if (self->_held) self->_held();
    });
}

- (void)up {
    _touch++;
    [GPStage.shared press:NO inScene:nil];
}

- (void)close {
    if (current == self) current = nil;
    [self up];
    _window.hidden = YES;
    _window = nil;
}

@end

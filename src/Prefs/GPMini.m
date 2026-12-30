#import "GPMini.h"
#import <QuartzCore/QuartzCore.h>
#import "../GPFigure.h"

const CGRect GPMiniCard = {{33, 78}, {84, 172}};
static const CGRect kIsland = {{49, 12}, {52, 15}};
static const CGSize kStage = {150, 290};

@implementation GPMini {
    UIView *_stage;
    GPFigure *_figure;
    CAShapeLayer *_island;
    UIColor *_back;
    UIView *(^_picture)(void);
}

- (instancetype)initWithSize:(CGSize)size scale:(CGFloat)scale middle:(CGFloat)middle top:(CGFloat)top
    back:(UIColor *)back picture:(UIView *(^)(void))picture {
    if (!(self = [super initWithFrame:(CGRect){CGPointZero, size}])) return nil;
    self.clipsToBounds = YES;
    self.userInteractionEnabled = NO;
    _back = back;
    _picture = [picture copy];
    _stage = [[UIView alloc] initWithFrame:(CGRect){CGPointZero, kStage}];
    _stage.layer.anchorPoint = CGPointZero;
    _stage.layer.position = CGPointMake(middle - kStage.width / 2 * scale, top);
    _stage.transform = CGAffineTransformMakeScale(scale, scale);
    [self addSubview:_stage];
    _behind = [[UIView alloc] initWithFrame:_stage.bounds];
    [_stage addSubview:_behind];
    _island = [CAShapeLayer layer];
    _island.fillColor = UIColor.blackColor.CGColor;
    _island.strokeColor = [UIColor colorWithWhite:1 alpha:0.19].CGColor; // or it is lost on a dark page
    _island.lineWidth = 0.9;
    _island.zPosition = 10;
    [_stage.layer addSublayer:_island];
    return self;
}

- (void)show:(GPPose)pose of:(GPEffect)effect bulge:(double)bulge {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!_figure || _figure.tag != (NSInteger)effect) {
        [_figure removeFromSuperview];
        _figure = [[GPFigure alloc] initWithPicture:_picture() back:_back card:GPMiniCard island:kIsland corner:11 effect:effect bounds:_stage.bounds];
        _figure.tag = effect; // the figure itself may have settled for Liquid
        [_stage addSubview:_figure];
    }
    if (_figure.tint != _tint) _figure.tint = _tint;
    GPRect r = GPPosed((GPRect){GPMiniCard.origin.x, GPMiniCard.origin.y, GPMiniCard.size.width, GPMiniCard.size.height}, pose);
    _figure.card = CGRectMake(r.x, r.y, r.w, r.h);
    [_figure show:pose.t];
    CGRect at = CGRectInset(kIsland, -3 * bulge, 0);
    at.size.height += 3 * bulge;
    CGPathRef path = CGPathCreateWithRoundedRect(at, MIN(at.size.height / 2, 7.5), MIN(at.size.height / 2, 7.5), NULL);
    _island.path = path;
    CGPathRelease(path);
    [CATransaction commit];
}

@end

#pragma mark - Pictures

UIView *GPPlainPicture(UIColor *card, UIColor *ink) {
    CGFloat w = GPMiniCard.size.width;
    UIView *view = [[UIView alloc] initWithFrame:(CGRect){CGPointZero, GPMiniCard.size}];
    view.backgroundColor = card;
    const CGRect bars[] = {{{10, 14}, {36, 9}}, {{10, 32}, {w - 20, 54}}, {{10, 98}, {w - 20, 9}}, {{10, 114}, {46, 9}}};
    for (int i = 0; i < 4; i++) {
        UIView *bar = [[UIView alloc] initWithFrame:bars[i]];
        bar.backgroundColor = ink;
        bar.layer.cornerRadius = i == 1 ? 8 : 4.5;
        [view addSubview:bar];
    }
    return view;
}

static void box(CGFloat x, CGFloat y, CGFloat w, CGFloat h, CGFloat r, UIColor *color) {
    [color setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x, y, w, h) cornerRadius:r] fill];
}

static CGFloat width(NSString *text, CGFloat size) {
    return [text sizeWithAttributes:@{NSFontAttributeName: [UIFont systemFontOfSize:size]}].width;
}

// side: -1 = starts at x, 0 = around x, 1 = ends at x. y is the baseline.
static void text(NSString *s, CGFloat x, CGFloat y, CGFloat size, UIFontWeight weight, UIColor *color, int side) {
    UIFont *font = [UIFont systemFontOfSize:size weight:weight];
    NSDictionary *look = @{NSFontAttributeName: font, NSForegroundColorAttributeName: color};
    CGFloat w = [s sizeWithAttributes:look].width;
    [s drawAtPoint:CGPointMake(x - w * (side + 1) / 2, y - font.ascender) withAttributes:look];
}

static void messages(CGFloat w) {
    UIColor *gray = [UIColor colorWithWhite:0.55 alpha:1], *blue = [UIColor colorWithRed:0 green:0.48 blue:1 alpha:1];
    box(0, 13, w, 21, 0, [UIColor colorWithWhite:0.965 alpha:1]);
    box(0, 34, w, 0.4, 0, [UIColor colorWithWhite:0.82 alpha:1]);
    box(w / 2 - 5, 15.5, 10, 10, 5, [UIColor colorWithRed:0.65 green:0.66 blue:0.71 alpha:1]);
    text(@"S", w / 2, 22.5, 5.6, UIFontWeightMedium, UIColor.whiteColor, 0);
    text(@"Sam", w / 2, 31.5, 4, UIFontWeightRegular, UIColor.blackColor, 0);
    text(@"‹", 5, 24.5, 11, UIFontWeightRegular, blue, -1);
    text(@"Today 9:32", w / 2, 42, 3.5, UIFontWeightRegular, gray, 0);
    NSArray *lines = @[@"Are you home yet?", @"10 minutes", @"Need anything?", @"Milk please", @"and bread", @"Ok!", @"Thank you"];
    const CGFloat at[] = {46, 58, 69, 82, 93, 106, 122};
    const BOOL mine[] = {NO, YES, YES, NO, NO, YES, NO};
    for (int i = 0; i < 7; i++) {
        CGFloat wide = width(lines[i], 4.8) + 8, x = mine[i] ? w - wide - 5 : 5;
        box(x, at[i], wide, 9.6, 4.8, mine[i] ? blue : [UIColor colorWithRed:0.91 green:0.91 blue:0.92 alpha:1]);
        text(lines[i], x + 4, at[i] + 6.5, 4.8, UIFontWeightRegular, mine[i] ? UIColor.whiteColor : UIColor.blackColor, -1);
    }
    text(@"Read 9:40", w - 6, 120, 3.3, UIFontWeightRegular, gray, 1);
    UIBezierPath *field = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(15, 152, w - 21, 10) cornerRadius:5];
    field.lineWidth = 0.5;
    [[UIColor colorWithWhite:0.78 alpha:1] setStroke];
    [field stroke];
    text(@"iMessage", 19, 158.7, 4.4, UIFontWeightRegular, [UIColor colorWithWhite:0.7 alpha:1], -1);
    text(@"+", 5, 160, 9, UIFontWeightRegular, gray, -1);
}

static void notes(CGFloat w) {
    UIColor *gold = [UIColor colorWithRed:0.88 green:0.65 blue:0 alpha:1];
    text(@"‹ Notes", 5, 22, 5.4, UIFontWeightRegular, gold, -1);
    text(@"Packing", 6, 35, 8.5, UIFontWeightBold, UIColor.blackColor, -1);
    NSArray *lines = @[@"Charger", @"Passport", @"Two shirts", @"Headphones", @"Toothbrush", @"Book"];
    for (int i = 0; i < 6; i++) {
        UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(6.9, 42.4 + i * 11, 5.2, 5.2)];
        dot.lineWidth = 0.6;
        [(i < 2 ? gold : [UIColor colorWithWhite:0.78 alpha:1]) set];
        if (i < 2) [dot fill];
        else [dot stroke];
        text(lines[i], 16, 46.8 + i * 11, 5, UIFontWeightRegular, i < 2 ? [UIColor colorWithWhite:0.55 alpha:1] : UIColor.blackColor, -1);
    }
}

static void settings(CGFloat w) {
    text(@"Settings", 6, 28, 9.5, UIFontWeightBold, UIColor.blackColor, -1);
    NSArray *groups = @[@[@"Wi-Fi", @"Bluetooth", @"Cellular"], @[@"General", @"Display", @"Sounds", @"Battery"]];
    NSArray *colors = @[@[UIColor.systemBlueColor, UIColor.systemBlueColor, UIColor.systemGreenColor],
                        @[UIColor.systemGrayColor, UIColor.systemBlueColor, UIColor.systemPinkColor, UIColor.systemGreenColor]];
    for (int g = 0; g < 2; g++) {
        NSArray *rows = groups[g];
        CGFloat y = g ? 82 : 34;
        box(5, y, w - 10, rows.count * 13, 4, UIColor.whiteColor);
        for (NSUInteger i = 0; i < rows.count; i++) {
            box(8, y + 3 + i * 13, 7, 7, 1.8, colors[g][i]);
            text(rows[i], 18, y + 8.4 + i * 13, 4.9, UIFontWeightRegular, UIColor.blackColor, -1);
            text(@"›", w - 9, y + 8.6 + i * 13, 6, UIFontWeightRegular, [UIColor colorWithWhite:0.78 alpha:1], 1);
        }
    }
}

UIView *GPAppPicture(NSInteger app) {
    static UIImage *images[3];
    CGSize size = GPMiniCard.size;
    if (!images[app]) {
        UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
        format.opaque = YES;
        images[app] = [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
            box(0, 0, size.width, size.height, 0, app == 2 ? [UIColor colorWithRed:0.95 green:0.95 blue:0.97 alpha:1] : UIColor.whiteColor);
            text(@"9:41", 12, 9.5, 4.6, UIFontWeightSemibold, UIColor.blackColor, -1);
            box(size.width - 17, 6, 8, 4, 1.2, UIColor.blackColor);
            if (app == 0) messages(size.width);
            else if (app == 1) notes(size.width);
            else settings(size.width);
        }];
    }
    return [[UIImageView alloc] initWithImage:images[app]];
}
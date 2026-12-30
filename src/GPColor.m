#import "GPColor.h"

@interface UIImage (GPPrivate)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundle format:(int)format scale:(CGFloat)scale;
@end

static UIColor *mainColor(UIImage *icon) {
    enum { kSide = 24, kHues = 18 };
    uint8_t pixels[kSide * kSide * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, kSide, kSide, 8, kSide * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (!context) return nil;
    CGContextDrawImage(context, CGRectMake(0, 0, kSide, kSide), icon.CGImage);
    CGContextRelease(context);
    double weight[kHues] = {0}, sum[kHues][3] = {{0}};
    for (int i = 0; i < kSide * kSide; i++) {
        double c[3] = {pixels[i * 4] / 255.0, pixels[i * 4 + 1] / 255.0, pixels[i * 4 + 2] / 255.0};
        double high = MAX(c[0], MAX(c[1], c[2])), low = MIN(c[0], MIN(c[1], c[2])), range = high - low;
        if (range < 0.2) continue; // gray
        double hue = high == c[0] ? (c[1] - c[2]) / range : high == c[1] ? 2 + (c[2] - c[0]) / range : 4 + (c[0] - c[1]) / range;
        int bin = (int)((hue < 0 ? hue + 6 : hue) / 6 * kHues) % kHues;
        weight[bin] += range;
        for (int k = 0; k < 3; k++) sum[bin][k] += c[k] * range;
    }
    int best = 0;
    for (int i = 1; i < kHues; i++) if (weight[i] > weight[best]) best = i;
    if (weight[best] < 8) return nil;
    double w = weight[best], *s = sum[best], lift = MAX(0.75 / MAX(MAX(s[0], MAX(s[1], s[2])) / w, 0.01), 1); // dark ones would be lost
    return [UIColor colorWithRed:MIN(s[0] / w * lift, 1) green:MIN(s[1] / w * lift, 1) blue:MIN(s[2] / w * lift, 1) alpha:1];
}

UIColor *GPAppColor(NSString *bundle) {
    static NSMutableDictionary *known;
    if (!known) known = [NSMutableDictionary new];
    if (!bundle || ![UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) return nil;
    id color = known[bundle];
    if (!color) {
        UIImage *icon = [UIImage _applicationIconImageForBundleIdentifier:bundle format:0 scale:2];
        color = known[bundle] = (icon.CGImage ? mainColor(icon) : nil) ?: (id)NSNull.null;
    }
    return color == NSNull.null ? nil : color;
}

#import "GPFigure.h"
#import <QuartzCore/QuartzCore.h>

// Private parts of QuartzCore, the same from iOS 15 to 26.
typedef struct { CGFloat x, y, z; } GPPoint3D;
typedef struct { CGPoint from; GPPoint3D to; } GPMeshVertex;
typedef struct { unsigned int indices[4]; float w[4]; } GPMeshFace;

@interface CAMeshTransform : NSObject <NSMutableCopying>
+ (instancetype)meshTransformWithVertexCount:(NSUInteger)vertexCount vertices:(const GPMeshVertex *)vertices
    faceCount:(NSUInteger)faceCount faces:(const GPMeshFace *)faces depthNormalization:(NSString *)normalization;
@end

@interface NSObject (GPMutableMesh)
- (void)setSubdivisionSteps:(int)steps;
@end

@interface CALayer (GPPrivate)
@property (copy) CAMeshTransform *meshTransform;
@end

static Class meshClass(void) { // nil if this iOS can't bend layers
    static Class mesh;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        mesh = NSClassFromString(@"CAMeshTransform");
        if (![mesh respondsToSelector:@selector(meshTransformWithVertexCount:vertices:faceCount:faces:depthNormalization:)] ||
            ![CALayer instancesRespondToSelector:@selector(setMeshTransform:)]) mesh = nil;
    });
    return mesh;
}

// The strip of colors, see GPPaint
static UIImage *paints(UIColor *tint) {
    static NSMutableDictionary<id, UIImage *> *made;
    if (!made) made = [NSMutableDictionary new];
    UIImage *image = made[tint ?: (id)NSNull.null];
    if (image) return image;
    if (made.count > 12) [made removeAllObjects];
    const CGFloat cell = 32;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.opaque = NO;
    format.scale = 2;
    image = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(cell * GP_PAINTS, cell) format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        double colors[GP_PAINTS][4] = {{1, 0.45, 0.05, 1}, {1, 0.85, 0.35, 1}, {0.8, 0.81, 0.84, 0.62}, {0.5, 0.51, 0.55, 0.6},
                                             {1, 0.1, 0.25, 0.75}, {0, 0.9, 1, 0.75}, {1, 1, 1, 0.45}, {1, 0.55, 0.1, 1}};
        CGFloat own[3];
        if ([tint getRed:&own[0] green:&own[1] blue:&own[2] alpha:NULL]) for (int k = 0; k < 3; k++) {
            colors[GPEmber][k] = colors[GPFlame][k] = own[k];
            colors[GPSpark][k] = own[k] + (1 - own[k]) * 0.55;
            colors[GPHaze][k] = own[k] * 0.6 + 0.8 * 0.4;
            colors[GPSoot][k] = own[k] * 0.6;
        }
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        for (int i = 0; i < GP_PAINTS; i++) {
            const double *c = colors[i];
            if (i > GPSoot) {
                [[UIColor colorWithRed:c[0] green:c[1] blue:c[2] alpha:c[3]] setFill];
                UIRectFill(CGRectMake(cell * i, 0, cell, cell));
                continue;
            }
            CGFloat parts[12] = {c[0], c[1], c[2], c[3], c[0], c[1], c[2], c[3] * 0.55, c[0], c[1], c[2], 0}, at[3] = {0, 0.45, 1};
            CGGradientRef soft = CGGradientCreateWithColorComponents(space, parts, at, 3);
            CGPoint middle = CGPointMake(cell * (i + 0.5), cell / 2);
            CGContextDrawRadialGradient(context.CGContext, soft, middle, 0, middle, cell * 0.47, 0);
            CGGradientRelease(soft);
        }
        CGColorSpaceRelease(space);
    }];
    made[tint ?: (id)NSNull.null] = image;
    return image;
}

@implementation GPFigure {
    UIView *_warped;          // the picture; for the animations in pieces, the whole sheet
    CAShapeLayer *_outline;   // Liquid's shape
    CAGradientLayer *_shade;  // and how black it is
    CAShapeLayer *_ink;
    UIImageView *_colors;
    CGFloat _corner;
    CGRect _start;
    GPSetup _setup;
}

- (instancetype)initWithPicture:(UIView *)picture back:(UIColor *)back card:(CGRect)card island:(CGRect)island
    corner:(CGFloat)corner effect:(GPEffect)effect bounds:(CGRect)bounds {
    if (!(self = [super initWithFrame:bounds])) return nil;
    _effect = meshClass() ? effect : GPLiquid;
    _setup = (GPSetup){{0}, {island.origin.x, island.origin.y, island.size.width, island.size.height}, corner};
    _corner = corner;
    _start = card;
    self.card = card;
    if (_effect == GPLiquid) {
        _warped = [[UIView alloc] initWithFrame:card];
        picture.frame = _warped.bounds;
        [_warped addSubview:picture];
        [self addSubview:_warped];
        _shade = [CAGradientLayer layer];
        _shade.locations = @[@0, @0.35, @1];
        [self.layer addSublayer:_shade];
        _outline = [CAShapeLayer layer];
        self.layer.mask = _outline;
    } else {
        [self layOutSheetWith:picture back:back];
        if (_effect == GPInk) {
            _ink = [CAShapeLayer layer];
            _ink.fillColor = UIColor.blackColor.CGColor;
            [self.layer addSublayer:_ink];
        }
    }
    return self;
}

// See GPEffect.h. It lies in the middle, since iOS may leave out what is off the screen, even if the pieces are not.
- (void)layOutSheetWith:(UIView *)picture back:(UIColor *)back {
    CGFloat w = _start.size.width, h = _start.size.height;
    _warped = [[UIView alloc] initWithFrame:CGRectMake((self.bounds.size.width - w) / 2,
        MAX((self.bounds.size.height - h * GP_SHEET) / 2, 0), w, h * GP_SHEET)];
    UIView *round = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    round.clipsToBounds = YES;
    round.layer.cornerRadius = _setup.corner;
    round.layer.cornerCurve = kCACornerCurveContinuous;
    picture.frame = round.bounds;
    [round addSubview:picture];
    [_warped addSubview:round];
    UIView *strip = [[UIView alloc] initWithFrame:CGRectMake(0, h * GP_BACK, w, h * GP_STRIP)];
    strip.backgroundColor = back;
    [_warped addSubview:strip];
    CAGradientLayer *shadow = [CAGradientLayer layer];
    shadow.frame = CGRectMake(0, h * GP_SHADE, w, h * GP_STRIP);
    shadow.colors = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor, (id)UIColor.blackColor.CGColor];
    shadow.startPoint = CGPointMake(GP_SHADE_EDGE, 0.5);
    shadow.endPoint = CGPointMake(1 - GP_SHADE_EDGE, 0.5);
    [_warped.layer addSublayer:shadow];
    if (_effect >= GPBurn) {
        UIImageView *colors = _colors = [[UIImageView alloc] initWithImage:paints(nil)];
        colors.frame = CGRectMake(0, h * GP_PAINT, w, h * GP_STRIP);
        [_warped addSubview:colors];
    }
    [self addSubview:_warped];
}

- (void)setTint:(UIColor *)tint {
    _tint = tint;
    _colors.image = paints(tint);
}

- (void)setCard:(CGRect)card {
    _card = card;
    if (_start.size.width > 0) _setup.corner = _corner * card.size.width / _start.size.width;
    _setup.card = (GPRect){card.origin.x, card.origin.y, card.size.width, card.size.height};
}

- (void)show:(double)t {
    if (_effect == GPLiquid) {
        [self pourInto:GPShapeAt(&_setup, t)];
        return;
    }
    GPPieces pieces;
    GPPiecesAt(_effect, &_setup, t, &pieces);
    _warped.hidden = !pieces.faceCount;
    if (pieces.faceCount) [self cutInto:&pieces];
    if (_ink) [self drip:t];
}

#pragma mark - Liquid

- (void)pourInto:(GPShape)shape {
    GPPoint edge[GP_OUTLINE_POINTS];
    GPOutline(&_setup, &shape, edge);
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, edge[0].x, edge[0].y);
    for (int i = 1; i < GP_OUTLINE_POINTS; i++) CGPathAddLineToPoint(path, NULL, edge[i].x, edge[i].y);
    CGPathCloseSubpath(path);
    _outline.path = path;
    CGPathRelease(path);

    [self bend:&shape];

    _shade.frame = CGRectMake(0, shape.top, self.bounds.size.width, shape.bottom - shape.top);
    double middle = shape.darkBottom + (shape.darkTop - shape.darkBottom) * 0.25;
    _shade.colors = @[(id)[UIColor colorWithWhite:0 alpha:shape.darkTop].CGColor,
                      (id)[UIColor colorWithWhite:0 alpha:middle].CGColor,
                      (id)[UIColor colorWithWhite:0 alpha:shape.darkBottom].CGColor];
    CGFloat r, g, b;
    if (![_tint getRed:&r green:&g blue:&b alpha:NULL]) return;
    double lit = 1 - 0.75 * shape.darkBottom; // it still gets black at the end
    _shade.colors = @[_shade.colors[0],
                      (id)[UIColor colorWithRed:r * lit green:g * lit blue:b * lit alpha:MAX(middle, 0.8 * shape.darkTop)].CGColor,
                      (id)[UIColor colorWithRed:r * lit green:g * lit blue:b * lit alpha:MAX(shape.darkBottom, 0.38 * shape.darkTop)].CGColor];
}

- (void)bend:(const GPShape *)shape {
    Class mesh = meshClass();
    if (!mesh) { // without it the picture only gets smaller, and the outline still bends
        _warped.frame = CGRectMake(shape->bodyX - shape->body, shape->top, shape->body * 2, shape->bottom - shape->top);
        _warped.subviews.firstObject.frame = _warped.bounds;
        return;
    }

    enum { kVertices = (GP_ROWS + 1) * (GP_COLS + 1), kFaces = GP_ROWS * GP_COLS };
    GPPoint grid[kVertices];
    GPGrid(shape, grid);
    GPMeshVertex vertices[kVertices];
    for (int i = 0; i < kVertices; i++) {
        vertices[i].from = CGPointMake((CGFloat)(i % (GP_COLS + 1)) / GP_COLS, (CGFloat)(i / (GP_COLS + 1)) / GP_ROWS);
        vertices[i].to = (GPPoint3D){(grid[i].x - _start.origin.x) / _start.size.width, (grid[i].y - _start.origin.y) / _start.size.height, 0};
    }
    GPMeshFace faces[kFaces];
    for (int i = 0; i < kFaces; i++) {
        unsigned int a = (unsigned int)(i / GP_COLS * (GP_COLS + 1) + i % GP_COLS), below = a + GP_COLS + 1;
        faces[i] = (GPMeshFace){{a, a + 1, below + 1, below}, {0, 0, 0, 0}};
    }
    _warped.layer.meshTransform = [mesh meshTransformWithVertexCount:kVertices vertices:vertices
        faceCount:kFaces faces:faces depthNormalization:@"none"];
}

#pragma mark - In pieces

- (void)cutInto:(const GPPieces *)pieces {
    CGRect sheet = _warped.frame;
    GPMeshVertex vertices[GP_MOST_VERTICES];
    for (int i = 0; i < pieces->vertexCount; i++) {
        GPVertex v = pieces->vertices[i];
        vertices[i].from = CGPointMake(v.from.x, v.from.y / GP_SHEET);
        vertices[i].to = (GPPoint3D){(v.to.x - sheet.origin.x) / sheet.size.width, (v.to.y - sheet.origin.y) / sheet.size.height, 0};
    }
    GPMeshFace faces[GP_MOST_FACES];
    for (int i = 0; i < pieces->faceCount; i++) {
        const unsigned int *f = pieces->faces[i];
        faces[i] = (GPMeshFace){{f[0], f[1], f[2], f[3]}, {0, 0, 0, 0}};
    }
    id mesh = [[meshClass() meshTransformWithVertexCount:(NSUInteger)pieces->vertexCount vertices:vertices
        faceCount:(NSUInteger)pieces->faceCount faces:faces depthNormalization:@"none"] mutableCopy];
    if ([mesh respondsToSelector:@selector(setSubdivisionSteps:)]) [mesh setSubdivisionSteps:0]; // or loose pieces lose their corners
    _warped.layer.meshTransform = mesh;
}

- (void)drip:(double)t {
    GPDrip drips[GP_DRIPS];
    int count = GPDripsAt(&_setup, t, drips);
    CGMutablePathRef path = CGPathCreateMutable();
    for (int i = 0; i < count; i++) {
        GPDrip d = drips[i];
        double middle = (d.top + d.shoulder) / 2, left = d.x - d.r, right = d.x + d.r;
        CGPathMoveToPoint(path, NULL, d.root - d.rootHalf, d.top);
        CGPathAddCurveToPoint(path, NULL, d.root - d.rootHalf, middle, left, middle, left, d.shoulder);
        CGPathAddLineToPoint(path, NULL, left, d.y - d.r);
        CGPathAddArc(path, NULL, d.x, d.y - d.r, d.r, M_PI, 0, true); // around the bottom
        CGPathAddLineToPoint(path, NULL, right, d.shoulder);
        CGPathAddCurveToPoint(path, NULL, right, middle, d.root + d.rootHalf, middle, d.root + d.rootHalf, d.top);
        CGPathCloseSubpath(path);
    }
    _ink.path = path;
    CGPathRelease(path);
}

@end
#include "GPShape.h"
#include <math.h>

static double clamp(double v, double low, double high) { return v < low ? low : v > high ? high : v; }
static double mix(double a, double b, double t) { return a + (b - a) * t; }
static double smooth(double from, double to, double v) {
    double t = clamp((v - from) / (to - from), 0, 1);
    return t * t * (3 - 2 * t);
}

// A curve through evenly spaced values that never overshoots them (Fritsch-Carlson).
#define KNOTS 8
static double slope(const double *v, int i) {
    if (i == 0 || i == KNOTS - 1) return 0;
    double a = v[i] - v[i - 1], b = v[i + 1] - v[i];
    return a * b <= 0 ? 0 : 2 * a * b / (a + b);
}
static double curve(const double *v, double t) {
    double at = clamp(t, 0, 1) * (KNOTS - 1);
    int i = (int)at;
    if (i > KNOTS - 2) i = KNOTS - 2;
    double s = at - i, s2 = s * s, s3 = s2 * s;
    return (2 * s3 - 3 * s2 + 1) * v[i] + (s3 - 2 * s2 + s) * slope(v, i)
         + (3 * s2 - 2 * s3) * v[i + 1] + (s3 - s2) * slope(v, i + 1);
}

// Measured from the reference video, about 0.04 s apart.
static const double kBottom[KNOTS] = {1.00, 0.97, 0.82, 0.66, 0.41, 0.26, 0.10, 0.00}; // 1 = the card's bottom, 0 = the island
static const double kBody[KNOTS]   = {1.00, 1.00, 0.93, 0.74, 0.43, 0.29, 0.20, 0.16}; // share of the card's width
static const double kTop[KNOTS]    = {1.00, 0.52, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00}; // 1 = the card's top, 0 = the island
static const double kNeck[KNOTS]   = {1.00, 0.48, 0.17, 0.16, 0.16, 0.17, 0.18, 0.18}; // share of the card's width

GPShape GPShapeAt(const GPSetup *setup, double t) {
    t = clamp(t, 0, 1);
    const GPRect card = setup->card, island = setup->island;
    double middle = island.y + island.h / 2, edge = island.y + island.h;
    double cardX = card.x + card.w / 2, islandX = island.x + island.w / 2;
    GPShape s;
    s.attach = smooth(0.20, 0.32, t);
    // Once stuck, the top hides behind the island.
    s.top = mix(mix(edge, card.y, curve(kTop, t)), middle, s.attach);
    s.bottom = mix(middle, card.y + card.h, curve(kBottom, t));
    if (s.bottom < s.top + 1) s.bottom = s.top + 1;
    // The neck has to fit under the island, whatever the card's size.
    double limit = mix(card.w / 2, fmin(card.w / 2, island.w * 0.32), smooth(0, 0.29, t));
    s.neck = fmin(card.w / 2 * curve(kNeck, t), limit);
    s.body = card.w / 2 * curve(kBody, t);
    s.body = fmin(s.body, mix(card.w / 2, island.w * 0.32, smooth(0.6, 1, t)));
    s.neckX = mix(cardX, islandX, smooth(0, 0.28, t));
    s.bodyX = mix(cardX, islandX, smooth(0.05, 0.6, t));
    s.darkTop = smooth(0.18, 0.32, t);
    s.darkBottom = smooth(0.36, 0.74, t);
    return s;
}

void GPSpan(const GPShape *s, double y, double *center, double *half) {
    double v = clamp((y - s->top) / (s->bottom - s->top), 0, 1);
    double open = smooth(0, 0.72, v);
    *half = mix(s->neck, s->body, open);
    *center = mix(s->neckX, s->bodyX, open);
}

// How far a round corner cuts in, at `distance` from the shape's end.
static double cut(double radius, double distance) {
    if (distance >= radius) return 0;
    double d = radius - fmax(distance, 0);
    return radius - sqrt(fmax(radius * radius - d * d, 0));
}

void GPOutline(const GPSetup *setup, const GPShape *s, GPPoint *points) {
    const int side = GP_OUTLINE_POINTS / 2, bend = 16;
    const GPRect island = setup->island;
    double length = s->bottom - s->top, edge = island.y + island.h;
    double topCorner = fmin(fmin(setup->corner, s->neck), length / 2);
    double bottomCorner = fmin(fmin(setup->corner, s->body), length / 2);
    double flare = fmax(island.h * 0.75, 8);
    for (int i = 0; i < side; i++) {
        double y; // more points around the corners
        if (i < bend) y = s->top + topCorner * (1 - cos(M_PI_2 * i / bend));
        else if (i >= side - bend) y = s->bottom - bottomCorner * (1 - cos(M_PI_2 * (side - 1 - i) / bend));
        else y = mix(s->top + topCorner, s->bottom - bottomCorner, pow((double)(i - bend) / (side - 2 * bend), 1.7));
        double center, half;
        GPSpan(s, y, &center, &half);
        half -= cut(topCorner, y - s->top) * (1 - s->attach);
        // Liquid clings to the island's lower edge before the neck narrows.
        double near = clamp(1 - (y - edge) / flare, 0, 1);
        double wide = island.w * 0.37;
        if (wide > half) half += (wide - half) * near * near * near * s->attach;
        half -= fmin(cut(bottomCorner, s->bottom - y), half);
        points[i] = (GPPoint){center + half, y};
        points[GP_OUTLINE_POINTS - 1 - i] = (GPPoint){center - half, y};
    }
}

void GPGrid(const GPShape *s, GPPoint *points) {
    for (int row = 0; row <= GP_ROWS; row++) {
        double y = mix(s->top, s->bottom, (double)row / GP_ROWS), center, half;
        GPSpan(s, y, &center, &half);
        for (int col = 0; col <= GP_COLS; col++) {
            *points++ = (GPPoint){center + half * (2.0 * col / GP_COLS - 1), y};
        }
    }
}

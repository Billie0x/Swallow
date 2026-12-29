// The liquid shape of a card on its way into the island. Plain C, so it can be tested off the phone.
#ifndef GPSHAPE_H
#define GPSHAPE_H

typedef struct { double x, y; } GPPoint;
typedef struct { double x, y, w, h; } GPRect;

typedef struct {
    GPRect card;   // where the card starts
    GPRect island; // where it goes
    double corner; // the card's corner radius
} GPSetup;

typedef struct {
    double top, bottom;         // the shape's extent
    double neck, body;          // half widths at the top and at the bottom
    double neckX, bodyX;        // centers of those two
    double attach;              // 0 = a free card, 1 = stuck to the island
    double darkTop, darkBottom; // how black it is there, 0 to 1
} GPShape;

#define GP_HELD 0.32 // t of a card that is stuck to the island but still in the hand
#define GP_ROWS 32
#define GP_COLS 8
#define GP_OUTLINE_POINTS 128

// t: 0 = a resting card, 1 = swallowed.
GPShape GPShapeAt(const GPSetup *setup, double t);

// The picture's center and half width at height y, before corners and the flare are cut.
void GPSpan(const GPShape *shape, double y, double *center, double *half);

// A closed outline of GP_OUTLINE_POINTS points, clockwise from the top left.
void GPOutline(const GPSetup *setup, const GPShape *shape, GPPoint *points);

// Where the picture's grid points go: (GP_ROWS + 1) rows of (GP_COLS + 1).
void GPGrid(const GPShape *shape, GPPoint *points);

#endif

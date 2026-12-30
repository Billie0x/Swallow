#include "GPEffect.h"
#include <math.h>

static double clamp(double v, double low, double high) { return v < low ? low : v > high ? high : v; }
static double unit(double v) { return clamp(v, 0, 1); }
static double mix(double a, double b, double t) { return a + (b - a) * t; }
static double ease(double t) { t = unit(t); return t * t * (3 - 2 * t); }

double GPDuration(GPEffect effect) {
    static const double seconds[GP_EFFECTS] = {0.32, 0.5, 0.55, 0.6, 0.75, 0.75, 0.9, 0.75, 0.55, 0.65, 0.85};
    return seconds[effect];
}

double GPArrival(GPEffect effect) {
    static const double when[GP_EFFECTS] = {0.25, 0.65, 0.4, 0.4, 0.6, 0.8, 0.35, 0.5, 0.45, 0.75, 0.45};
    return when[effect];
}

typedef struct {
    GPRect card, island;
    double cardX, islandX, islandY; // centers
    double size;                    // 1 for a card 84 wide, the size these were drawn at
    double t;
} Scene;

static Scene sceneOf(const GPSetup *setup, double t) {
    GPRect c = setup->card, i = setup->island;
    return (Scene){c, i, c.x + c.w / 2, i.x + i.w / 2, i.y + i.h / 2, c.w / 84, unit(t)};
}

static unsigned int add(GPPieces *p, double u, double v, GPPoint to) {
    p->vertices[p->vertexCount] = (GPVertex){{u, v}, to};
    return (unsigned int)p->vertexCount++;
}

static unsigned int addShade(GPPieces *p, double dark, GPPoint to) {
    return add(p, mix(GP_SHADE_EDGE, 1 - GP_SHADE_EDGE, unit(dark)), GP_SHADE + GP_STRIP / 2, to);
}

static void face(GPPieces *p, unsigned int a, unsigned int b, unsigned int c, unsigned int d) {
    unsigned int *f = p->faces[p->faceCount++];
    f[0] = a; f[1] = b; f[2] = c; f[3] = d;
}

// How black a piece is at height y: the closer to the island, the blacker.
static double darkness(const Scene *s, double y) {
    double away = y - (s->island.y + s->island.h);
    return ease(1 - away / fmax(s->island.h * 1.6, 1)) * ease(s->t / 0.25);
}

typedef GPPoint (*Move)(const Scene *s, double u, double v, int piece);

// One piece of the picture, from u0 to u1, bent as `move` says.
static void bend(GPPieces *p, const Scene *s, double u0, double u1, int columns, int rows, int piece, Move move) {
    unsigned int first = (unsigned int)p->vertexCount, shades = first + (unsigned int)((columns + 1) * (rows + 1));
    for (int layer = 0; layer < 2; layer++) {
        for (int j = 0; j <= rows; j++) for (int i = 0; i <= columns; i++) {
            double u = mix(u0, u1, (double)i / columns), v = (double)j / rows;
            GPPoint to = move(s, u, v, piece);
            if (layer) addShade(p, darkness(s, to.y), to);
            else add(p, u, v, to);
        }
    }
    for (int j = 0; j < rows; j++) for (int i = 0; i < columns; i++) {
        unsigned int a = (unsigned int)(j * (columns + 1) + i), below = a + (unsigned int)columns + 1;
        face(p, first + a, first + a + 1, first + below + 1, first + below);
        face(p, shades + a, shades + a + 1, shades + below + 1, shades + below);
    }
}

// Vortex

static GPPoint whirl(const Scene *s, double u, double v, int piece) {
    (void)piece;
    double e = ease(s->t), size = 1 - e * 0.97;
    double x = (u - 0.5) * s->card.w, y = (v - 0.5) * s->card.h;
    double far = hypot(x, y) / hypot(s->card.w / 2, s->card.h / 2);
    // The middle turns more. Any more than this and pieces turn inside out, which iOS draws as big as the screen.
    double turn = e * 4.5 + 2 * ease(s->t / 0.6) * (1 - far);
    return (GPPoint){mix(s->cardX, s->islandX, e) + (x * cos(turn) - y * sin(turn)) * size,
                     mix(s->card.y + s->card.h / 2, s->islandY, s->t * s->t) + (x * sin(turn) + y * cos(turn)) * size};
}

// Noodles

#define NOODLES 7
static GPPoint slurp(const Scene *s, double u, double v, int k) {
    static const double wait[NOODLES] = {0.3, 0.1, 0.42, 0, 0.36, 0.16, 0.5};
    double own = unit(s->t * 1.6 - wait[k]);
    double up = unit(own * 1.6 - v * 0.6), in = ease(own * 2.4 - v * 1.2), middle = (k + 0.5) / NOODLES;
    double wiggle = sin(v * 9 + s->t * 22 + k * 2) * 7 * s->size * sin(M_PI * unit(own * 1.1)) * v;
    double x = mix(s->card.x + u * s->card.w, s->islandX + (middle - 0.5) * s->island.w * 0.5 + (u - middle) * s->card.w * 0.57, in);
    return (GPPoint){x + wiggle * (1 - up), mix(s->card.y + v * s->card.h, s->islandY, up * up)};
}

// Pixels

#define ACROSS 8
#define DOWN 16
static double chance(int i, int j) { // 0 to 1, always the same for a tile
    double v = fabs(sin(i * 12.9 + j * 78.2) * 43758.5);
    return v - floor(v);
}

static void crumble(GPPieces *p, const Scene *s) {
    double w = s->card.w / ACROSS, h = s->card.h / DOWN;
    for (int j = DOWN - 1; j >= 0; j--) for (int i = 0; i < ACROSS; i++) {
        double luck = chance(i, j), own = unit(s->t * 1.9 - (double)j / DOWN * 0.6 - luck * 0.3);
        if (own >= 1) continue;
        double e = own * own, size = 1 - e * 0.75, turn = (luck - 0.5) * 5 * e;
        double x = mix(s->card.x + (i + 0.5) * w, s->islandX + (i - 3.5) * s->island.w * 0.06, e) + sin(own * M_PI) * (luck - 0.5) * 46 * s->size;
        double y = mix(s->card.y + (j + 0.5) * h, s->islandY, e), dark = darkness(s, y);
        unsigned int first = (unsigned int)p->vertexCount;
        for (int layer = 0; layer < (dark > 0.01 ? 2 : 1); layer++) {
            for (int c = 0; c < 4; c++) {
                int right = c == 1 || c == 2, low = c > 1;
                double dx = (right - 0.5) * w * size, dy = (low - 0.5) * h * size;
                GPPoint to = {x + dx * cos(turn) - dy * sin(turn), y + dx * sin(turn) + dy * cos(turn)};
                if (layer) addShade(p, dark, to);
                else add(p, (double)(i + right) / ACROSS, (double)(j + low) / DOWN, to);
            }
            face(p, first, first + 1, first + 2, first + 3);
            first += 4;
        }
    }
}

// Ink

#define COVERED 0.55 // the card is under the ink by then, and gone when it flows back

static void rest(GPPieces *p, const Scene *s) {
    GPRect c = s->card;
    add(p, 0, 0, (GPPoint){c.x, c.y});
    add(p, 1, 0, (GPPoint){c.x + c.w, c.y});
    add(p, 1, 1, (GPPoint){c.x + c.w, c.y + c.h});
    add(p, 0, 1, (GPPoint){c.x, c.y + c.h});
    face(p, 0, 1, 2, 3);
}

int GPDripsAt(const GPSetup *setup, double t, GPDrip *drips) {
    static const double wait[GP_DRIPS] = {0.16, 0, 0.26, 0.08, 0.3, 0.04, 0.2};
    Scene s = sceneOf(setup, t);
    double down = unit(s.t / 0.52), back = unit((s.t - 0.58) / 0.42), up = back * back;
    double top = s.islandY, end = s.card.y + s.card.h + 2 * s.size;
    double spread = ease(down * 1.7) * (1 - ease(up * 1.15));
    int count = 0;
    for (int k = 0; k < GP_DRIPS; k++) {
        double side = (k - 3) / 3.0; // -1 to 1
        double y = mix(mix(top, end, ease(down * 1.35 - wait[k])), top, unit(up * 1.25 - wait[k] * 0.5));
        double r = mix(s.island.w * 0.06, s.card.w * 0.113, spread);
        if (y < s.island.y + s.island.h + 1) continue;
        drips[count++] = (GPDrip){s.islandX + side * s.island.w * 0.33, s.island.w * 0.1, top,
            fmin(y - r, fmax(s.card.y - 14 * s.size, top)), mix(s.cardX, s.islandX, ease(up * 1.15)) * spread + s.islandX * (1 - spread)
            + side * mix(s.island.w * 0.33, s.card.w * 0.43, spread), y, r};
    }
    return count;
}

// Fold

// A sheet of paper between y0 and y1 (or x0 and x1, turned around) whose far edge comes toward the eye by `rise`.
static void paper(GPPieces *p, const Scene *s, const GPPoint to[4], int back, double v0, double v1, double shade) {
    unsigned int first = (unsigned int)p->vertexCount;
    double strip = GP_BACK + GP_STRIP / 2;
    add(p, back ? 0.3 : 0, back ? strip : v0, to[0]);
    add(p, back ? 0.7 : 1, back ? strip : v0, to[1]);
    add(p, back ? 0.7 : 1, back ? strip : v1, to[2]);
    add(p, back ? 0.3 : 0, back ? strip : v1, to[3]);
    face(p, first, first + 1, first + 2, first + 3);
    for (int i = 0; i < 4; i++) addShade(p, fmax(shade, darkness(s, to[i].y)), to[i]);
    face(p, first + 4, first + 5, first + 6, first + 7);
}

static void fold(GPPieces *p, const Scene *s) {
    double w = s->card.w, h = s->card.h, top = s->card.y;
    double a = ease(s->t / 0.22) * M_PI, b = ease((s->t - 0.22) / 0.22) * M_PI, c = ease((s->t - 0.44) / 0.22) * M_PI;
    double go = unit((s->t - 0.66) / 0.34), k = go * go, size = mix(1, fmin(0.18, s->island.h * 0.6 / (h / 4)), k);
    // The folded sheet flies to the island around the middle of what is left of it.
    double hub = top + h / 8, x = mix(s->cardX, s->islandX, k), y = mix(hub, s->islandY, k);
#define AT(px, py) ((GPPoint){x + ((px) - s->cardX) * size, y + ((py) - hub) * size})
    double left = s->cardX - w / 2, right = s->cardX + w / 2, middle = top + h / 2;
    if (b <= 0) { // the lower half comes up
        paper(p, s, (GPPoint[4]){AT(left, top), AT(right, top), AT(right, middle), AT(left, middle)}, 0, 0, 0.5, 0);
        double edge = middle + h / 2 * cos(a), wide = w * 0.07 * sin(a);
        paper(p, s, (GPPoint[4]){AT(left, middle), AT(right, middle), AT(right + wide, edge), AT(left - wide, edge)},
              a > M_PI_2, 0.5, 1, 0.3 * sin(a) + (a > M_PI_2 ? 0.05 : 0));
        return;
    }
    double shift = w / 4 * b / M_PI; // keeps it in the middle
    if (c <= 0) { // the right half comes over
        double crease = s->cardX + shift, edge = crease + w / 2 * cos(b), tall = h * 0.03 * sin(b);
        paper(p, s, (GPPoint[4]){AT(left + shift, top), AT(crease, top), AT(crease, middle), AT(left + shift, middle)}, 1, 0, 0, 0.05);
        paper(p, s, (GPPoint[4]){AT(crease, top), AT(edge, top - tall), AT(edge, middle + tall), AT(crease, middle)}, 1, 0, 0, 0.05 + 0.27 * sin(b) + 0.04 * b / M_PI);
        return;
    }
    double crease = top + h / 4, edge = crease + h / 4 * cos(c), wide = w * 0.04 * sin(c); // and up once more
    paper(p, s, (GPPoint[4]){AT(s->cardX - w / 4, top), AT(s->cardX + w / 4, top), AT(s->cardX + w / 4, crease), AT(s->cardX - w / 4, crease)}, 1, 0, 0, 0.09);
    paper(p, s, (GPPoint[4]){AT(s->cardX - w / 4, crease), AT(s->cardX + w / 4, crease), AT(s->cardX + w / 4 + wide, edge), AT(s->cardX - w / 4 - wide, edge)},
          1, 0, 0, 0.09 + 0.25 * sin(c) - 0.05 * c / M_PI);
#undef AT
}

// A patch of color. to: around its edge.
static void paint(GPPieces *p, GPPaint color, const GPPoint to[4]) {
    double in = color <= GPSoot ? 0.02 : 0.3; // even colors keep away from their neighbors
    double u0 = (color + in) / GP_PAINTS, u1 = (color + 1 - in) / GP_PAINTS, v0 = GP_PAINT + GP_STRIP * in, v1 = GP_PAINT + GP_STRIP * (1 - in);
    unsigned int first = (unsigned int)p->vertexCount;
    add(p, u0, v0, to[0]);
    add(p, u1, v0, to[1]);
    add(p, u1, v1, to[2]);
    add(p, u0, v1, to[3]);
    face(p, first, first + 1, first + 2, first + 3);
}

static void spot(GPPieces *p, GPPaint color, double x, double y, double r) {
    paint(p, color, (GPPoint[4]){{x - r, y - r}, {x + r, y - r}, {x + r, y + r}, {x - r, y + r}});
}

// Burn

#define FLAMES 14
#define EMBERS 90
#define BURNT 0.68 // nothing is left of the card
#define RAGGED 0.035

static double burning(double u, double t) { // how much of the card is left there, from the top
    double wave = sin(u * 9 + t * 14) * 0.6 + sin(u * 23 - t * 19) * 0.4;
    return unit(mix(1 + RAGGED, -RAGGED, unit(t / BURNT)) + RAGGED * wave);
}

static void burn(GPPieces *p, const Scene *s) {
    GPRect c = s->card;
#define ON(u, v) ((GPPoint){c.x + (u) * c.w, c.y + (v) * c.h})
    for (int i = 0; i < FLAMES; i++) {
        double u0 = (double)i / FLAMES, u1 = (i + 1.0) / FLAMES, e0 = burning(u0, s->t), e1 = burning(u1, s->t);
        if (e0 <= 0 && e1 <= 0) continue;
        e0 = fmax(e0, 0.004); // no triangles, see shard()
        e1 = fmax(e1, 0.004);
        unsigned int first = (unsigned int)p->vertexCount;
        double cut = fmin(e0, e1) - 0.01; // straight down to here, then a ragged end, so the picture isn't bent
        if (cut < 0.01) cut = 0;
        if (cut > 0) {
            add(p, u0, 0, ON(u0, 0));
            add(p, u1, 0, ON(u1, 0));
            add(p, u1, cut, ON(u1, cut));
            add(p, u0, cut, ON(u0, cut));
            face(p, first, first + 1, first + 2, first + 3);
            first += 4;
        }
        add(p, u0, cut, ON(u0, cut));
        add(p, u1, cut, ON(u1, cut));
        add(p, u1, e1, ON(u1, e1));
        add(p, u0, e0, ON(u0, e0));
        face(p, first, first + 1, first + 2, first + 3);
        if (s->t <= 0 || (e0 >= 1 && e1 >= 1)) continue;
        first = (unsigned int)p->vertexCount; // charred above the flames
        double dark = 0.9 * ease(s->t / 0.06);
        addShade(p, 0, ON(u0, fmax(e0 - 0.09, 0)));
        addShade(p, 0, ON(u1, fmax(e1 - 0.09, 0)));
        addShade(p, dark, ON(u1, e1));
        addShade(p, dark, ON(u0, e0));
        face(p, first, first + 1, first + 2, first + 3);
        paint(p, GPFlame, (GPPoint[4]){ON(u0, e0 - 0.008), ON(u1, e1 - 0.008), ON(u1, e1 + 0.004), ON(u0, e0 + 0.004)});
        GPPoint at = ON((u0 + u1) / 2, (e0 + e1) / 2);
        spot(p, GPEmber, at.x, at.y, (8 + 4 * sin(i * 5 + s->t * 60)) * s->size);
    }
#undef ON
    for (int k = 0; k < EMBERS; k++) {
        double u = chance(k, 1), v = chance(k, 2), own = (s->t - BURNT * (1 + RAGGED - v) / (1 + 2 * RAGGED)) / 0.3;
        if (own <= 0 || own >= 1) continue;
        double e = own * own, sway = sin(own * 8 + k) * 10 * s->size * own * (1 - e);
        spot(p, k % 3 ? GPEmber : GPSpark, mix(c.x + u * c.w, s->islandX + (u - 0.5) * s->island.w * 0.5, e) + sway,
             mix(c.y + v * c.h, s->islandY, e), mix(4.5 + 2 * chance(k, 3), 2, e) * s->size * unit(own * 6));
    }
}

// Shatter

#define RAYS 18
#define RINGS 5
#define HIT_X 0.5
#define HIT_Y 0.42

// Where a crack that runs outward from the hit crosses one that runs around it, on the card
static GPPoint crossing(int ray, int ring) {
    static const GPPoint edge[RAYS] = {{0, 0}, {0.25, 0}, {0.5, 0}, {0.75, 0}, {1, 0}, {1, 0.2}, {1, 0.4}, {1, 0.6}, {1, 0.8},
                                       {1, 1}, {0.75, 1}, {0.5, 1}, {0.25, 1}, {0, 1}, {0, 0.8}, {0, 0.6}, {0, 0.4}, {0, 0.2}};
    static const double far[RINGS] = {0, 0.38, 0.57, 0.78, 1};
    ray %= RAYS;
    GPPoint end = edge[ray];
    int side = end.x == 0 || end.x == 1, flat = end.y == 0 || end.y == 1;
    if (flat && !side) end.x += (chance(ray, 3) - 0.5) * 0.14;
    if (side && !flat) end.y += (chance(ray, 4) - 0.5) * 0.12;
    double x = end.x - HIT_X, y = end.y - HIT_Y;
    if (!ring) { // a small round one
        double angle = atan2(y * 1.45, x);
        return (GPPoint){HIT_X + 0.13 * cos(angle), HIT_Y + 0.09 * sin(angle)};
    }
    double f = far[ring] + (ring < RINGS - 1 ? (chance(ray + 7, ring) - 0.5) * 0.08 : 0);
    return (GPPoint){HIT_X + x * f, HIT_Y + y * f};
}
// Always four real corners: iOS draws a triangle, or anything else with a straight corner, as big as the screen.
static void shard(GPPieces *p, const Scene *s, GPPoint a, GPPoint b, GPPoint c, GPPoint d, int k) {
    double luck = chance(k, 5), other = chance(k, 9), cx = (a.x + b.x + c.x + d.x) / 4, cy = (a.y + b.y + c.y + d.y) / 4;
    double own = unit((s->t - 0.16 - cy * 0.2 - luck * 0.14) / 0.5);
    if (own >= 1) return;
    double e = own * own, crack = ease(s->t / 0.14), size = (1 - 0.85 * e) * (1 - 0.03 * crack), turn = (luck - 0.5) * 6 * own;
    double tilt = sin(own * (4 + 5 * other)), flat = 1 - 0.5 * tilt * tilt; // turning away from the eye
    double awayX = (cx - HIT_X) * s->card.w, awayY = (cy - HIT_Y) * s->card.h, away = fmax(hypot(awayX, awayY), 1);
    double gap = crack * (2 + 5 * other) * s->size;
    double x = mix(s->card.x + cx * s->card.w + awayX / away * gap, s->islandX + (luck - 0.5) * s->island.w * 0.5, e) + sin(own * M_PI) * (other - 0.5) * 60 * s->size;
    double y = mix(s->card.y + cy * s->card.h + awayY / away * gap, s->islandY, e);
    GPPoint from[4] = {a, b, c, d}, to[4];
    for (int i = 0; i < 4; i++) {
        double dx = (from[i].x - cx) * s->card.w * size * flat, dy = (from[i].y - cy) * s->card.h * size;
        to[i] = (GPPoint){x + dx * cos(turn) - dy * sin(turn), y + dx * sin(turn) + dy * cos(turn)};
    }
    unsigned int first = (unsigned int)p->vertexCount;
    for (int i = 0; i < 4; i++) add(p, from[i].x, from[i].y, to[i]);
    face(p, first, first + 1, first + 2, first + 3);
    if (tilt * tilt > 0.6 || (crack > 0.3 && own <= 0 && luck > 0.75)) paint(p, GPGlint, to);
    double dark = darkness(s, y);
    if (dark < 0.01) return;
    first = (unsigned int)p->vertexCount;
    for (int i = 0; i < 4; i++) addShade(p, dark, to[i]);
    face(p, first, first + 1, first + 2, first + 3);
}

static void shatter(GPPieces *p, const Scene *s) {
    if (s->t < 0.03) { // still in one piece: iOS bends the picture inside anything that isn't a rectangle
        double x = s->card.x, y = s->card.y, right = x + s->card.w, bottom = y + s->card.h;
        unsigned int first = (unsigned int)p->vertexCount;
        add(p, 0, 0, (GPPoint){x, y});
        add(p, 1, 0, (GPPoint){right, y});
        add(p, 1, 1, (GPPoint){right, bottom});
        add(p, 0, 1, (GPPoint){x, bottom});
        face(p, first, first + 1, first + 2, first + 3);
        return;
    }
    int k = 0;
    for (int ring = RINGS - 1; ring > 0; ring--) for (int ray = 0; ray < RAYS; ray++)
        shard(p, s, crossing(ray, ring), crossing(ray + 1, ring), crossing(ray + 1, ring - 1), crossing(ray, ring - 1), k++);
    for (int ray = 0; ray < RAYS; ray += 2)
        shard(p, s, crossing(ray, 0), crossing(ray + 1, 0), crossing(ray + 2, 0), (GPPoint){HIT_X, HIT_Y}, k++);
}

// Genie

static GPPoint lamp(const Scene *s, double u, double v, int piece) {
    (void)piece;
    double a = ease(s->t / 0.45), go = unit((s->t - 0.25) / 0.75), b = go * go, trip = fmax(s->card.y + s->card.h - s->islandY, 1);
    double y = mix(s->card.y + v * s->card.h, s->islandY, a * (1 - v) * (1 - v)) - s->islandY; // the top gets there first
    y = y > 0 ? fmax(y - trip * b, 0) : y * (1 - b);
    double low = unit(y / trip), in = a * (1 - ease(low * 1.1));
    double half = mix(s->card.w / 2, s->island.w * 0.4, in);
    double middle = mix(s->cardX, s->islandX, in) + sin(M_PI * low) * 0.3 * s->card.w * a; // swings around on its way
    return (GPPoint){middle + (u * 2 - 1) * half, s->islandY + y};
}

// Glitch

#define BANDS 14

static void band(GPPieces *p, double x, double y, double w, double h, int paints, double v0, double v1) {
    GPPoint to[4] = {{x - w / 2, y - h / 2}, {x + w / 2, y - h / 2}, {x + w / 2, y + h / 2}, {x - w / 2, y + h / 2}};
    if (paints >= 0) {
        paint(p, (GPPaint)paints, to);
        return;
    }
    unsigned int first = (unsigned int)p->vertexCount;
    add(p, 0, v0, to[0]);
    add(p, 1, v0, to[1]);
    add(p, 1, v1, to[2]);
    add(p, 0, v1, to[3]);
    face(p, first, first + 1, first + 2, first + 3);
}

static void glitch(GPPieces *p, const Scene *s) {
    int step = (int)(s->t * 26); // it flickers instead of moving
    double amount = ease(s->t / 0.12), h = s->card.h / BANDS;
    for (int k = 0; k < BANDS; k++) {
        double go = unit((s->t - 0.58 - k * 0.012) / 0.24), e = go * go * go;
        if (go >= 1) continue;
        double off = chance(k, step + 3) > 0.45 ? (chance(step, k) - 0.5) * 0.36 * s->card.w * amount * (1 - e) : 0;
        double x = mix(s->cardX, s->islandX, e) + off, y = mix(s->card.y + (k + 0.5) * h, s->islandY, e);
        double w = mix(s->card.w, s->island.w * 0.7, e) * (1 + 0.35 * sin(M_PI * go)), tall = h * (1 - 0.85 * ease(go * 1.6));
        double split = (3 + 9 * chance(k + 7, step)) * s->size * amount;
        if (amount > 0.02) {
            band(p, x - split, y, w, tall, GPRed, 0, 0);
            band(p, x + split, y, w, tall, GPCyan, 0, 0);
        }
        band(p, x, y, w, tall, -1, (double)k / BANDS, (k + 1.0) / BANDS);
        if (amount > 0.5 && chance(k + 31, step) > 0.8)
            band(p, x + (chance(step, k + 50) - 0.5) * w * 0.5, y, w * 0.45, tall * 0.5, step % 2 ? GPRed : GPCyan, 0, 0);
    }
}

// Smoke

#define PUFFS_X 7
#define PUFFS_Y 13

static void smoke(GPPieces *p, const Scene *s) {
    double w = s->card.w / PUFFS_X, h = s->card.h / PUFFS_Y;
    for (int layer = 0; layer < 2; layer++) for (int j = PUFFS_Y - 1; j >= 0; j--) for (int i = 0; i < PUFFS_X; i++) {
        double luck = chance(i, j), own = unit(s->t * 1.7 - (double)j / PUFFS_Y * 0.5 - luck * 0.2);
        if (own >= 1 || (layer && own <= 0)) continue;
        double e = pow(own, 2.2), sway = sin(own * 6 + luck * 6) * 16 * s->size * own * (1 - e);
        double x = mix(s->card.x + (i + 0.5) * w, s->islandX + (luck - 0.5) * s->island.w * 0.4, e) + sway;
        double y = mix(s->card.y + (j + 0.5) * h, s->islandY, e);
        if (layer) {
            spot(p, (i + j) % 3 ? GPHaze : GPSoot, x, y, mix(24 + 8 * luck, 5, e) * s->size * ease(own / 0.16));
            continue;
        }
        double left = 1 - unit((own - 0.12) / 0.16); // of the picture, once smoke covers it
        if (left <= 0) continue;
        unsigned int first = (unsigned int)p->vertexCount;
        for (int c = 0; c < 4; c++) {
            int right = c == 1 || c == 2, low = c > 1;
            add(p, (double)(i + right) / PUFFS_X, (double)(j + low) / PUFFS_Y, (GPPoint){x + (right - 0.5) * w * left, y + (low - 0.5) * h * left});
        }
        face(p, first, first + 1, first + 2, first + 3);
    }
}

// All of them
void GPPiecesAt(GPEffect effect, const GPSetup *setup, double t, GPPieces *p) {
    Scene s = sceneOf(setup, t);
    p->vertexCount = p->faceCount = 0;
    switch (effect) {
        case GPVortex: bend(p, &s, 0, 1, 10, 18, 0, whirl); break;
        case GPNoodles:
            for (int k = 0; k < NOODLES; k++) bend(p, &s, (double)k / NOODLES, (k + 1.0) / NOODLES, 1, 18, k, slurp);
            break;
        case GPPixels: crumble(p, &s); break;
        case GPInk: if (s.t < COVERED) rest(p, &s); break;
        case GPFold: fold(p, &s); break;
        case GPBurn: burn(p, &s); break;
        case GPShatter: shatter(p, &s); break;
        case GPGenie: bend(p, &s, 0, 1, 2, 30, 0, lamp); break;
        case GPGlitch: glitch(p, &s); break;
        case GPSmoke: smoke(p, &s); break;
        default: rest(p, &s); break;
    }
}

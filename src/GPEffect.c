#include "GPEffect.h"
#include <math.h>

static double clamp(double v, double low, double high) { return v < low ? low : v > high ? high : v; }
static double unit(double v) { return clamp(v, 0, 1); }
static double mix(double a, double b, double t) { return a + (b - a) * t; }
static double ease(double t) { t = unit(t); return t * t * (3 - 2 * t); }

double GPDuration(GPEffect effect) {
    static const double seconds[GP_EFFECTS] = {0.32, 0.5, 0.55, 0.6, 0.75, 0.75};
    return seconds[effect];
}

double GPArrival(GPEffect effect) {
    static const double when[GP_EFFECTS] = {0.25, 0.65, 0.4, 0.4, 0.6, 0.8};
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
        default: rest(p, &s); break;
    }
}

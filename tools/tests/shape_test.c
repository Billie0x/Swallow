// Checks the liquid shape on several phones. With an argument, also draws the steps into a PPM file.
#include "../../src/GPMotion.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int failed;
static void check(int ok, const char *phone, const char *what) {
    printf("%s  %s: %s\n", ok ? "ok  " : "FAIL", phone, what);
    failed |= !ok;
}

typedef struct { const char *name; double w, h; GPSetup s; } Phone;

static int inside(const GPPoint *p, double x, double y) {
    int in = 0;
    for (int i = 0, j = GP_OUTLINE_POINTS - 1; i < GP_OUTLINE_POINTS; j = i++)
        if ((p[i].y > y) != (p[j].y > y) && x < (p[j].x - p[i].x) * (y - p[i].y) / (p[j].y - p[i].y) + p[i].x) in = !in;
    return in;
}

static void test(const Phone *ph) {
    const GPSetup *s = &ph->s;
    GPPoint out[GP_OUTLINE_POINTS], grid[(GP_ROWS + 1) * (GP_COLS + 1)];
    int finite = 1, ordered = 1, shrinking = 1, even = 1, covered = 1;
    double lastBottom = 1e9, lastX = 0, lastY = 0, jump = 0;
    for (int i = 0; i <= 600; i++) {
        GPShape k = GPShapeAt(s, i / 600.0);
        GPOutline(s, &k, out);
        GPGrid(&k, grid);
        for (int p = 0; p < GP_OUTLINE_POINTS; p++) finite &= isfinite(out[p].x) && isfinite(out[p].y);
        for (int p = 0; p < GP_OUTLINE_POINTS / 2; p++) {
            ordered &= out[p].x >= out[GP_OUTLINE_POINTS - 1 - p].x - 1e-6;
            if (p) ordered &= out[p].y >= out[p - 1].y - 1e-6;
        }
        for (int p = 0; p < (GP_ROWS + 1) * (GP_COLS + 1); p++) finite &= isfinite(grid[p].x) && isfinite(grid[p].y);
        shrinking &= k.bottom <= lastBottom + 1e-6;
        lastBottom = k.bottom;
        even &= k.neck > 0 && k.body > 0 && k.bottom > k.top;
        // Below the flare, the picture has to reach the outline, or gaps would show.
        double below = s->island.y + s->island.h + fmax(s->island.h * 0.75, 8);
        for (int p = 0; p < GP_OUTLINE_POINTS / 2; p++) {
            double c, h;
            GPSpan(&k, out[p].y, &c, &h);
            if (out[p].y > below) covered &= out[p].x <= c + h + 1e-6;
        }
        if (i) jump = fmax(jump, hypot(out[60].x - lastX, out[60].y - lastY));
        lastX = out[60].x; lastY = out[60].y;
    }
    check(finite, ph->name, "every point is a number");
    check(ordered, ph->name, "the outline never crosses itself");
    check(shrinking, ph->name, "the bottom only moves up");
    check(even, ph->name, "never turns inside out");
    check(covered, ph->name, "the picture fills the shape");
    double trip = hypot(s->card.x + s->card.w - s->island.x, s->card.y + s->card.h - s->island.y);
    check(jump < trip / 100, ph->name, "no sudden jumps"); // even speed would be a 600th of the trip

    // In the hand: stuck to the island wherever the finger takes the card.
    int stuck = 1;
    for (int lift = 0; lift <= 400; lift += 5) {
        GPSetup moved = *s;
        moved.card.y -= lift;
        GPShape k = GPShapeAt(&moved, GP_HELD);
        GPOutline(&moved, &k, out);
        stuck &= k.attach == 1 && k.top < s->island.y + s->island.h && k.neck < s->island.w / 2 && k.bottom > k.top;
        for (int p = 0; p < GP_OUTLINE_POINTS; p++) stuck &= isfinite(out[p].x) && isfinite(out[p].y);
    }
    check(stuck, ph->name, "stays connected while dragged");

    GPShape a = GPShapeAt(s, 0), z = GPShapeAt(s, 1);
    GPOutline(s, &a, out);
    GPGrid(&a, grid);
    GPPoint last = grid[(GP_ROWS + 1) * (GP_COLS + 1) - 1];
    check(fabs(grid[0].x - s->card.x) < 0.01 && fabs(grid[0].y - s->card.y) < 0.01 &&
          fabs(last.x - s->card.x - s->card.w) < 0.01 && fabs(last.y - s->card.y - s->card.h) < 0.01, ph->name, "starts exactly on the card");
    GPOutline(s, &z, out);
    int hidden = 1;
    for (int p = 0; p < GP_OUTLINE_POINTS; p++)
        hidden &= out[p].x > s->island.x && out[p].x < s->island.x + s->island.w && out[p].y < s->island.y + s->island.h;
    check(hidden, ph->name, "ends hidden behind the island");
}

static const char *const kNames[GP_EFFECTS] = {"Liquid", "Vortex", "Noodles", "Pixels", "Ink", "Fold", "Burn", "Shatter", "Genie", "Glitch", "Smoke"};

// How far a piece is from turning inside out: 1 = square corners, 0 = flat, less = inside out, which iOS draws all over the screen.
static double openness(const GPPieces *p, const unsigned int *f) {
    double low = 1, high = -1;
    for (int i = 0; i < 4; i++) {
        GPPoint a = p->vertices[f[i]].to, b = p->vertices[f[(i + 1) % 4]].to, c = p->vertices[f[(i + 2) % 4]].to;
        double size = hypot(b.x - a.x, b.y - a.y) * hypot(c.x - b.x, c.y - b.y);
        double turn = size > 1e-9 ? ((b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)) / size : 0;
        low = fmin(low, turn);
        high = fmax(high, turn);
    }
    return fmax(low, -high);
}

static void testEffect(const Phone *ph, GPEffect effect) {
    static GPPieces p;
    const GPSetup *s = &ph->s;
    const GPRect c = s->card, island = s->island;
    int finite = 1, fits = 1, cut = 1, smoothly = 1;
    double trip = hypot(c.w, c.h) + hypot(c.x + c.w / 2 - island.x - island.w / 2, c.y + c.h / 2 - island.y);
    GPDrip drips[GP_DRIPS];
    double lastBox[4] = {0}, open = 1;
    int lastCount = 0;
    int loose = effect == GPPixels || (effect >= GPBurn && effect != GPGenie); // small pieces come and go
    for (int i = 0; i <= 600; i++) {
        GPPiecesAt(effect, s, i / 600.0, &p);
        fits &= p.vertexCount <= GP_MOST_VERTICES && p.faceCount <= GP_MOST_FACES;
        for (int k = 0; k < p.faceCount; k++) for (int q = 0; q < 4; q++) fits &= p.faces[k][q] < (unsigned int)p.vertexCount;
        for (int k = 0; k < p.faceCount; k++) open = fmin(open, openness(&p, p.faces[k]));
        for (int k = 0; k < p.vertexCount; k++) {
            GPVertex v = p.vertices[k];
            finite &= isfinite(v.to.x) && isfinite(v.to.y);
            int onPicture = v.from.y >= 0 && v.from.y <= 1, onStrip = (v.from.y > GP_BACK && v.from.y < GP_BACK + GP_STRIP) ||
                                                                       (v.from.y > GP_SHADE && v.from.y < GP_SHADE + GP_STRIP) ||
                                                                       (v.from.y > GP_PAINT && v.from.y < GP_PAINT + GP_STRIP);
            cut &= v.from.x >= 0 && v.from.x <= 1 && (onPicture || onStrip);
        }
        double box[4] = {1e9, 1e9, -1e9, -1e9}; // pieces come and go, but together they must move smoothly
        for (int k = 0; k < p.vertexCount; k++) {
            GPPoint to = p.vertices[k].to;
            box[0] = fmin(box[0], to.x); box[1] = fmin(box[1], to.y);
            box[2] = fmax(box[2], to.x); box[3] = fmax(box[3], to.y);
        }
        for (int k = 0; k < 4 && i && p.vertexCount && lastCount && !loose; k++) smoothly &= fabs(box[k] - lastBox[k]) < trip / 30;
        memcpy(lastBox, box, sizeof box);
        lastCount = p.vertexCount;
        int n = GPDripsAt(s, i / 600.0, drips);
        for (int k = 0; k < n; k++) finite &= isfinite(drips[k].x) && isfinite(drips[k].y) && drips[k].r > 0 && drips[k].shoulder <= drips[k].y;
    }
    char what[80];
#define CHECK(ok, text) (snprintf(what, sizeof what, "%s %s", kNames[effect], text), check(ok, ph->name, what))
    CHECK(finite, "is all numbers");
    CHECK(fits, "fits its buffers");
    CHECK(cut, "is cut from the sheet");
    CHECK(smoothly, "never jumps");
    if (effect == GPShatter || effect == GPBurn) printf("    openness %.3f\n", open);
    CHECK(open > (effect == GPVortex || effect == GPShatter ? 0.1 : effect == GPBurn ? 0.01 : -0.01), "never turns inside out"); // the others may lie flat

    GPPiecesAt(effect, s, 0, &p);
    double x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9, area = 0;
    int clear = 1;
    for (int k = 0; k < p.faceCount; k++) {
        double twice = 0;
        int shade = p.vertices[p.faces[k][0]].from.y > 1;
        for (int q = 0; q < 4; q++) {
            GPVertex a = p.vertices[p.faces[k][q]], b = p.vertices[p.faces[k][(q + 1) % 4]];
            twice += a.to.x * b.to.y - b.to.x * a.to.y;
            if (shade) clear &= a.from.x < GP_SHADE_EDGE + 1e-9;
            x0 = fmin(x0, a.to.x); x1 = fmax(x1, a.to.x); y0 = fmin(y0, a.to.y); y1 = fmax(y1, a.to.y);
        }
        if (!shade) area += fabs(twice) / 2;
    }
    CHECK(clear && fabs(x0 - c.x) < 0.01 && fabs(y0 - c.y) < 0.01 && fabs(x1 - c.x - c.w) < 0.01 && fabs(y1 - c.y - c.h) < 0.01 &&
          fabs(area - c.w * c.h) < 1, "starts exactly as the card");
    int straight = 1; // iOS bends the picture inside a piece that isn't cut out as a rectangle
    for (int k = 0; k < p.faceCount; k++) {
        const unsigned int *f = p.faces[k];
        GPPoint q[4];
        for (int i = 0; i < 4; i++) q[i] = p.vertices[f[i]].from;
        if (q[0].y > 1) continue;
        straight &= (fabs(q[0].y - q[1].y) < 1e-9 && fabs(q[1].x - q[2].x) < 1e-9 && fabs(q[2].y - q[3].y) < 1e-9 && fabs(q[3].x - q[0].x) < 1e-9) ||
                    (fabs(q[0].x - q[1].x) < 1e-9 && fabs(q[1].y - q[2].y) < 1e-9 && fabs(q[2].x - q[3].x) < 1e-9 && fabs(q[3].y - q[0].y) < 1e-9);
    }
    CHECK(straight, "shows a resting card undistorted");
    if (effect != GPShatter) { // glass may bend what is behind it
        int ragged = 1; // only a sliver at the flames may be bent
        for (int i = 0; i <= 200; i++) {
            GPPiecesAt(effect, s, i / 200.0, &p);
            for (int k = 0; k < p.faceCount; k++) {
                GPPoint a = p.vertices[p.faces[k][0]].from, b = p.vertices[p.faces[k][2]].from, d = p.vertices[p.faces[k][3]].from;
                GPPoint c = p.vertices[p.faces[k][1]].from;
                int level = (fabs(a.y - c.y) < 1e-9 && fabs(b.y - d.y) < 1e-9 && fabs(a.x - d.x) < 1e-9 && fabs(c.x - b.x) < 1e-9) ||
                            (fabs(a.x - c.x) < 1e-9 && fabs(b.x - d.x) < 1e-9 && fabs(a.y - d.y) < 1e-9 && fabs(c.y - b.y) < 1e-9);
                if (a.y <= 1 && !level) ragged &= effect == GPBurn && fmax(b.y, d.y) - a.y < 0.08;
            }
        }
        CHECK(ragged, "never bends the picture by mistake");
    }

    GPPiecesAt(effect, s, 1, &p);
    int hidden = effect != GPInk || GPDripsAt(s, 1, drips) == 0;
    for (int k = 0; k < p.vertexCount; k++) {
        GPPoint to = p.vertices[k].to;
        hidden &= to.x > island.x && to.x < island.x + island.w && to.y > island.y && to.y < island.y + island.h;
    }
    CHECK(hidden, "ends hidden behind the island");
    if (effect == GPInk) { // the card may only vanish once it is all black
        int covered = 1, n = GPDripsAt(s, 0.55, drips);
        for (int i = 0; i <= 40; i++) for (int j = 0; j <= 80; j++) {
            double x = c.x + c.w * (0.03 + 0.94 * i / 40), y = fmax(c.y, island.y + island.h) + 0.0;
            y += (c.y + c.h * 0.97 - y) * j / 80;
            int under = 0;
            for (int k = 0; k < n; k++) under |= fabs(x - drips[k].x) <= drips[k].r && y >= drips[k].shoulder && y <= drips[k].y - drips[k].r;
            for (int k = 0; k < n; k++) under |= hypot(x - drips[k].x, y - drips[k].y + drips[k].r) <= drips[k].r;
            covered &= under;
        }
        CHECK(covered, "covers the card before it vanishes");
    }
}

static const char *const kMotions[GP_MOTIONS] = {"Smooth", "Bounce", "Elastic", "Snap"};

static void testMotion(GPMotion motion) {
    static GPPieces p;
    const GPSetup phone = {{66, 140, 264, 572}, {133.5, 11.3, 126, 37.3}, 37};
    int onward = 1, exact = 1, steady = 1, sane = 1, open = 1, brief = 1;
    for (int e = 0; e < GP_EFFECTS; e++) for (int back = 0; back < 2; back++) for (int d = 0; d <= 4; d++) {
        double done = d / 4.0 * (back ? 1 : GP_HELD), seconds = GPSeconds(motion, (GPEffect)e, back, done);
        brief &= isfinite(seconds) && seconds < 1.6;
        GPPose first = GPPoseAt(motion, (GPEffect)e, back, done, 0), last = GPPoseAt(motion, (GPEffect)e, back, done, 1), was = first;
        double start = back ? 1 - done : done;
        exact &= fabs(first.t - start) < 1e-6 && fabs(first.down) + fabs(first.wide - 1) + fabs(first.tall - 1) < 1e-6;
        exact &= last.t == !back && last.down == 0 && last.wide == 1 && last.tall == 1;
        int steps = (int)(seconds * 1000) + 1; // a thousandth of a second each
        for (int i = 0; i <= steps; i++) {
            GPPose now = GPPoseAt(motion, (GPEffect)e, back, done, (double)i / steps);
            onward &= back ? now.t <= was.t + 1e-9 : now.t >= was.t - 1e-9;
            sane &= now.t >= 0 && now.t <= 1 && fabs(now.down) < 0.12 && fabs(now.wide - 1) < 0.12 && fabs(now.tall - 1) < 0.16;
            steady &= fabs(now.t - was.t) < 0.015 && fabs(now.down - was.down) < 0.003 && fabs(now.tall - was.tall) < 0.005;
            was = now;
            if (e == GPLiquid || i % 8) continue;
            GPSetup moved = phone;
            moved.card = GPPosed(phone.card, now);
            GPPiecesAt((GPEffect)e, &moved, now.t, &p);
            for (int k = 0; k < p.faceCount; k++) open &= openness(&p, p.faces[k]) > (e == GPVortex || e == GPShatter ? 0.1 : -0.01);
        }
    }
    GPSpring spring = {0, 0};
    double most = 0, rest = 0;
    for (int i = 0; i < 360; i++) { // three cards, then quiet
        if (i == 0 || i == 9 || i == 18) GPSpringKick(&spring, motion);
        GPSpringStep(&spring, motion, i < 40, 1 / 120.0);
        most = fmax(most, fabs(spring.bulge));
        rest = fabs(spring.bulge) + fabs(spring.speed);
    }
    check(onward, kMotions[motion], "only moves onward");
    check(exact, kMotions[motion], "starts and ends in place");
    check(steady, kMotions[motion], "never jumps");
    check(sane, kMotions[motion], "stays near the card's place");
    check(open, kMotions[motion], "turns no piece inside out");
    check(brief, kMotions[motion], "is over soon");
    check(most > 0.5 && most < 2.2 && rest < 0.05, kMotions[motion], "lets the island come to rest");
}

static void testOrbit(void) {
    const GPRect island = {138, 14, 126, 37.3}, cards[] = {{66, 140, 270, 587}, {-200, 140, 270, 587}, {330, 140, 270, 587}, {70, 90, 120, 200}};
    static GPPieces p;
    int inPlace = 1, steady = 1, near = 1, open = 1, turns = 1;
    for (int c = 0; c < 4; c++) for (int n = 1; n <= 8; n++) for (int k = 0; k < n; k++) {
        GPOrbit was = GPOrbitAt(cards[c], island, 402, k, n, 0);
        inPlace &= fabs(was.card.x - cards[c].x) + fabs(was.card.y - cards[c].y) + fabs(was.card.w - cards[c].w) + fabs(was.card.h - cards[c].h) < 1e-6;
        int front = 0, behind = 0;
        double end = GPPlunge(k) + 1;
        for (double s = 0; s < end; s += 1 / 1000.0) {
            GPOrbit now = GPOrbitAt(cards[c], island, 402, k, n, s);
            double x = now.card.x + now.card.w / 2, y = now.card.y + now.card.h / 2;
            steady &= hypot(x - was.card.x - was.card.w / 2, y - was.card.y - was.card.h / 2) < 6 && fabs(now.card.w - was.card.w) < 2;
            steady &= isfinite(x + y) && now.card.w > 20 && now.card.w <= cards[c].w * 1.05;
            if (s > GP_GATHER) near &= x > 0 && x < 402 && y > -60 && y < 200;
            front |= now.depth > 0.3;
            behind |= now.depth < -0.3;
            was = now;
        }
        turns &= front && behind;
    }
    for (int e = GPVortex; e < GP_EFFECTS; e++) for (int i = 0; i <= 200; i++) { // on the way in from there
        GPSetup small = {GPOrbitAt(cards[0], island, 402, i % 8, 8, 0.8 + i / 200.0).card, island, 8};
        GPPiecesAt((GPEffect)e, &small, i / 200.0, &p);
        for (int k = 0; k < p.faceCount; k++) open &= openness(&p, p.faces[k]) > -0.01;
    }
    check(inPlace, "Black hole", "starts exactly on the card");
    check(steady, "Black hole", "never jumps");
    check(near, "Black hole", "stays around the island");
    check(turns, "Black hole", "goes around it");
    check(open, "Black hole", "turns no piece inside out");
    for (int m = 0; m < GP_MOTIONS; m++) {
        GPPose a = GPSettleAt((GPMotion)m, 0), z = GPSettleAt((GPMotion)m, 1);
        check(fabs(a.t) + fabs(a.down) + fabs(a.wide - 1) + fabs(a.tall - 1) < 1e-6 && z.t == 0 && z.down == 0, kMotions[m], "settles in place");
    }
}

static void picture(double u, double v, double *rgb) { // stripes and a ring show how it bends
    int check = ((int)(u * 6) + (int)(v * 13)) & 1;
    double r = hypot(u - 0.5, (v - 0.4) * 2.16), ring = r > 0.28 && r < 0.36;
    rgb[0] = ring ? 1 : 0.95 * v + (check ? 0.05 : 0);
    rgb[1] = ring ? 0.9 : 0.35 + (check ? 0.12 : 0);
    rgb[2] = ring ? 0.3 : 1 - 0.8 * v;
}

static void draw(const Phone *ph, const char *path) {
    const int steps = 10, W = (int)ph->w / 2 + 8, H = (int)ph->h / 2;
    unsigned char *px = malloc((size_t)(W * steps * H * 3));
    memset(px, 255, (size_t)(W * steps * H * 3));
    for (int k = 0; k < steps; k++) {
        GPShape s = GPShapeAt(&ph->s, k / (steps - 1.0));
        GPPoint out[GP_OUTLINE_POINTS];
        GPOutline(&ph->s, &s, out);
        for (int j = 0; j < H; j++) for (int i = 0; i < W; i++) {
            double rgb[3] = {0}, hits = 0, x = 0, y = 0;
            for (int a = 0; a < 4; a++) {
                x = i * 2 + (a & 1) + 0.5; y = j * 2 + (a >> 1) + 0.5;
                GPRect r = ph->s.island;
                double cx = fmax(r.x + r.h / 2, fmin(r.x + r.w - r.h / 2, x));
                if (hypot(x - cx, y - r.y - r.h / 2) < r.h / 2) { hits++; continue; }
                if (!inside(out, x, y)) { rgb[0]++; rgb[1]++; rgb[2]++; hits++; continue; }
                double c, h, col[3], v = (y - s.top) / (s.bottom - s.top);
                GPSpan(&s, y, &c, &h);
                double u = (x - c + h) / (2 * h);
                picture(fmax(0, fmin(1, u)), v, col);
                double mid = s.darkBottom + (s.darkTop - s.darkBottom) * 0.25;
                double dark = v < 0.35 ? s.darkTop + (mid - s.darkTop) * v / 0.35 : mid + (s.darkBottom - mid) * (v - 0.35) / 0.65;
                for (int q = 0; q < 3; q++) rgb[q] += col[q] * (1 - dark);
                hits++;
            }
            for (int q = 0; q < 3; q++) px[(j * W * steps + k * W + i) * 3 + q] = i > W - 8 ? 128 : (unsigned char)(255 * rgb[q] / hits);
        }
    }
    FILE *f = fopen(path, "wb");
    fprintf(f, "P6\n%d %d\n255\n", W * steps, H);
    fwrite(px, 3, (size_t)(W * steps * H), f);
    fclose(f);
    free(px);
}

int main(int argc, char **argv) {
    const Phone phones[] = {
        {"island, middle card", 393, 852, {{66, 140, 264, 572}, {133.5, 11.3, 126, 37.3}, 37}},
        {"island, card to the side", 402, 874, {{-120, 130, 270, 587}, {138, 14, 126, 37.3}, 40}},
        {"island, dragged up high", 402, 874, {{66, -260, 270, 587}, {138, 14, 126, 37.3}, 40}},
        {"notch", 375, 812, {{55, 130, 258, 559}, {107.5, -18, 160, 48}, 26}},
        {"home button", 375, 667, {{55, 90, 258, 459}, {127.5, 8, 120, 32}, 8}},
        {"iPad, landscape card", 1194, 834, {{100, 300, 420, 293}, {537, 8, 120, 32}, 14}},
        {"small grid card", 1024, 768, {{800, 500, 90, 120}, {452, 8, 120, 32}, 8}},
    };
    for (size_t i = 0; i < sizeof phones / sizeof *phones; i++) {
        test(&phones[i]);
        for (int e = GPLiquid + 1; e < GP_EFFECTS; e++) testEffect(&phones[i], (GPEffect)e);
    }
    for (int m = 0; m < GP_MOTIONS; m++) testMotion((GPMotion)m);
    testOrbit();
    if (argc > 1) draw(&phones[argc > 2 ? atoi(argv[2]) : 0], argv[1]);
    return failed;
}

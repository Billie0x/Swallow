// Checks the liquid shape on several phones. With an argument, also draws the steps into a PPM file.
#include "../../src/GPShape.h"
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
    for (size_t i = 0; i < sizeof phones / sizeof *phones; i++) test(&phones[i]);
    if (argc > 1) draw(&phones[argc > 2 ? atoi(argv[2]) : 0], argv[1]);
    return failed;
}

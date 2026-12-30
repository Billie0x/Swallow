// The animations other than Liquid: a card cut into pieces that move on their own. Plain C, so it can be tested off the phone.
#ifndef GPEFFECT_H
#define GPEFFECT_H

#include "GPShape.h"

// Saved in the settings as these numbers, so only add to the end.
typedef enum { GPLiquid, GPVortex, GPNoodles, GPPixels, GPInk, GPFold, GPBurn, GPShatter, GPGenie, GPGlitch, GPSmoke, GP_EFFECTS } GPEffect;

// The pieces are cut from a sheet: the card's picture (y from 0 to 1), and below it one strip in the color
// of the card's back, one that goes from clear to black, for shadows, and one of colors side by side.
#define GP_SHEET 1.14 // the sheet's height, in cards
#define GP_BACK 1.02  // where each strip starts
#define GP_SHADE 1.06
#define GP_PAINT 1.1
#define GP_STRIP 0.03 // and how high it is
#define GP_SHADE_EDGE 0.02 // the black strip is clear up to here, and black from as far before its end

// The colors: the first four are soft round spots, the others are even.
typedef enum { GPEmber, GPSpark, GPHaze, GPSoot, GPRed, GPCyan, GPGlint, GPFlame, GP_PAINTS } GPPaint;

typedef struct { GPPoint from, to; } GPVertex; // from: on the sheet, 1 = the card's size; to: on the screen
#define GP_MOST_VERTICES 1800
#define GP_MOST_FACES 500
typedef struct {
    int vertexCount, faceCount;
    GPVertex vertices[GP_MOST_VERTICES];
    unsigned int faces[GP_MOST_FACES][4]; // around each piece's edge; later ones are on top
} GPPieces;

// Ink running down from the island: from `root` to a round end of radius r at (x, y).
#define GP_DRIPS 7
typedef struct { double root, rootHalf, top, shoulder, x, y, r; } GPDrip;

// Everything but Liquid. t: 0 = a resting card, 1 = swallowed.
void GPPiecesAt(GPEffect effect, const GPSetup *setup, double t, GPPieces *pieces);
int GPDripsAt(const GPSetup *setup, double t, GPDrip *drips); // for Ink; returns how many

double GPDuration(GPEffect effect); // seconds to swallow one card
double GPArrival(GPEffect effect);  // t when the island feels it

#endif

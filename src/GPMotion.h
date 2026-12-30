// How a card gets into the island and back, whatever the animation: when it is how far, and how it dips, stretches
// and bounces meanwhile. Plain C, so it can be tested off the phone.
#ifndef GPMOTION_H
#define GPMOTION_H

#include "GPEffect.h"

// Saved in the settings as these numbers, so only add to the end.
typedef enum { GPSmooth, GPBounce, GPElastic, GPSnap, GP_MOTIONS } GPMotion;

typedef struct {
    double t;          // for the animation: 0 = a resting card, 1 = swallowed
    double down;       // how far the card is below its place, in card heights
    double wide, tall; // its size, 1 = as it is
} GPPose;

// `done` is the part of the way it has already gone, in the hand. `back` is out of the island again.
double GPSeconds(GPMotion motion, GPEffect effect, int back, double done);
GPPose GPPoseAt(GPMotion motion, GPEffect effect, int back, double done, double p); // p: 0 to 1 over those seconds
GPRect GPPosed(GPRect card, GPPose pose);

// The island: a spring, 0 = at rest, 1 = mouth full.
typedef struct { double bulge, speed; } GPSpring;
void GPSpringStep(GPSpring *spring, GPMotion motion, double goal, double seconds);
void GPSpringKick(GPSpring *spring, GPMotion motion); // a card arrives

#endif

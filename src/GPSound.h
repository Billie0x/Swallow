#import <Foundation/Foundation.h>

// The first ones belong to the animations, by GPEffect.
enum { GP_BURP = 11, GP_POP, GP_SOUNDS };

// If sounds are on. Silent mode mutes them.
void GPPlay(int sound);

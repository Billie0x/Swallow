#include "GPMotion.h"
#include <math.h>

static double unit(double v) { return v < 0 ? 0 : v > 1 ? 1 : v; }
static double ease(double t) { t = unit(t); return t * t * (3 - 2 * t); }

// Going in: a moment to wind up, then the way itself, as a share of the animation's own time.
static const double kWindUp[GP_MOTIONS] = {0, 0.17, 0.22, 0};
static const double kGo[GP_MOTIONS] = {1, 0.95, 0.85, 1.25};
// Coming back: the way, then a moment to settle.
static const double kReturn[GP_MOTIONS] = {1.3, 1, 1, 0.8};
static const double kSettle[GP_MOTIONS] = {0, 0.55, 0.65, 0.2};
static const double kReach = 0.2; // Elastic is this far when it lets go

double GPSeconds(GPMotion motion, GPEffect effect, int back, double done) {
    double way = GPDuration(effect) * (1 - unit(done));
    return back ? way * kReturn[motion] + kSettle[motion] : way * kGo[motion] + kWindUp[motion];
}

static GPPose going(GPMotion motion, double done, double x, double q) { // x: winding up, q: on the way
    GPPose pose = {q, 0, 1, 1};
    double wound = ease(x) * (1 - ease(q / 0.4)) * (1 - 0.4 * unit(done / GP_HELD)); // less of it from the hand
    switch (motion) {
        case GPBounce: // crouches, then jumps
            pose.t = pow(q, 1.5);
            pose.down = 0.07 * wound;
            pose.wide = 1 + 0.04 * wound;
            pose.tall = 1 - 0.07 * wound;
            break;
        case GPElastic: // a rubber band, pulled and let go
            pose.t = kReach * ease(x) + (1 - kReach) * pow(q, 1.8);
            pose.down = 0.03 * wound;
            pose.wide = 1 - 0.06 * wound;
            pose.tall = 1 + 0.1 * wound;
            break;
        case GPSnap: pose.t = q * q * q; break;
        default: break;
    }
    pose.t = done + (1 - done) * pose.t;
    return pose;
}

static GPPose returning(GPMotion motion, double done, double q, double s) { // q: on the way, s: settling
    GPPose pose = {(1 - q) * (1 - q * 0.35), 0, 1, 1}; // slower as it lands
    double left = pow(1 - s, 1.5) * unit((1 - done) / 0.3); // a short way gives a small bounce
    switch (motion) {
        case GPBounce:
            pose.t = 1 - q;
            pose.down = 0.13 * sin(3 * M_PI * s) * left;
            pose.wide = 1 + 0.5 * pose.down;
            pose.tall = 1 - 0.7 * pose.down;
            break;
        case GPElastic:
            pose.t = 1 - q;
            pose.down = 0.04 * sin(5 * M_PI * s) * left;
            pose.tall = 1 + 0.16 * sin(5 * M_PI * s) * left;
            pose.wide = 1 - 0.1 * sin(5 * M_PI * s) * left;
            break;
        case GPSnap:
            pose.t = pow(1 - q, 1.5);
            pose.down = 0.04 * sin(2 * M_PI * s) * left;
            break;
        default: break;
    }
    pose.t *= 1 - done;
    return pose;
}

GPPose GPPoseAt(GPMotion motion, GPEffect effect, int back, double done, double p) {
    done = unit(done);
    double way = GPDuration(effect) * (1 - done) * (back ? kReturn : kGo)[motion], extra = (back ? kSettle : kWindUp)[motion];
    double now = unit(p) * (way + extra);
    if (p >= 1) return (GPPose){back ? 0 : 1, 0, 1, 1};
    if (back) return returning(motion, done, way > 0 ? unit(now / way) : 1, extra > 0 ? unit((now - way) / extra) : 0);
    return going(motion, done, extra > 0 ? unit(now / extra) : 1, way > 0 ? unit((now - extra) / way) : 1);
}

double GPSettle(GPMotion motion) { return kSettle[motion]; }
GPPose GPSettleAt(GPMotion motion, double s) {
    if (s >= 1) return (GPPose){0, 0, 1, 1};
    return returning(motion, 0, 1, unit(s));
}

double GPPlunge(int place) { return GP_GATHER + 0.12 + place * 0.17; }

GPOrbit GPOrbitAt(GPRect card, GPRect island, double width, int place, int count, double seconds) {
    double s = fmax(seconds, 0), on = ease(s / GP_GATHER);
    double radius = fmin(width * 0.33, 170) * (1 - 0.25 * ease((s - GP_GATHER) / 1.6)), small = fmin(width * 0.15, 70) / card.w;
    double angle = M_PI_2 + 2 * M_PI * place / (count > 0 ? count : 1) + 6 * s * s / (s + 0.5);
    double depth = sin(angle) * on, size = (1 + (fmin(small, 1) - 1) * on) * (1 + 0.22 * depth);
    double x = card.x + card.w / 2, y = card.y + card.h / 2;
    x += (island.x + island.w / 2 + cos(angle) * radius - x) * on;
    y += (island.y + island.h / 2 + 24 + sin(angle) * radius * 0.5 - y) * on; // seen from the side
    return (GPOrbit){{x - card.w * size / 2, y - card.h * size / 2, card.w * size, card.h * size}, depth};
}

GPRect GPPosed(GPRect card, GPPose pose) {
    double w = card.w * pose.wide, h = card.h * pose.tall;
    return (GPRect){card.x + (card.w - w) / 2, card.y + (card.h - h) / 2 + pose.down * card.h, w, h};
}

void GPSpringStep(GPSpring *spring, GPMotion motion, double goal, double seconds) {
    static const double drag[GP_MOTIONS] = {30, 15, 10, 24};
    for (double left = seconds; left > 0; left -= 1 / 240.0) { // small steps keep it steady at any frame rate
        double dt = fmin(left, 1 / 240.0);
        spring->speed += (700 * (goal - spring->bulge) - drag[motion] * spring->speed) * dt;
        spring->bulge += spring->speed * dt;
    }
}

void GPSpringKick(GPSpring *spring, GPMotion motion) {
    static const double kick[GP_MOTIONS] = {0, 6, 8, 22};
    spring->speed = fmin(spring->speed + kick[motion], 32); // many cards at once don't add up
}

/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectMath.h — not public: the vector arithmetic the effects and the
 * floor need (docs/specs/jka/effects.md, sections a and e), on float[3].
 */

#import <Foundation/Foundation.h>
#include <math.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    float x, y, z;
} UDFxVec;

static inline UDFxVec UDFxV(float x, float y, float z) { return (UDFxVec){ x, y, z }; }
static inline UDFxVec UDFxVecOf(const float *v) { return (UDFxVec){ v[0], v[1], v[2] }; }
static inline void UDFxVecStore(UDFxVec v, float *out) { out[0] = v.x; out[1] = v.y; out[2] = v.z; }
static inline UDFxVec UDFxAdd(UDFxVec a, UDFxVec b) { return UDFxV(a.x + b.x, a.y + b.y, a.z + b.z); }
static inline UDFxVec UDFxSub(UDFxVec a, UDFxVec b) { return UDFxV(a.x - b.x, a.y - b.y, a.z - b.z); }
static inline UDFxVec UDFxScale(UDFxVec a, float s) { return UDFxV(a.x * s, a.y * s, a.z * s); }
/// a + s·b
static inline UDFxVec UDFxMA(UDFxVec a, float s, UDFxVec b) { return UDFxV(a.x + s * b.x, a.y + s * b.y, a.z + s * b.z); }
static inline float UDFxDot(UDFxVec a, UDFxVec b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static inline UDFxVec UDFxCross(UDFxVec a, UDFxVec b) {
    return UDFxV(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
}
static inline float UDFxLengthSquared(UDFxVec a) { return UDFxDot(a, a); }
static inline float UDFxLength(UDFxVec a) { return sqrtf(UDFxDot(a, a)); }
/// a / |a|; the zero vector stays zero.
static inline UDFxVec UDFxNorm(UDFxVec a) {
    float length = UDFxLength(a);
    return length > 0 ? UDFxScale(a, 1.0f / length) : a;
}
static inline float UDFxRadians(float degrees) { return degrees * (float)M_PI / 180.0f; }

/// The world axis on which |v| has the smallest component (the first of
/// equals; components of 1 or more never win), made perpendicular to @a v
/// (a unit vector) and normalised.
static inline UDFxVec UDFxPerpendicular(UDFxVec v) {
    float components[3] = { fabsf(v.x), fabsf(v.y), fabsf(v.z) };
    int axis = 0;
    float least = 1.0f;
    for (int i = 0; i < 3; i++) {
        if (components[i] < least) {
            least = components[i];
            axis = i;
        }
    }
    UDFxVec w = UDFxV(axis == 0, axis == 1, axis == 2);
    return UDFxNorm(UDFxMA(w, -UDFxDot(w, v), v));
}

/// @a p turned about the unit axis @a a by @a degrees, right-handed.
static inline UDFxVec UDFxRotate(UDFxVec p, UDFxVec a, float degrees) {
    float r = UDFxRadians(degrees), c = cosf(r), s = sinf(r);
    UDFxVec out = UDFxScale(p, c);
    out = UDFxMA(out, s, UDFxCross(a, p));
    return UDFxMA(out, UDFxDot(a, p) * (1 - c), a);
}

/// Right and up of a forward alone: right from (f.z, −f.x, f.y) made
/// perpendicular to it, up = right × forward.
static inline void UDFxAxesOfForward(UDFxVec f, UDFxVec *right, UDFxVec *up) {
    UDFxVec p = UDFxV(f.z, -f.x, f.y);
    *right = UDFxNorm(UDFxMA(p, -UDFxDot(p, f), f));
    *up = UDFxCross(*right, f);
}

/// Forward, left and up of pitch, yaw and roll (degrees).
static inline void UDFxAxesOfAngles(const float *angles, UDFxVec *forward, UDFxVec *left, UDFxVec *up) {
    float p = UDFxRadians(angles[0]), y = UDFxRadians(angles[1]), r = UDFxRadians(angles[2]);
    float sp = sinf(p), cp = cosf(p), sy = sinf(y), cy = cosf(y), sr = sinf(r), cr = cosf(r);
    *forward = UDFxV(cp * cy, cp * sy, -sp);
    *left = UDFxV(sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, sr * cp);
    *up = UDFxV(cr * sp * cy + sr * sy, cr * sp * sy - sr * cy, cr * cp);
}

/// Pitch, yaw and roll (degrees) of a direction.
static inline void UDFxAnglesOfVector(UDFxVec v, float *angles) {
    float yaw, pitch;
    if (v.x == 0 && v.y == 0) {
        yaw = 0;
        pitch = v.z > 0 ? -90 : -270;
    } else {
        yaw = atan2f(v.y, v.x) * 180.0f / (float)M_PI;
        if (yaw < 0) yaw += 360;
        float up = atan2f(v.z, sqrtf(v.x * v.x + v.y * v.y)) * 180.0f / (float)M_PI;
        if (up < 0) up += 360;
        pitch = -up;
    }
    angles[0] = pitch;
    angles[1] = yaw;
    angles[2] = 0;
}

NS_ASSUME_NONNULL_END

/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDQMath.h — the vector functions of idTech 3's q_math.c that Jedi
 * Academy's renderer and effects system use (OpenJK's shared/qcommon),
 * ported as they are: the renderer's generated surfaces (UDShaderRenderer's
 * scene) and the effects (UDEffects) share them.
 */

#ifndef UDQMATH_H
#define UDQMATH_H

#include <math.h>
#include <string.h>

#define UDQ_PITCH   0
#define UDQ_YAW     1
#define UDQ_ROLL    2

#define UDQ_PI      3.14159265358979323846f
#define UDQ_DEG2RAD( a ) ( ( ( a ) * UDQ_PI ) / 180.0F )

static inline float UDQDotProduct( const float a[3], const float b[3] ) {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

static inline void UDQVectorSet( float v[3], float x, float y, float z ) {
    v[0] = x; v[1] = y; v[2] = z;
}

static inline void UDQVectorClear( float v[3] ) {
    v[0] = v[1] = v[2] = 0;
}

static inline void UDQVectorCopy( const float a[3], float b[3] ) {
    b[0] = a[0]; b[1] = a[1]; b[2] = a[2];
}

static inline void UDQVectorAdd( const float a[3], const float b[3], float c[3] ) {
    c[0] = a[0] + b[0]; c[1] = a[1] + b[1]; c[2] = a[2] + b[2];
}

static inline void UDQVectorSubtract( const float a[3], const float b[3], float c[3] ) {
    c[0] = a[0] - b[0]; c[1] = a[1] - b[1]; c[2] = a[2] - b[2];
}

static inline void UDQVectorScale( const float v[3], float s, float o[3] ) {
    o[0] = v[0] * s; o[1] = v[1] * s; o[2] = v[2] * s;
}

static inline void UDQVectorMA( const float v[3], float s, const float b[3], float o[3] ) {
    o[0] = v[0] + b[0] * s; o[1] = v[1] + b[1] * s; o[2] = v[2] + b[2] * s;
}

static inline int UDQVectorCompare( const float a[3], const float b[3] ) {
    return a[0] == b[0] && a[1] == b[1] && a[2] == b[2];
}

static inline float UDQVectorLengthSquared( const float v[3] ) {
    return v[0] * v[0] + v[1] * v[1] + v[2] * v[2];
}

static inline float UDQVectorLength( const float v[3] ) {
    return sqrtf( UDQVectorLengthSquared( v ) );
}

static inline float UDQDistanceSquared( const float a[3], const float b[3] ) {
    float d[3];
    UDQVectorSubtract( a, b, d );
    return UDQVectorLengthSquared( d );
}

static inline void UDQCrossProduct( const float v1[3], const float v2[3], float cross[3] ) {
    cross[0] = v1[1] * v2[2] - v1[2] * v2[1];
    cross[1] = v1[2] * v2[0] - v1[0] * v2[2];
    cross[2] = v1[0] * v2[1] - v1[1] * v2[0];
}

static inline float UDQVectorNormalize( float vec[3] ) {
    float length, ilength;
    length = vec[0]*vec[0] + vec[1]*vec[1] + vec[2]*vec[2];
    length = sqrtf( length );
    if ( length ) {
        ilength = 1/length;
        vec[0] *= ilength;
        vec[1] *= ilength;
        vec[2] *= ilength;
    }
    return length;
}

static inline float UDQVectorNormalize2( const float vec[3], float vecOut[3] ) {
    float length, ilength;
    length = vec[0]*vec[0] + vec[1]*vec[1] + vec[2]*vec[2];
    length = sqrtf( length );
    if ( length ) {
        ilength = 1/length;
        vecOut[0] = vec[0]*ilength;
        vecOut[1] = vec[1]*ilength;
        vecOut[2] = vec[2]*ilength;
    } else {
        UDQVectorClear( vecOut );
    }
    return length;
}

static inline void UDQVectorRotate( const float in[3], const float matrix[3][3], float out[3] ) {
    out[0] = UDQDotProduct( in, matrix[0] );
    out[1] = UDQDotProduct( in, matrix[1] );
    out[2] = UDQDotProduct( in, matrix[2] );
}

static inline void UDQRotatePointAroundVector( float dst[3], const float dir[3], const float point[3], float degrees ) {
    float m[3][3];
    float c, s, t;

    degrees = -UDQ_DEG2RAD( degrees );
    s = sinf( degrees );
    c = cosf( degrees );
    t = 1 - c;

    m[0][0] = t*dir[0]*dir[0] + c;
    m[0][1] = t*dir[0]*dir[1] + s*dir[2];
    m[0][2] = t*dir[0]*dir[2] - s*dir[1];

    m[1][0] = t*dir[0]*dir[1] - s*dir[2];
    m[1][1] = t*dir[1]*dir[1] + c;
    m[1][2] = t*dir[1]*dir[2] + s*dir[0];

    m[2][0] = t*dir[0]*dir[2] + s*dir[1];
    m[2][1] = t*dir[1]*dir[2] - s*dir[0];
    m[2][2] = t*dir[2]*dir[2] + c;
    UDQVectorRotate( point, (const float (*)[3])m, dst );
}

static inline void UDQProjectPointOnPlane( float dst[3], const float p[3], const float normal[3] ) {
    float d;
    float n[3];
    float inv_denom;

    inv_denom = UDQDotProduct( normal, normal );
    inv_denom = 1.0f / inv_denom;

    d = UDQDotProduct( normal, p ) * inv_denom;

    n[0] = normal[0] * inv_denom;
    n[1] = normal[1] * inv_denom;
    n[2] = normal[2] * inv_denom;

    dst[0] = p[0] - d * n[0];
    dst[1] = p[1] - d * n[1];
    dst[2] = p[2] - d * n[2];
}

static inline void UDQPerpendicularVector( float dst[3], const float src[3] ) {
    int pos;
    int i;
    float minelem = 1.0F;
    float tempvec[3];

    // find the smallest magnitude axially aligned vector
    for ( pos = 0, i = 0; i < 3; i++ ) {
        if ( fabsf( src[i] ) < minelem ) {
            pos = i;
            minelem = fabsf( src[i] );
        }
    }
    tempvec[0] = tempvec[1] = tempvec[2] = 0.0F;
    tempvec[pos] = 1.0F;

    // project the point onto the plane defined by src
    UDQProjectPointOnPlane( dst, tempvec, src );

    // normalize the result
    UDQVectorNormalize( dst );
}

static inline void UDQMakeNormalVectors( const float forward[3], float right[3], float up[3] ) {
    float d;

    // this rotate and negate guarantees a vector
    // not colinear with the original
    right[1] = -forward[0];
    right[2] = forward[1];
    right[0] = forward[2];

    d = UDQDotProduct( right, forward );
    UDQVectorMA( right, -d, forward, right );
    UDQVectorNormalize( right );
    UDQCrossProduct( right, forward, up );
}

static inline void UDQAngleVectors( const float angles[3], float *forward, float *right, float *up ) {
    float angle;
    float sr, sp, sy, cr, cp, cy;

    angle = angles[UDQ_YAW] * ( UDQ_PI*2 / 360 );
    sy = sinf( angle );
    cy = cosf( angle );
    angle = angles[UDQ_PITCH] * ( UDQ_PI*2 / 360 );
    sp = sinf( angle );
    cp = cosf( angle );
    angle = angles[UDQ_ROLL] * ( UDQ_PI*2 / 360 );
    sr = sinf( angle );
    cr = cosf( angle );

    if ( forward ) {
        forward[0] = cp*cy;
        forward[1] = cp*sy;
        forward[2] = -sp;
    }
    if ( right ) {
        right[0] = ( -1*sr*sp*cy+-1*cr*-sy );
        right[1] = ( -1*sr*sp*sy+-1*cr*cy );
        right[2] = -1*sr*cp;
    }
    if ( up ) {
        up[0] = ( cr*sp*cy+-sr*-sy );
        up[1] = ( cr*sp*sy+-sr*cy );
        up[2] = cr*cp;
    }
}

static inline void UDQAnglesToAxis( const float angles[3], float axis[3][3] ) {
    float right[3];
    static const float origin[3] = { 0, 0, 0 };

    // angle vectors returns "right" instead of "y axis"
    UDQAngleVectors( angles, axis[0], right, axis[2] );
    UDQVectorSubtract( origin, right, axis[1] );
}

static inline void UDQVectorToAngles( const float value1[3], float angles[3] ) {
    float forward;
    float yaw, pitch;

    if ( value1[1] == 0 && value1[0] == 0 ) {
        yaw = 0;
        if ( value1[2] > 0 ) {
            pitch = 90;
        } else {
            pitch = 270;
        }
    } else {
        if ( value1[0] ) {
            yaw = ( atan2f( value1[1], value1[0] ) * 180 / UDQ_PI );
        } else if ( value1[1] > 0 ) {
            yaw = 90;
        } else {
            yaw = 270;
        }
        if ( yaw < 0 ) {
            yaw += 360;
        }

        forward = sqrtf( value1[0]*value1[0] + value1[1]*value1[1] );
        pitch = ( atan2f( value1[2], forward ) * 180 / UDQ_PI );
        if ( pitch < 0 ) {
            pitch += 360;
        }
    }

    angles[UDQ_PITCH] = -pitch;
    angles[UDQ_YAW] = yaw;
    angles[UDQ_ROLL] = 0;
}

static inline void UDQMatrixMultiply( const float in1[3][3], const float in2[3][3], float out[3][3] ) {
    out[0][0] = in1[0][0] * in2[0][0] + in1[0][1] * in2[1][0] + in1[0][2] * in2[2][0];
    out[0][1] = in1[0][0] * in2[0][1] + in1[0][1] * in2[1][1] + in1[0][2] * in2[2][1];
    out[0][2] = in1[0][0] * in2[0][2] + in1[0][1] * in2[1][2] + in1[0][2] * in2[2][2];
    out[1][0] = in1[1][0] * in2[0][0] + in1[1][1] * in2[1][0] + in1[1][2] * in2[2][0];
    out[1][1] = in1[1][0] * in2[0][1] + in1[1][1] * in2[1][1] + in1[1][2] * in2[2][1];
    out[1][2] = in1[1][0] * in2[0][2] + in1[1][1] * in2[1][2] + in1[1][2] * in2[2][2];
    out[2][0] = in1[2][0] * in2[0][0] + in1[2][1] * in2[1][0] + in1[2][2] * in2[2][0];
    out[2][1] = in1[2][0] * in2[0][1] + in1[2][1] * in2[1][1] + in1[2][2] * in2[2][1];
    out[2][2] = in1[2][0] * in2[0][2] + in1[2][1] * in2[1][2] + in1[2][2] * in2[2][2];
}

/// Q_rand, Q_random, Q_crandom: the renderer's seeded random numbers.
static inline int UDQRand( int *seed ) {
    *seed = (int)( 69069u * (unsigned)*seed + 1u );
    return *seed;
}

static inline float UDQRandom( int *seed ) {
    return ( UDQRand( seed ) & 0xffff ) / (float)0x10000;
}

static inline float UDQCRandom( int *seed ) {
    return 2.0f * ( UDQRandom( seed ) - 0.5f );
}

#endif

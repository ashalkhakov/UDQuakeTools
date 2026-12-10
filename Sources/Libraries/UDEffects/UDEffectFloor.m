/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectFloor.m — a plane's CM_BoxTrace; tr_decals.cpp and tr_marks.cpp
 * (R_ChopPolyBehindPlane, R_AddMarkFragments, R_MarkFragments over the
 * floor's face, an SF_FACE of two triangles) ported.
 */

#import "UDEffectFloor.h"
#import "UDQMath.h"

#define MAX_VERTS_ON_DECAL_POLY 10
#define MAX_DECAL_POLYS         500
#define DECAL_FADE_TIME         1000
#define MAX_DECAL_FRAGMENTS     128
#define MAX_DECAL_POINTS        384
#define MAX_VERTS_ON_POLY       64
#define MARKER_OFFSET           0
#define SURFACE_CLIP_EPSILON    0.125f

#define SIDE_FRONT  0
#define SIDE_BACK   1
#define SIDE_ON     2

enum {
    DECALPOLY_TYPE_NORMAL,
    DECALPOLY_TYPE_FADE,
    DECALPOLY_TYPE_MAX
};

/// decalPoly_t
typedef struct {
    int time;
    int fadetime;
    __unsafe_unretained UDShaderParser *shader;
    float color[4];
    int numVerts;
    UDPolyVert verts[MAX_VERTS_ON_DECAL_POLY];
} UDDecalPoly;

/// markFragment_t
typedef struct {
    int firstPoint;
    int numPoints;
} UDMarkFragment;

@interface UDEffectFloor () {
    UDDecalPoly _decalPolys[DECALPOLY_TYPE_MAX][MAX_DECAL_POLYS];
    int _decalPolyHead[DECALPOLY_TYPE_MAX];
    int _decalPolyTotal[DECALPOLY_TYPE_MAX];
    int _lastMarkCount;
}
/// The decals' shaders, kept while there are decals.
@property (nonatomic, strong) NSMutableSet *shaders;
@end

@implementation UDEffectFloor

- (instancetype)initWithHeight:(float)height extent:(float)extent {
    self = [super init];
    if (self) {
        _height = height;
        _extent = extent;
        _markCount = 100;
        _lastMarkCount = -1;
        _shaders = [NSMutableSet set];
        [self clearDecals];
    }
    return self;
}

#pragma mark - CM_BoxTrace through the floor's plane

- (void)traceFrom:(const float *)start to:(const float *)end mins:(const float *)mins maxs:(const float *)maxs
         fraction:(float *)fraction endpos:(float *)endpos normal:(float *)normal
       startsolid:(BOOL *)startsolid allsolid:(BOOL *)allsolid {
    *fraction = 1;
    UDQVectorCopy( end, endpos );
    UDQVectorClear( normal );
    *startsolid = NO;
    *allsolid = NO;

    // the plane pushed out by the box's lowest point; behind it is solid
    float offset = mins ? mins[2] : 0;
    float d1 = start[2] + offset - self.height;
    float d2 = end[2] + offset - self.height;

    // the floor's square, where the trace crosses its plane
    float crossing = ( d1 != d2 ) ? d1 / ( d1 - d2 ) : 0;
    if ( crossing < 0 ) crossing = 0;
    if ( crossing > 1 ) crossing = 1;
    float x = start[0] + crossing * ( end[0] - start[0] );
    float y = start[1] + crossing * ( end[1] - start[1] );
    if ( fabsf( x ) > self.extent || fabsf( y ) > self.extent ) {
        return;
    }

    if ( d1 < 0 ) {
        // started in it
        *startsolid = YES;
        if ( d2 < 0 ) {
            *allsolid = YES;
            *fraction = 0;
            UDQVectorCopy( start, endpos );
        }
        return;
    }
    if ( d2 >= 0 ) {
        return;
    }

    // entering: stop SURFACE_CLIP_EPSILON short of it
    float enterFrac = ( d1 - SURFACE_CLIP_EPSILON ) / ( d1 - d2 );
    if ( enterFrac < 0 ) enterFrac = 0;
    *fraction = enterFrac;
    for ( int i = 0; i < 3; i++ ) {
        endpos[i] = start[i] + enterFrac * ( end[i] - start[i] );
    }
    UDQVectorSet( normal, 0, 0, 1 );
}

- (BOOL)isSolidAt:(const float *)point {
    return point[2] < self.height && fabsf( point[0] ) <= self.extent && fabsf( point[1] ) <= self.extent;
}

#pragma mark - tr_marks.cpp

/// R_ChopPolyBehindPlane
static void UDChopPolyBehindPlane( int numInPoints, float inPoints[MAX_VERTS_ON_POLY][3],
                                   int *numOutPoints, float outPoints[MAX_VERTS_ON_POLY][3],
                                   const float normal[3], float dist, float epsilon ) {
    float dists[MAX_VERTS_ON_POLY+4] = { 0 };
    int sides[MAX_VERTS_ON_POLY+4] = { 0 };
    int counts[3];
    float dot;
    int i, j;
    float *p1, *p2, *clip;
    float d;

    // don't clip if it might overflow
    if ( numInPoints >= MAX_VERTS_ON_POLY - 2 ) {
        *numOutPoints = 0;
        return;
    }

    counts[0] = counts[1] = counts[2] = 0;

    // determine sides for each point
    for ( i = 0 ; i < numInPoints ; i++ ) {
        dot = UDQDotProduct( inPoints[i], normal );
        dot -= dist;
        dists[i] = dot;
        if ( dot > epsilon ) {
            sides[i] = SIDE_FRONT;
        } else if ( dot < -epsilon ) {
            sides[i] = SIDE_BACK;
        } else {
            sides[i] = SIDE_ON;
        }
        counts[sides[i]]++;
    }
    sides[i] = sides[0];
    dists[i] = dists[0];

    *numOutPoints = 0;

    if ( !counts[0] ) {
        return;
    }
    if ( !counts[1] ) {
        *numOutPoints = numInPoints;
        memcpy( outPoints, inPoints, (size_t)numInPoints * sizeof( float[3] ) );
        return;
    }

    for ( i = 0 ; i < numInPoints ; i++ ) {
        p1 = inPoints[i];
        clip = outPoints[ *numOutPoints ];

        if ( sides[i] == SIDE_ON ) {
            UDQVectorCopy( p1, clip );
            ( *numOutPoints )++;
            continue;
        }

        if ( sides[i] == SIDE_FRONT ) {
            UDQVectorCopy( p1, clip );
            ( *numOutPoints )++;
            clip = outPoints[ *numOutPoints ];
        }

        if ( sides[i+1] == SIDE_ON || sides[i+1] == sides[i] ) {
            continue;
        }

        // generate a split point
        p2 = inPoints[ ( i+1 ) % numInPoints ];

        d = dists[i] - dists[i+1];
        if ( d == 0 ) {
            dot = 0;
        } else {
            dot = dists[i] / d;
        }

        // clip xyz
        for ( j = 0 ; j < 3 ; j++ ) {
            clip[j] = p1[j] + dot * ( p2[j] - p1[j] );
        }

        ( *numOutPoints )++;
    }
}

/// R_AddMarkFragments
static void UDAddMarkFragments( int numClipPoints, float clipPoints[2][MAX_VERTS_ON_POLY][3],
                                int numPlanes, float normals[][3], const float *dists,
                                int maxPoints, float *pointBuffer,
                                int maxFragments, UDMarkFragment *fragmentBuffer,
                                int *returnedPoints, int *returnedFragments ) {
    int pingPong, i;
    UDMarkFragment *mf;

    // chop the surface by all the bounding planes of the to be projected polygon
    pingPong = 0;

    for ( i = 0 ; i < numPlanes ; i++ ) {
        UDChopPolyBehindPlane( numClipPoints, clipPoints[pingPong],
                               &numClipPoints, clipPoints[!pingPong],
                               normals[i], dists[i], 0.5 );
        pingPong ^= 1;
        if ( numClipPoints == 0 ) {
            break;
        }
    }
    // completely clipped away?
    if ( numClipPoints == 0 ) {
        return;
    }

    // add this fragment to the returned list
    if ( numClipPoints + ( *returnedPoints ) > maxPoints ) {
        return; // not enough space for this polygon
    }

    mf = fragmentBuffer + ( *returnedFragments );
    mf->firstPoint = ( *returnedPoints );
    mf->numPoints = numClipPoints;
    memcpy( pointBuffer + ( *returnedPoints ) * 3, clipPoints[pingPong], (size_t)numClipPoints * sizeof( float[3] ) );

    ( *returnedPoints ) += numClipPoints;
    ( *returnedFragments )++;
}

/// R_MarkFragments, its one surface the floor's face.
- (int)markFragments:(int)numPoints points:(const float (*)[3])points projection:(const float *)projection
           maxPoints:(int)maxPoints pointBuffer:(float *)pointBuffer
        maxFragments:(int)maxFragments fragmentBuffer:(UDMarkFragment *)fragmentBuffer {
    int numPlanes;
    int i, j, k;
    float normals[MAX_VERTS_ON_POLY+2][3];
    float dists[MAX_VERTS_ON_POLY+2];
    float clipPoints[2][MAX_VERTS_ON_POLY][3];
    float projectionDir[3];
    float v1[3], v2[3];
    float mins[3], maxs[3];

    UDQVectorNormalize2( projection, projectionDir );

    // find all the brushes that are to be considered
    mins[0] = mins[1] = mins[2] = 99999;
    maxs[0] = maxs[1] = maxs[2] = -99999;
    for ( i = 0 ; i < numPoints ; i++ ) {
        float temp[3];
        for ( j = 0; j < 3; j++ ) {
            mins[j] = fminf( mins[j], points[i][j] ); maxs[j] = fmaxf( maxs[j], points[i][j] );
        }
        UDQVectorAdd( points[i], projection, temp );
        for ( j = 0; j < 3; j++ ) {
            mins[j] = fminf( mins[j], temp[j] ); maxs[j] = fmaxf( maxs[j], temp[j] );
        }
        // make sure we get all the leafs (also the one(s) in front of the hit surface)
        UDQVectorMA( points[i], -20, projectionDir, temp );
        for ( j = 0; j < 3; j++ ) {
            mins[j] = fminf( mins[j], temp[j] ); maxs[j] = fmaxf( maxs[j], temp[j] );
        }
    }

    if ( numPoints > MAX_VERTS_ON_POLY ) numPoints = MAX_VERTS_ON_POLY;
    // create the bounding planes for the to be projected polygon
    for ( i = 0 ; i < numPoints ; i++ ) {
        UDQVectorSubtract( points[( i+1 )%numPoints], points[i], v1 );
        UDQVectorAdd( points[i], projection, v2 );
        UDQVectorSubtract( points[i], v2, v2 );
        UDQCrossProduct( v1, v2, normals[i] );
        UDQVectorNormalize( normals[i] );
        dists[i] = UDQDotProduct( normals[i], points[i] );
    }
    // add near and far clipping planes for projection
    UDQVectorCopy( projectionDir, normals[numPoints] );
    dists[numPoints] = UDQDotProduct( normals[numPoints], points[0] ) - 32;
    UDQVectorScale( projectionDir, -1, normals[numPoints+1] );
    dists[numPoints+1] = UDQDotProduct( normals[numPoints+1], points[0] ) - 20;
    numPlanes = numPoints + 2;

    int returnedPoints = 0;
    int returnedFragments = 0;

    // R_BoxSurfaces_r: the floor, if the box reaches it
    float h = self.height, e = self.extent;
    if ( mins[2] > h || maxs[2] < h || mins[0] > e || maxs[0] < -e || mins[1] > e || maxs[1] < -e ) {
        return 0;
    }
    // check the normal of this face
    static const float up[3] = { 0, 0, 1 };
    if ( UDQDotProduct( up, projectionDir ) > -0.5 ) {
        return 0;
    }
    const float corners[4][3] = { { -e, -e, h }, { e, -e, h }, { e, e, h }, { -e, e, h } };
    static const int indexes[6] = { 0, 1, 2, 0, 2, 3 };
    for ( k = 0 ; k < 6 ; k += 3 ) {
        for ( j = 0 ; j < 3 ; j++ ) {
            UDQVectorMA( corners[indexes[k+j]], MARKER_OFFSET, up, clipPoints[0][j] );
        }
        // add the fragments of this face
        UDAddMarkFragments( 3, clipPoints, numPlanes, normals, dists, maxPoints, pointBuffer,
                            maxFragments, fragmentBuffer, &returnedPoints, &returnedFragments );
        if ( returnedFragments == maxFragments ) {
            return returnedFragments;   // not enough space for more fragments
        }
    }
    return returnedFragments;
}

#pragma mark - tr_decals.cpp

- (void)clearDecals {
    memset( _decalPolys, 0, sizeof( _decalPolys ) );
    memset( _decalPolyHead, 0, sizeof( _decalPolyHead ) );
    memset( _decalPolyTotal, 0, sizeof( _decalPolyTotal ) );
    [self.shaders removeAllObjects];
}

- (int)decalCount {
    return _decalPolyTotal[DECALPOLY_TYPE_NORMAL] + _decalPolyTotal[DECALPOLY_TYPE_FADE];
}

/// RE_FreeDecal
- (void)freeDecal:(int)type index:(int)index {
    if ( !_decalPolys[type][index].time )
        return;

    if ( type == DECALPOLY_TYPE_NORMAL ) {
        UDDecalPoly *fade;

        fade = [self allocDecal:DECALPOLY_TYPE_FADE];

        memcpy( fade, &_decalPolys[type][index], sizeof( UDDecalPoly ) );

        fade->time = self.time;
        fade->fadetime = self.time + DECAL_FADE_TIME;
    }

    _decalPolys[type][index].time = 0;

    _decalPolyTotal[type]--;
}

/// RE_AllocDecal: will allways succeed, even if it requires freeing an old active mark
- (UDDecalPoly *)allocDecal:(int)type {
    UDDecalPoly *le;
    int markcount = self.markCount;
    if ( markcount > MAX_DECAL_POLYS ) markcount = MAX_DECAL_POLYS;

    // See if the cvar changed
    if ( _decalPolyTotal[type] > markcount )
        [self clearDecals];

    le = &_decalPolys[type][_decalPolyHead[type]];

    // If it has no time its the first occasion its been used
    if ( le->time ) {
        if ( le->time != self.time ) {
            int i = _decalPolyHead[type];

            // since we are killing one that existed before, make sure we
            // kill all the other marks that belong to the group
            do {
                i++;
                if ( i >= markcount )
                    i = 0;

                // Break out on the first one thats not part of the group
                if ( _decalPolys[type][i].time != le->time )
                    break;

                [self freeDecal:type index:i];
            } while ( i != _decalPolyHead[type] );

            [self freeDecal:type index:_decalPolyHead[type]];
        } else
            [self freeDecal:type index:_decalPolyHead[type]];
    }

    memset( le, 0, sizeof( UDDecalPoly ) );
    le->time = self.time;

    _decalPolyTotal[type]++;

    // Move on to the next decal poly and wrap around if need be
    _decalPolyHead[type]++;
    if ( _decalPolyHead[type] >= markcount )
        _decalPolyHead[type] = 0;

    return le;
}

- (void)addDecal:(UDShaderParser *)decalShader origin:(const float *)origin dir:(const float *)dir
     orientation:(float)orientation red:(float)red green:(float)green blue:(float)blue alpha:(float)alpha
       alphaFade:(BOOL)alphaFade radius:(float)radius temporary:(BOOL)temporary {
    float axis[3][3];
    float texCoordScale;
    float originalPoints[4][3];
    unsigned char colors[4];
    int i, j;
    int numFragments;
    UDMarkFragment markFragments[MAX_DECAL_FRAGMENTS], *mf;
    float markPoints[MAX_DECAL_POINTS][3];
    float projection[3];

    if ( self.markCount <= 0 && !temporary )
        return;

    if ( radius <= 0 ) {
        // Com_Error( ERR_FATAL, "RE_AddDecalToScene:  called with <= 0 radius" ): not here
        return;
    }

    // create the texture axis
    UDQVectorNormalize2( dir, axis[0] );
    UDQPerpendicularVector( axis[1], axis[0] );
    UDQRotatePointAroundVector( axis[2], axis[0], axis[1], orientation );
    UDQCrossProduct( axis[0], axis[2], axis[1] );

    texCoordScale = 0.5f * 1.0f / radius;

    // create the full polygon
    for ( i = 0 ; i < 3 ; i++ ) {
        originalPoints[0][i] = origin[i] - radius * axis[1][i] - radius * axis[2][i];
        originalPoints[1][i] = origin[i] + radius * axis[1][i] - radius * axis[2][i];
        originalPoints[2][i] = origin[i] + radius * axis[1][i] + radius * axis[2][i];
        originalPoints[3][i] = origin[i] - radius * axis[1][i] + radius * axis[2][i];
    }

    // get the fragments
    UDQVectorScale( dir, -20, projection );
    numFragments = [self markFragments:4 points:(const float (*)[3])originalPoints projection:projection
                             maxPoints:MAX_DECAL_POINTS pointBuffer:markPoints[0]
                          maxFragments:MAX_DECAL_FRAGMENTS fragmentBuffer:markFragments];

    colors[0] = (unsigned char)( red * 255 );
    colors[1] = (unsigned char)( green * 255 );
    colors[2] = (unsigned char)( blue * 255 );
    colors[3] = (unsigned char)( alpha * 255 );

    for ( i = 0, mf = markFragments ; i < numFragments ; i++, mf++ ) {
        UDPolyVert *v;
        UDPolyVert verts[MAX_VERTS_ON_DECAL_POLY];
        UDDecalPoly *decal;

        // we have an upper limit on the complexity of polygons
        // that we store persistantly
        if ( mf->numPoints > MAX_VERTS_ON_DECAL_POLY )
            mf->numPoints = MAX_VERTS_ON_DECAL_POLY;

        for ( j = 0, v = verts ; j < mf->numPoints ; j++, v++ ) {
            float delta[3];

            UDQVectorCopy( markPoints[mf->firstPoint + j], v->xyz );

            UDQVectorSubtract( v->xyz, origin, delta );
            v->st[0] = 0.5f + UDQDotProduct( delta, axis[1] ) * texCoordScale;
            v->st[1] = 0.5f + UDQDotProduct( delta, axis[2] ) * texCoordScale;

            for ( int k = 0; k < 4; k++ )
                v->modulate[k] = colors[k];
        }

        // if it is a temporary (shadow) mark, add it immediately and forget about it
        if ( temporary ) {
            // (a temporary mark is drawn only in the frame it is made: not kept here)
            continue;
        }

        // otherwise save it persistantly
        decal = [self allocDecal:DECALPOLY_TYPE_NORMAL];
        decal->time = self.time;
        if ( decalShader ) [self.shaders addObject:decalShader];
        decal->shader = decalShader;
        decal->numVerts = mf->numPoints;
        decal->color[0] = red;
        decal->color[1] = green;
        decal->color[2] = blue;
        decal->color[3] = alpha;
        memcpy( decal->verts, verts, (size_t)mf->numPoints * sizeof( verts[0] ) );
    }
}

- (void)addDecalsTo:(id<UDEffectScene>)scene {
    int decalPoly;
    int type;
    int markcount = self.markCount;
    if ( markcount > MAX_DECAL_POLYS ) markcount = MAX_DECAL_POLYS;

    if ( markcount != _lastMarkCount ) {
        if ( _lastMarkCount != -1 )
            [self clearDecals];

        _lastMarkCount = markcount;
    }

    if ( markcount <= 0 )
        return;

    for ( type = DECALPOLY_TYPE_NORMAL; type < DECALPOLY_TYPE_MAX; type++ ) {
        decalPoly = _decalPolyHead[type];

        do {
            UDDecalPoly *p = &_decalPolys[type][decalPoly];

            if ( p->time ) {
                if ( p->fadetime ) {
                    int t;

                    // fade all marks out with time
                    t = self.time - p->time;
                    if ( t < DECAL_FADE_TIME ) {
                        float fade;
                        int j;

                        fade = 255.0f * ( 1.0f - ( (float)t / DECAL_FADE_TIME ) );

                        for ( j = 0 ; j < p->numVerts ; j++ ) {
                            p->verts[j].modulate[3] = (unsigned char)fade;
                        }

                        [scene addPoly:p->shader verts:p->verts count:p->numVerts];
                    } else {
                        [self freeDecal:type index:decalPoly];
                    }
                } else {
                    [scene addPoly:p->shader verts:p->verts count:p->numVerts];
                }
            }

            decalPoly++;
            if ( decalPoly >= markcount ) {
                decalPoly = 0;
            }
        } while ( decalPoly != _decalPolyHead[type] );
    }
}

@end

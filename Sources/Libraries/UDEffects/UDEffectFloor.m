/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectFloor.m — a square floor to play effects on
 * (docs/specs/jka/effects.md, "The floor"): traces stop on it, decals are
 * cut to its two triangles, kept in a ring and faded out when pushed out.
 */

#import "UDEffectFloor.h"
#import "UDEffectData.h"
#import "UDEffectMath.h"

/// The most points a piece is cut to before it is kept.
enum { UDFxFloorClipPoints = 32 };

/// A decal on the floor: its pieces as polygons, when it was made, and
/// since when it fades.
@interface UDEffectFloorDecal : NSObject
@property (nonatomic, strong, nullable) UDShaderParser *shader;
@property (nonatomic) int time;
@property (nonatomic) int fadeTime;
@property (nonatomic) BOOL temporary;
/// UDEffectVertex runs, one per fragment, their counts alongside.
@property (nonatomic, strong) NSMutableData *vertices;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *counts;
@end

@implementation UDEffectFloorDecal
@end

@interface UDEffectFloor ()
/// The ring of decals kept (NSNull: none), the next place in it.
@property (nonatomic, strong) NSMutableArray *ring;
@property (nonatomic) NSUInteger next;
@property (nonatomic, strong) NSMutableArray<UDEffectFloorDecal *> *fading;
@end

@implementation UDEffectFloor

- (instancetype)initWithHeight:(float)height extent:(float)extent {
    self = [super init];
    if (self) {
        _height = height;
        _extent = extent;
        _markCount = UDFxFloorDefaultMarkCount;
        [self clearDecals];
    }
    return self;
}

#pragma mark - Traces through the floor's plane

- (void)traceFrom:(const float *)start to:(const float *)end mins:(const float *)mins maxs:(const float *)maxs
         fraction:(float *)fraction endpos:(float *)endpos normal:(float *)normal
       startsolid:(BOOL *)startsolid allsolid:(BOOL *)allsolid {
    *fraction = 1;
    for (int i = 0; i < 3; i++) {
        endpos[i] = end[i];
        normal[i] = 0;
    }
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
            for (int i = 0; i < 3; i++) endpos[i] = start[i];
        }
        return;
    }
    if ( d2 >= 0 ) {
        return;
    }

    // entering: stop a little short of it
    float enterFrac = ( d1 - UDFxFloorTraceStopShort ) / ( d1 - d2 );
    if ( enterFrac < 0 ) enterFrac = 0;
    *fraction = enterFrac;
    for ( int i = 0; i < 3; i++ ) {
        endpos[i] = start[i] + enterFrac * ( end[i] - start[i] );
    }
    normal[2] = 1;
}

- (BOOL)isSolidAt:(const float *)point {
    return point[2] < self.height && fabsf( point[0] ) <= self.extent && fabsf( point[1] ) <= self.extent;
}

#pragma mark - Decals

- (void)setMarkCount:(int)markCount {
    if (markCount == _markCount) return;
    _markCount = markCount;
    [self clearDecals];
}

- (void)clearDecals {
    NSUInteger size = (NSUInteger)MAX(0, MIN(_markCount, (int)UDFxFloorMaxMarks));
    _ring = [NSMutableArray arrayWithCapacity:size];
    for (NSUInteger i = 0; i < size; i++) [_ring addObject:[NSNull null]];
    _next = 0;
    _fading = [NSMutableArray array];
}

/// @a points (@a count) cut to what is in front of the plane (@a normal,
/// @a dist) less @a epsilon, into @a out; how many are left.
static int UDFxClip(const UDFxVec *points, int count, UDFxVec normal, float dist, float epsilon, UDFxVec *out) {
    int kept = 0;
    for (int i = 0; i < count && kept < UDFxFloorClipPoints; i++) {
        UDFxVec p = points[i], q = points[(i + 1) % count];
        float dp = UDFxDot(p, normal) - dist + epsilon, dq = UDFxDot(q, normal) - dist + epsilon;
        if (dp >= 0) out[kept++] = p;
        if ((dp >= 0) != (dq >= 0) && kept < UDFxFloorClipPoints) {
            out[kept++] = UDFxMA(p, dp / (dp - dq), UDFxSub(q, p));
        }
    }
    return kept;
}

- (void)addDecal:(UDShaderParser *)shader origin:(const float *)origin dir:(const float *)dir
     orientation:(float)orientation red:(float)red green:(float)green blue:(float)blue alpha:(float)alpha
       alphaFade:(BOOL)alphaFade radius:(float)radius temporary:(BOOL)temporary {
    if (radius <= 0 || _markCount <= 0 || _ring.count == 0) return;
    UDFxVec o = UDFxVecOf(origin), direction = UDFxVecOf(dir);
    if (UDFxDot(direction, UDFxV(0, 0, 1)) < UDFxFloorMinUpFacing) return;

    // its square, across its direction, turned by its orientation
    UDFxVec a0 = UDFxNorm(direction), a1 = UDFxPerpendicular(a0);
    UDFxVec a2 = UDFxRotate(a1, a0, orientation);
    a1 = UDFxCross(a0, a2);
    UDFxVec corners[4] = {
        UDFxSub(UDFxSub(o, UDFxScale(a1, radius)), UDFxScale(a2, radius)),
        UDFxAdd(UDFxSub(o, UDFxScale(a1, radius)), UDFxScale(a2, radius)),
        UDFxAdd(UDFxAdd(o, UDFxScale(a1, radius)), UDFxScale(a2, radius)),
        UDFxSub(UDFxAdd(o, UDFxScale(a1, radius)), UDFxScale(a2, radius)),
    };
    UDFxVec projection = UDFxScale(direction, -(float)UDFxFloorProjectionDepth);

    // only where the box it sweeps reaches the floor
    float low = INFINITY, high = -INFINITY;
    for (int i = 0; i < 4; i++) {
        float zs[3] = { corners[i].z, corners[i].z + projection.z, corners[i].z + UDFxFloorProjectionDepth * direction.z };
        for (int j = 0; j < 3; j++) {
            low = MIN(low, zs[j]);
            high = MAX(high, zs[j]);
        }
    }
    if (low > _height || high < _height) return;

    // the planes it is cut by: its sides along the projection (facing in),
    // and the depth window
    UDFxVec normals[6];
    float dists[6], epsilons[6];
    for (int i = 0; i < 4; i++) {
        UDFxVec edge = UDFxSub(corners[(i + 1) % 4], corners[i]);
        UDFxVec n = UDFxNorm(UDFxCross(edge, UDFxScale(projection, -1)));
        float d = UDFxDot(n, corners[i]);
        if (UDFxDot(n, o) - d < 0) {
            n = UDFxScale(n, -1);
            d = -d;
        }
        normals[i] = n;
        dists[i] = d;
        epsilons[i] = UDFxFloorClipEpsilon;
    }
    float base = UDFxDot(direction, corners[0]);
    normals[4] = direction;
    dists[4] = base - UDFxFloorProjectionDepth;
    epsilons[4] = 0;
    normals[5] = UDFxScale(direction, -1);
    dists[5] = -base - UDFxFloorFrontDepth;
    epsilons[5] = 0;

    float e = _extent, h = _height;
    UDFxVec triangles[2][3] = {
        { UDFxV(-e, -e, h), UDFxV(e, -e, h), UDFxV(e, e, h) },
        { UDFxV(-e, -e, h), UDFxV(e, e, h), UDFxV(-e, e, h) },
    };
    UDEffectFloorDecal *decal = [[UDEffectFloorDecal alloc] init];
    decal.shader = shader;
    decal.time = _time;
    decal.temporary = temporary;
    decal.vertices = [NSMutableData data];
    decal.counts = [NSMutableArray array];
    uint8_t rgba[4] = { 0, 0, 0, 0 };
    float colour[4] = { red, green, blue, alpha };
    for (int i = 0; i < 4; i++) rgba[i] = (uint8_t)fminf(fmaxf(colour[i] * 255.0f, 0), 255);
    int points = 0;
    for (int t = 0; t < 2; t++) {
        UDFxVec piece[UDFxFloorClipPoints], cut[UDFxFloorClipPoints];
        int count = 3;
        for (int i = 0; i < 3; i++) piece[i] = triangles[t][i];
        for (int plane = 0; plane < 6 && count > 0; plane++) {
            count = UDFxClip(piece, count, normals[plane], dists[plane], epsilons[plane], cut);
            memcpy(piece, cut, sizeof(UDFxVec) * (size_t)count);
        }
        if (count < 3) continue;
        count = MIN(count, (int)UDFxFloorMaxPointsPerFragment);
        if ((int)decal.counts.count >= UDFxFloorMaxFragments || points + count > UDFxFloorMaxPoints) break;
        for (int i = 0; i < count; i++) {
            UDEffectVertex vertex;
            memset(&vertex, 0, sizeof vertex);
            UDFxVecStore(piece[i], vertex.position);
            UDFxVec d = UDFxSub(piece[i], o);
            vertex.texCoord[0] = 0.5f + UDFxDot(d, a1) / (2 * radius);
            vertex.texCoord[1] = 0.5f + UDFxDot(d, a2) / (2 * radius);
            memcpy(vertex.rgba, rgba, 4);
            [decal.vertices appendBytes:&vertex length:sizeof vertex];
        }
        [decal.counts addObject:@(count)];
        points += count;
    }
    if (decal.counts.count == 0) return;

    // a live one of an older time pushed out: all of that time fade
    id old = _ring[_next];
    if (old != [NSNull null] && ((UDEffectFloorDecal *)old).time < _time) {
        int pushed = ((UDEffectFloorDecal *)old).time;
        for (NSUInteger i = 0; i < _ring.count; i++) {
            UDEffectFloorDecal *kept = _ring[i];
            if ((id)kept == [NSNull null] || kept.time != pushed) continue;
            kept.fadeTime = _time;
            [_fading addObject:kept];
            _ring[i] = [NSNull null];
        }
    }
    _ring[_next] = decal;
    _next = (_next + 1) % _ring.count;
}

/// The fading decals still there.
- (void)dropFaded {
    for (NSUInteger i = _fading.count; i > 0; i--) {
        if (_time - _fading[i - 1].fadeTime >= UDFxFloorFadeMs) [_fading removeObjectAtIndex:i - 1];
    }
}

- (int)decalCount {
    [self dropFaded];
    int count = 0;
    for (id decal in _ring) if (decal != [NSNull null]) count += (int)((UDEffectFloorDecal *)decal).counts.count;
    for (UDEffectFloorDecal *decal in _fading) count += (int)decal.counts.count;
    return count;
}

- (void)addDecal:(UDEffectFloorDecal *)decal to:(id<UDEffectScene>)scene fading:(BOOL)fading {
    UDEffectVertex *vertices = decal.vertices.mutableBytes;
    uint8_t alpha = 0;
    if (fading) alpha = (uint8_t)fmaxf(0, 255.0f * (1 - (_time - decal.fadeTime) / (float)UDFxFloorFadeMs));
    NSUInteger at = 0;
    for (NSNumber *count in decal.counts) {
        int n = count.intValue;
        if (fading) {
            for (int i = 0; i < n; i++) vertices[at + (NSUInteger)i].rgba[3] = alpha;
        }
        [scene addPoly:decal.shader verts:vertices + at count:n];
        at += (NSUInteger)n;
    }
}

- (void)addDecalsTo:(id<UDEffectScene>)scene {
    [self dropFaded];
    for (NSUInteger i = 0; i < _ring.count; i++) {
        UDEffectFloorDecal *decal = _ring[i];
        if ((id)decal == [NSNull null]) continue;
        [self addDecal:decal to:scene fading:NO];
        if (decal.temporary) _ring[i] = [NSNull null];
    }
    for (UDEffectFloorDecal *decal in _fading) [self addDecal:decal to:scene fading:YES];
}

@end

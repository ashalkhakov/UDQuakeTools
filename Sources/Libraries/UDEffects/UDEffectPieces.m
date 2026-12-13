/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectPieces.m — the primitives alive (docs/specs/jka/effects.md,
 * section e): how each is made from its template, lives, moves, collides,
 * changes over its life and is drawn. The random numbers are the system's,
 * taken in the order the spec gives, so a frame played again is the same.
 */

#import "UDEffectPieces.h"
#import "UDEffectData.h"
#import "UDShaderParser.h"

/// A value group as a piece holds it: picked start and end, its parm made
/// ready for its kind of change, its flags.
typedef struct {
    float start, end, parm;
    uint32_t bits;
} UDFxGroup;

static const uint32_t UDFxGhoul2Collision = UDFxGhoul2Trace | UDFxApplyPhysics | UDFxExpensivePhysics;

static float UDFxBetween(float v, float low, float high) {
    return v < low ? low : v > high ? high : v;
}

static uint8_t UDFxByte(float v) {
    return (uint8_t)floorf(UDFxBetween(v * 255.0f, 0, 255));
}

@interface UDEffectPiece () {
    @protected
    __unsafe_unretained UDEffectSystem *_system;     // it holds its pieces
    UDPrimitiveTemplate *_primitive;
    BOOL _multiplayer;
    uint32_t _flags;
    UDFxVec _origin, _velocity, _acceleration;
    UDFxVec _forward, _right, _up;
    int _t0, _t1, _killTime;
    UDFxGroup _alpha, _size, _size2, _length, _rgb;
    float _rgbStart[3], _rgbEnd[3];
    float _elasticity;
    float _shaderTime;
    UDShaderParser *_shader;
    NSString *_mediaName;
}
@end

@implementation UDEffectPiece

- (int)endTime {
    return _t1;
}

// ---------------------------------------------------------------------------
// MARK: Making
// ---------------------------------------------------------------------------

static BOOL UDFxMoves(UDEffectPrimitiveType type) {
    return type == UDEffectPrimitiveParticle || type == UDEffectPrimitiveOrientedParticle || type == UDEffectPrimitiveTail
        || type == UDEffectPrimitiveEmitter;
}

/// The class a type's piece is; Nil for those done as they are made.
static Class UDFxPieceClass(UDEffectPrimitiveType type);

/// @a x, @a y, @a z picked: in the axes, or in the world's.
static UDFxVec UDFxPickVector(UDEffectSystem *system, UDFxRange x, UDFxRange y, UDFxRange z, BOOL world,
                              UDFxVec forward, UDFxVec right, UDFxVec up) {
    float a = [system pick:x], b = [system pick:y], c = [system pick:z];
    if (world) return UDFxV(a, b, c);
    return UDFxAdd(UDFxAdd(UDFxScale(forward, a), UDFxScale(right, b)), UDFxScale(up, c));
}

+ (UDEffectPiece *)pieceOfPrimitive:(UDPrimitiveTemplate *)primitive system:(UDEffectSystem *)system
                             origin:(UDFxVec)effectOrigin axes:(const UDFxVec *)axes late:(int)late
                        multiplayer:(BOOL)multiplayer {
    UDEffectPrimitiveType type = primitive.type;
    uint32_t flags = primitive.flags, spawn = primitive.spawnFlags;
    UDFxVec forward = axes[0], right = axes[1], up = axes[2];
    BOOL relative = multiplayer && (flags & UDFxRelative);

    // 1. turned about the forward
    if (spawn & UDFxRandRotAroundFwd) {
        right = UDFxRotate(right, forward, [system randomFrom:0 to:360]);
        up = UDFxCross(forward, right);
    }
    // 2. where
    UDFxVec origin = UDFxPickVector(system, primitive.origin1X, primitive.origin1Y, primitive.origin1Z,
                                    (spawn & UDFxCheapOrgCalc) || relative, forward, right, up);
    if (!relative) origin = UDFxAdd(origin, effectOrigin);
    // 3, 4. on a sphere, or on a cylinder
    if (spawn & UDFxOrgOnSphere) {
        float x = UDFxRadians([system randomFrom:0 to:360]), y = UDFxRadians([system randomFrom:0 to:180]);
        float width = [system pick:primitive.radius], height = [system pick:primitive.height];
        UDFxVec s = UDFxV(sinf(x) * width * sinf(y), cosf(x) * width * sinf(y), cosf(y) * height);
        origin = UDFxAdd(origin, s);
        if (spawn & UDFxAxisFromSphere) {
            forward = UDFxNorm(s);
            UDFxAxesOfForward(forward, &right, &up);
        }
    } else if (spawn & UDFxOrgOnCylinder) {
        float radius = [system pick:primitive.radius];
        float along = [system randomFrom:-1 to:1];
        float height = [system pick:primitive.height];
        UDFxVec p = UDFxAdd(UDFxScale(right, radius), UDFxScale(forward, along * 0.5f * height));
        p = UDFxRotate(p, forward, [system randomFrom:0 to:360]);
        origin = UDFxAdd(origin, p);
        if (spawn & UDFxAxisFromSphere) {
            forward = UDFxNorm(p);
            up = forward.z == 1 ? UDFxV(0, 1, 0) : UDFxV(0, 0, 1);
            right = UDFxCross(up, forward);
            up = UDFxCross(forward, right);
        }
    }
    // 5. how it moves
    UDFxVec velocity = UDFxV(0, 0, 0), acceleration = UDFxV(0, 0, 0);
    if (UDFxMoves(type)) {
        velocity = UDFxPickVector(system, primitive.velX, primitive.velY, primitive.velZ, (spawn & UDFxVelIsAbsolute) != 0,
                                  forward, right, up);
        acceleration = UDFxPickVector(system, primitive.accelX, primitive.accelY, primitive.accelZ,
                                      (spawn & UDFxAccelIsAbsolute) != 0, forward, right, up);
        acceleration.z += [system pick:primitive.gravity];
        if (late > 0) {
            float t = late / 1000.0f;
            velocity = UDFxMA(velocity, t, acceleration);
            origin = UDFxMA(origin, t + t * t / 2, velocity);
        }
    }
    // 6. a line's other end
    UDFxVec origin2 = UDFxV(0, 0, 0);
    if (type == UDEffectPrimitiveLine || type == UDEffectPrimitiveElectricity) {
        BOOL world = (spawn & UDFxCheapOrg2Calc) != 0;
        if (spawn & UDFxOrg2FromTrace) {
            UDFxVec end = UDFxMA(origin, UDFxLimitTraceDistance, forward);
            if (spawn & UDFxOrg2IsOffset) {
                end = UDFxAdd(end, UDFxPickVector(system, primitive.origin2X, primitive.origin2Y, primitive.origin2Z, world,
                                                  forward, right, up));
            }
            float fraction;
            UDFxVec normal;
            BOOL startsolid, allsolid;
            [system traceFrom:origin to:end mins:NULL maxs:NULL fraction:&fraction endpos:&origin2 normal:&normal
                   startsolid:&startsolid allsolid:&allsolid];
            if (spawn & UDFxTraceImpactFx) {
                [system playEffectNamed:[system pickName:primitive.impactFx] origin:origin2 forward:normal];
            }
        } else {
            origin2 = UDFxAdd(UDFxPickVector(system, primitive.origin2X, primitive.origin2Y, primitive.origin2Z, world,
                                             forward, right, up), effectOrigin);
        }
    }
    // 7. its colour
    float rgbStart[3], rgbEnd[3];
    if (spawn & UDFxRGBComponentInterp) {
        float u = [system randomFrom:0 to:1];
        rgbStart[0] = primitive.redStart.min + u * (primitive.redStart.max - primitive.redStart.min);
        rgbStart[1] = primitive.greenStart.min + u * (primitive.greenStart.max - primitive.greenStart.min);
        rgbStart[2] = primitive.blueStart.min + u * (primitive.blueStart.max - primitive.blueStart.min);
        u = [system randomFrom:0 to:1];
        rgbEnd[0] = primitive.redEnd.min + u * (primitive.redEnd.max - primitive.redEnd.min);
        rgbEnd[1] = primitive.greenEnd.min + u * (primitive.greenEnd.max - primitive.greenEnd.min);
        rgbEnd[2] = primitive.blueEnd.min + u * (primitive.blueEnd.max - primitive.blueEnd.min);
    } else {
        rgbStart[0] = [system pick:primitive.redStart];
        rgbStart[1] = [system pick:primitive.greenStart];
        rgbStart[2] = [system pick:primitive.blueStart];
        rgbEnd[0] = [system pick:primitive.redEnd];
        rgbEnd[1] = [system pick:primitive.greenEnd];
        rgbEnd[2] = [system pick:primitive.blueEnd];
    }

    Class pieceClass = UDFxPieceClass(type);
    if (pieceClass != Nil && system.frameTime < 1) return nil;     // paused: only what is done at once is made
    // 8. its life
    int killTime = (int)floorf([system pick:primitive.life]);
    UDFxVec made[3] = { forward, right, up };
    if (pieceClass == Nil) {
        [self doPrimitive:primitive system:system origin:origin axes:made rgb:rgbStart killTime:killTime];
        return nil;
    }
    UDEffectPiece *piece = [[pieceClass alloc] init];
    piece->_system = system;
    piece->_primitive = primitive;
    piece->_multiplayer = multiplayer;
    piece->_flags = flags;
    piece->_origin = origin;
    piece->_velocity = velocity;
    piece->_acceleration = acceleration;
    piece->_forward = forward;
    piece->_right = right;
    piece->_up = up;
    for (int i = 0; i < 3; i++) {
        piece->_rgbStart[i] = rgbStart[i];
        piece->_rgbEnd[i] = rgbEnd[i];
    }
    piece->_killTime = killTime;
    piece->_t0 = system.time;
    piece->_t1 = system.time + killTime;
    if (flags & UDFxSetShaderTime) piece->_shaderTime = piece->_t0 / 1000.0f;
    // 9. the value groups
    piece->_rgb = [piece groupOfStart:(UDFxRange){ 0, 0 } end:(UDFxRange){ 0, 0 } parm:primitive.rgbParm shift:UDFxRGBShift];
    piece->_alpha = [piece groupOfStart:primitive.alphaStart end:primitive.alphaEnd parm:primitive.alphaParm shift:UDFxAlphaShift];
    piece->_size = [piece groupOfStart:primitive.sizeStart end:primitive.sizeEnd parm:primitive.sizeParm shift:UDFxSizeShift];
    piece->_size2 = [piece groupOfStart:primitive.size2Start end:primitive.size2End parm:primitive.size2Parm shift:UDFxSize2Shift];
    piece->_length = [piece groupOfStart:primitive.lengthStart end:primitive.lengthEnd parm:primitive.lengthParm
                                   shift:UDFxLengthShift];
    // 10. its own
    piece->_mediaName = [system pickName:primitive.media];
    if (piece->_mediaName != nil && type != UDEffectPrimitiveEmitter) piece->_shader = [system shaderNamed:piece->_mediaName];
    piece->_elasticity = [system pick:primitive.elasticity];
    if (![piece madeWithOrigin2:origin2]) return nil;
    return piece;
}

/// A group's start and end picked (rgb's are picked already), its parm
/// made ready: wave's a frequency, nonlinear's and clamp's a time.
- (UDFxGroup)groupOfStart:(UDFxRange)start end:(UDFxRange)end parm:(UDFxRange)parm shift:(uint32_t)shift {
    UDEffectSystem *system = _system;
    UDFxGroup group;
    group.bits = (_flags >> shift) & UDFxGenericMask;
    float picked = [system pick:parm];
    uint32_t kind = group.bits & UDFxParmMask;
    if (kind == UDFxWave) group.parm = picked * UDFxPlayPi * UDFxPlayWaveScale;
    else if (kind == UDFxNonLinear || kind == UDFxClamp) group.parm = picked * UDFxPlayPercent * _killTime + _t0;
    else group.parm = picked;
    group.start = [system pick:start];
    group.end = [system pick:end];
    return group;
}

/// What a type makes of itself beyond the common values; NO: not made.
- (BOOL)madeWithOrigin2:(UDFxVec)origin2 {
    return YES;
}

/// A sound, a decal, a runner or a shake: done as it is made.
+ (void)doPrimitive:(UDPrimitiveTemplate *)primitive system:(UDEffectSystem *)system origin:(UDFxVec)origin
               axes:(const UDFxVec *)axes rgb:(const float *)rgb killTime:(int)killTime {
    float o[3];
    UDFxVecStore(origin, o);
    switch (primitive.type) {
        case UDEffectPrimitiveDecal: {
            NSString *name = [system pickName:primitive.media];
            UDShaderParser *shader = name ? [system shaderNamed:name] : nil;
            float orientation = [system pick:primitive.rotation];
            float alpha = [system pick:primitive.alphaStart];
            float radius = [system pick:primitive.sizeStart];
            float dir[3];
            UDFxVecStore(axes[0], dir);
            [system.world addDecal:shader origin:o dir:dir orientation:orientation red:rgb[0] green:rgb[1] blue:rgb[2]
                             alpha:alpha alphaFade:YES radius:radius temporary:NO];
            break;
        }
        case UDEffectPrimitiveSound: {
            NSString *name = [system pickName:primitive.media];
            if (name) [system.scene playSound:name at:o volume:UDFxPlaySoundVolume radius:UDFxPlaySoundRadius];
            break;
        }
        case UDEffectPrimitiveFxRunner: {
            [system playEffectNamed:[system pickName:primitive.playFx] origin:origin axes:axes];
            break;
        }
        case UDEffectPrimitiveCameraShake: {
            float intensity = [system pick:primitive.elasticity];
            int radius = (int)floorf([system pick:primitive.radius]);
            [system.scene shakeCameraAt:o intensity:intensity radius:radius time:killTime];
            break;
        }
        default:
            break;
    }
}

// ---------------------------------------------------------------------------
// MARK: Its life
// ---------------------------------------------------------------------------

- (BOOL)update {
    return YES;
}

- (void)dieOfAge:(BOOL)lifeOver {
    if (lifeOver) _flags &= ~(uint32_t)UDFxKillOnImpact;
    if (!UDFxMoves(_primitive.type) || !(_flags & UDFxDeathRunsFx) || (_flags & UDFxKillOnImpact)) return;
    UDEffectSystem *system = _system;
    NSString *name = [system pickName:_primitive.deathFx];
    if (name == nil) return;
    float x = [system randomFrom:-1 to:1], y = [system randomFrom:-1 to:1], z = [system randomFrom:-1 to:1];
    [system playEffectNamed:name origin:_origin forward:UDFxNorm(UDFxV(x, y, z))];
}

/// How far along from start to end @a group is now, 1 at its start.
- (float)blendOf:(UDFxGroup)group random:(BOOL)random {
    UDEffectSystem *system = _system;
    float t = system.time, b = 1;
    if (_t1 != _t0) {
        if (group.bits & UDFxLinear) b = 1 - (t - _t0) / (float)(_t1 - _t0);
        uint32_t kind = group.bits & UDFxParmMask;
        if (kind == UDFxNonLinear || kind == UDFxClamp) {
            float q;
            if (kind == UDFxNonLinear) q = t <= group.parm ? 1 : 1 - (t - group.parm) / (_t1 - group.parm);
            else q = t < group.parm ? (group.parm - t) / (group.parm - _t0) : 0;
            b = (group.bits & UDFxLinear) ? (b + q) / 2 : q;
        } else if (kind == UDFxWave) {
            b *= cosf((t - _t0) * group.parm);
        }
    }
    if (random && (group.bits & UDFxRand)) b = [system randomFrom:0 to:b];
    return b;
}

- (float)valueOf:(UDFxGroup)group {
    float b = [self blendOf:group random:YES];
    return group.start * b + group.end * (1 - b);
}

/// Its colour now, raw.
- (void)colour:(float *)rgb {
    float b = [self blendOf:_rgb random:YES];
    for (int i = 0; i < 3; i++) rgb[i] = _rgbStart[i] * b + _rgbEnd[i] * (1 - b);
}

/// Its opacity now, 0…1.
- (float)opacity {
    float b = [self blendOf:_alpha random:NO];
    float v = UDFxBetween(_alpha.start * b + _alpha.end * (1 - b), 0, 1);
    if (_alpha.bits & UDFxRand) v = [_system randomFrom:0 to:v];
    return v;
}

/// Its colour and opacity as an entity's bytes (with useAlpha the
/// opacity; else the colour darkened by it).
- (void)colourBytes:(uint8_t *)rgba {
    float rgb[3];
    [self colour:rgb];
    uint8_t alpha = UDFxByte([self opacity]);
    for (int i = 0; i < 3; i++) {
        uint8_t c = UDFxByte(rgb[i]);
        rgba[i] = (_flags & UDFxUseAlpha) ? c : (uint8_t)((c * alpha) >> 8);
    }
    rgba[3] = (_flags & UDFxUseAlpha) ? alpha : 0;
}

/// A fresh entity of @a kind with what every one has.
- (UDEffectEntity)entityOfKind:(UDEffectEntityKind)kind {
    UDEffectEntity entity;
    memset(&entity, 0, sizeof entity);
    entity.kind = kind;
    UDFxVecStore(_origin, entity.origin);
    entity.shader = _shader;
    entity.shaderTime = _shaderTime;
    entity.depthHack = (_flags & UDFxDepthHack) != 0;
    return entity;
}

- (BOOL)isBehindView:(UDFxVec)point {
    UDEffectView view = _system.refdef;
    return UDFxDot(UDFxSub(point, UDFxVecOf(view.origin)), UDFxVecOf(view.axis[0])) < 0;
}

/// Whether a sprite at @a point is not drawn: behind the view, or (without
/// depthHack) too near it.
- (BOOL)isCulledSprite:(UDFxVec)point {
    UDEffectView view = _system.refdef;
    UDFxVec d = UDFxSub(point, UDFxVecOf(view.origin));
    if (UDFxDot(d, UDFxVecOf(view.axis[0])) < 0) return YES;
    return !(_flags & UDFxDepthHack) && UDFxLengthSquared(d) < _system.nearCull;
}

// ---------------------------------------------------------------------------
// MARK: Moving
// ---------------------------------------------------------------------------

/// Whether the bit playerView shares means playerView to it.
- (BOOL)isInPlayerView {
    return NO;
}

/// A frame's motion and its collisions; NO when it dies of them.
- (BOOL)move {
    UDEffectSystem *system = _system;
    float dt = system.frameTime / 1000.0f;
    _velocity = UDFxMA(_velocity, dt, _acceleration);
    UDFxVec next = UDFxMA(_origin, dt, _velocity);
    BOOL playerView = [self isInPlayerView];
    BOOL singlePlayerRules = !_multiplayer && !playerView;
    BOOL physics = (_flags & UDFxApplyPhysics) != 0, expensive = (_flags & UDFxExpensivePhysics) != 0;
    BOOL collides = singlePlayerRules ? physics && (expensive || [system worldIsSolidAt:next])
                                      : physics && expensive && !playerView;
    if (collides) {
        UDPrimitiveTemplate *p = _primitive;
        BOOL box = (_flags & UDFxUseBBox) != 0;
        float mins[3] = { p.minX, p.minY, p.minZ }, maxs[3] = { p.maxX, p.maxY, p.maxZ };
        float fraction;
        UDFxVec endpos, normal;
        BOOL startsolid, allsolid;
        [system traceFrom:_origin to:next mins:box ? mins : NULL maxs:box ? maxs : NULL fraction:&fraction endpos:&endpos
                   normal:&normal startsolid:&startsolid allsolid:&allsolid];
        if (startsolid || allsolid) {
            _velocity = _acceleration = UDFxV(0, 0, 0);
            if ((_flags & UDFxGhoul2Collision) == UDFxGhoul2Collision && (_flags & UDFxImpactRunsFx)) {
                [system playEffectNamed:[system pickName:p.impactFx] origin:endpos forward:UDFxVecOf(UDFxPlayImpactFacing)];
                _flags &= ~(uint32_t)(UDFxApplyPhysics | UDFxImpactRunsFx);
            }
        } else if (fraction < 1) {
            if (_flags & UDFxImpactRunsFx) [system playEffectNamed:[system pickName:p.impactFx] origin:endpos forward:normal];
            if (_flags & UDFxKillOnImpact) return NO;
            _velocity = UDFxMA(_velocity, dt * fraction, _acceleration);
            _velocity = UDFxMA(_velocity, -2 * UDFxDot(_velocity, normal), normal);
            _velocity = UDFxScale(_velocity, _elasticity);
            BOOL stops;
            if (singlePlayerRules) {
                stops = normal.z > 0 && _velocity.z < UDFxPlaySpBounceStopUpSpeed;
                _origin = endpos;
            } else {
                _elasticity *= 0.5f;
                stops = UDFxLengthSquared(_velocity) < UDFxPlayMpBounceStopSpeedSquared;
                _origin = UDFxAdd(endpos, normal);
            }
            if (stops) {
                _velocity = _acceleration = UDFxV(0, 0, 0);
                _flags &= ~(uint32_t)(UDFxApplyPhysics | UDFxImpactRunsFx);
            }
        } else {
            _origin = next;
        }
    } else {
        _origin = next;
    }
    if (playerView && (_origin.x < 0 || _origin.x > UDFxPlayPlayerViewScreen[0]
                       || _origin.y < 0 || _origin.y > UDFxPlayPlayerViewScreen[1])) return NO;
    return YES;
}

@end

// ---------------------------------------------------------------------------
// MARK: - Particles and oriented particles
// ---------------------------------------------------------------------------

@interface UDEffectParticle : UDEffectPiece {
    @protected
    float _rotation, _rotationDelta;
}
@end

@implementation UDEffectParticle

- (BOOL)isInPlayerView {
    return (_flags & UDFxPlayerView) != 0;
}

- (BOOL)madeWithOrigin2:(UDFxVec)origin2 {
    UDEffectSystem *system = _system;
    _rotation = [system pick:_primitive.rotation];
    _rotationDelta = [system pick:_primitive.rotationDelta];
    if ([self isInPlayerView]) {
        _origin.x = [system randomIntegerFrom:0 to:(int)UDFxPlayPlayerViewScreen[0]];
        _origin.y = [system randomIntegerFrom:0 to:(int)UDFxPlayPlayerViewScreen[1]];
    }
    return YES;
}

/// Its life's checks and its motion: NO when it dies.
- (BOOL)live {
    UDEffectSystem *system = _system;
    if (_t0 > system.time) return NO;
    if (_multiplayer && (_flags & UDFxRelative)) return NO;
    if (_t0 < system.time && ![self move]) return NO;
    return YES;
}

- (void)turn {
    int frameTime = _system.frameTime;
    _rotation += frameTime * UDFxPlayRotationPerMs * _rotationDelta;
    _rotationDelta *= 1 - frameTime * UDFxPlayRotationDeltaDecayPerMs;
}

- (BOOL)update {
    if (![self live]) return NO;
    BOOL playerView = [self isInPlayerView];
    if (!playerView && [self isCulled]) return YES;
    UDEffectEntity entity = [self entityOfKind:[self entityKind]];
    entity.radius = [self valueOf:_size];
    [self colourBytes:entity.rgba];
    [self turn];
    entity.rotation = _rotation;
    if (playerView) {
        float color[4] = { entity.rgba[0] / 255.0f, entity.rgba[1] / 255.0f, entity.rgba[2] / 255.0f,
                           (_flags & UDFxUseAlpha) ? entity.rgba[3] / 255.0f : 1 };
        [_system addPictureX:_origin.x y:_origin.y w:entity.radius h:entity.radius color:color shader:_shader];
        return YES;
    }
    [self fillEntity:&entity];
    [_system drawEntity:&entity model:nil];
    return YES;
}

- (BOOL)isCulled {
    return [self isCulledSprite:_origin];
}

- (UDEffectEntityKind)entityKind {
    return UDEffectEntitySprite;
}

- (void)fillEntity:(UDEffectEntity *)entity {
}

@end

@interface UDEffectOrientedParticle : UDEffectParticle
@end

@implementation UDEffectOrientedParticle

- (BOOL)isCulled {
    return [self isBehindView:_origin];
}

- (UDEffectEntityKind)entityKind {
    return UDEffectEntityOrientedQuad;
}

- (void)fillEntity:(UDEffectEntity *)entity {
    UDFxVec right, up;
    UDFxAxesOfForward(_forward, &right, &up);
    UDFxVecStore(_forward, entity->axis[0]);
    UDFxVecStore(right, entity->axis[1]);
    UDFxVecStore(up, entity->axis[2]);
}

@end

// ---------------------------------------------------------------------------
// MARK: - Tails
// ---------------------------------------------------------------------------

@interface UDEffectTail : UDEffectParticle
@end

@implementation UDEffectTail

- (BOOL)update {
    UDFxVec old = _origin;
    if (![self live]) return NO;
    if ([self isInPlayerView] ? NO : [self isCulled]) return YES;
    UDEffectEntity entity = [self entityOfKind:UDEffectEntityLine];
    entity.radius = [self valueOf:_size];
    float length = [self valueOf:_length];
    [self colourBytes:entity.rgba];
    UDFxVecStore(UDFxMA(_origin, length, UDFxNorm(UDFxSub(old, _origin))), entity.end);
    entity.texCoord[0] = entity.texCoord[1] = 1;
    [_system drawEntity:&entity model:nil];
    return YES;
}

@end

// ---------------------------------------------------------------------------
// MARK: - Emitters
// ---------------------------------------------------------------------------

@interface UDEffectEmitter : UDEffectPiece {
    float _angles[3], _angleDelta[3];
    UDFxVec _axis[3];
    int _emitTime;
    UDFxVec _emitOrigin, _emitVelocity;
}
@end

@implementation UDEffectEmitter

- (BOOL)madeWithOrigin2:(UDFxVec)origin2 {
    UDEffectSystem *system = _system;
    UDPrimitiveTemplate *p = _primitive;
    float base[3];
    UDFxAnglesOfVector(_forward, base);
    _angles[0] = [system pick:p.angle1] + base[0];
    _angles[1] = [system pick:p.angle2] + base[1];
    _angles[2] = [system pick:p.angle3] + base[2];
    _angleDelta[0] = [system pick:p.angle1Delta];
    _angleDelta[1] = [system pick:p.angle2Delta];
    _angleDelta[2] = [system pick:p.angle3Delta];
    UDFxAxesOfAngles(_angles, &_axis[0], &_axis[1], &_axis[2]);
    _emitTime = _t0;
    _emitOrigin = _origin;
    _emitVelocity = _velocity;
    return YES;
}

- (BOOL)update {
    UDEffectSystem *system = _system;
    if (_t0 > system.time) return NO;
    UDFxVec oldOrigin = _origin;
    if (_multiplayer && (_flags & UDFxRelative)) return NO;
    if (_t0 < system.time && ![self move]) return NO;
    BOOL moved = !(_origin.x == oldOrigin.x && _origin.y == oldOrigin.y && _origin.z == oldOrigin.z);
    if (!moved) {
        for (int i = 0; i < 3; i++) _angleDelta[i] *= UDFxPlayEmitterStillAngleDeltaScale;
    }
    int frameTime = system.frameTime;
    if (_multiplayer && (_flags & UDFxPaperPhysics)) {
        float sc = frameTime > 0 ? MIN((float)UDFxPlayPaperFrameMs / frameTime, 1.0f) : 1.0f;
        if (moved) {
            _velocity = UDFxScale(_velocity, (UDFxPlayPaperVelocityKeep * sc + UDFxPlayPaperVelocityBase) * UDFxPlayPaperVelocityDrag);
            _velocity = UDFxMA(_velocity, (UDFxPlayPaperPush - sc) * UDFxPlayPaperPushScale, UDFxAdd(_axis[0], _axis[1]));
        }
        float tilt = UDFxPlayPaperTilt * (UDFxPlayPaperTiltKeep * sc + UDFxPlayPaperTiltBase);
        _angles[0] *= tilt;
        _angles[2] *= tilt;
        for (int i = 0; i < 3; i++) _angleDelta[i] *= UDFxPlayPaperSpin * (UDFxPlayPaperSpinKeep * sc + UDFxPlayPaperSpinBase);
    }
    for (int i = 0; i < 3; i++) _angles[i] += frameTime * UDFxPlayAngleDeltaPerMs * _angleDelta[i];
    UDFxAxesOfAngles(_angles, &_axis[0], &_axis[1], &_axis[2]);
    float size = [self valueOf:_size];
    if (_mediaName != nil) {
        UDEffectEntity entity = [self entityOfKind:UDEffectEntityModel];
        entity.radius = size;
        entity.scaled = (_flags & UDFxAttachedModel) != 0;
        for (int i = 0; i < 3; i++) UDFxVecStore(entity.scaled ? UDFxScale(_axis[i], size) : _axis[i], entity.axis[i]);
        [self colourBytes:entity.rgba];
        [system drawEntity:&entity model:_mediaName];
    }
    if (_flags & UDFxEmitFx) [self emit];
    return YES;
}

/// Its emitfx left along the way since it last left one, each far enough
/// from the last.
- (void)emit {
    UDEffectSystem *system = _system;
    UDPrimitiveTemplate *p = _primitive;
    if (p.emitterFx.count == 0) return;
    float density = [system pick:p.density], variance = [system pick:p.variance];
    float step = density + [system randomFrom:-variance to:variance];
    step *= step;
    for (int at = _emitTime + UDFxLimitEmitterStepMs; at <= system.time; at += UDFxLimitEmitterStepMs) {
        float t = (at - _emitTime) / 1000.0f;
        UDFxVec velocity = UDFxMA(_emitVelocity, t, _acceleration);
        UDFxVec point = UDFxMA(_emitOrigin, t + t * t / 2, velocity);
        if (UDFxLengthSquared(UDFxSub(point, _emitOrigin)) < step) continue;
        [system playEffectNamed:[system pickName:p.emitterFx] origin:point axes:_axis];
        _emitOrigin = point;
        _emitVelocity = velocity;
        _emitTime = at;
    }
}

@end

// ---------------------------------------------------------------------------
// MARK: - Lines, bolts and cylinders
// ---------------------------------------------------------------------------

@interface UDEffectLine : UDEffectPiece {
    @protected
    UDFxVec _end;
}
@end

@implementation UDEffectLine

- (BOOL)madeWithOrigin2:(UDFxVec)origin2 {
    _end = origin2;
    return YES;
}

- (BOOL)update {
    if (_t0 > _system.time) return NO;
    if (_multiplayer && (_flags & UDFxRelative)) return NO;
    if ([self isBehindView:_origin] && [self isBehindView:_end]) return YES;
    UDEffectEntity entity = [self entityOfKind:[self entityKind]];
    UDFxVecStore(_end, entity.end);
    entity.radius = [self valueOf:_size];
    [self colourBytes:entity.rgba];
    entity.texCoord[0] = entity.texCoord[1] = 1;
    [self fillEntity:&entity];
    [_system drawEntity:&entity model:nil];
    return YES;
}

- (UDEffectEntityKind)entityKind {
    return UDEffectEntityLine;
}

- (void)fillEntity:(UDEffectEntity *)entity {
}

@end

@interface UDEffectElectricity : UDEffectLine {
    int _seed;
    float _chaos;
}
@end

@implementation UDEffectElectricity

- (BOOL)madeWithOrigin2:(UDFxVec)origin2 {
    _end = origin2;
    _seed = (int)floorf([_system randomFrom:0 to:1] * UDFxPlayElectricitySeedScale);
    _chaos = _elasticity;
    return YES;
}

- (UDEffectEntityKind)entityKind {
    return UDEffectEntityElectricity;
}

- (void)fillEntity:(UDEffectEntity *)entity {
    entity->boltSeed = _seed;
    entity->boltChaos = _chaos;
    entity->boltLife = _killTime;
    entity->boltEndTime = _t1;
    entity->boltBranches = (_flags & UDFxBranch) != 0;
    entity->boltTapers = (_flags & UDFxTaper) != 0;
    entity->boltGrows = (_flags & UDFxGrow) != 0;
}

@end

@interface UDEffectCylinder : UDEffectPiece
@end

@implementation UDEffectCylinder

- (BOOL)update {
    UDEffectSystem *system = _system;
    if (_t0 > system.time) return NO;
    if (_multiplayer && (_flags & UDFxRelative)) return NO;
    UDEffectEntity entity = [self entityOfKind:UDEffectEntityCylinder];
    UDFxVec right, up;
    UDFxAxesOfForward(_forward, &right, &up);
    UDFxVecStore(_forward, entity.axis[0]);
    UDFxVecStore(right, entity.axis[1]);
    UDFxVecStore(up, entity.axis[2]);
    entity.radius = [self valueOf:_size];
    entity.radius2 = [self valueOf:_size2];
    float length = [self valueOf:_length];
    if (_primitive.spawnFlags & UDFxOrg2FromTrace) {
        float fraction;
        UDFxVec endpos, normal;
        BOOL startsolid, allsolid;
        [system traceFrom:_origin to:UDFxMA(_origin, UDFxLimitTraceDistance, _forward) mins:NULL maxs:NULL fraction:&fraction
                   endpos:&endpos normal:&normal startsolid:&startsolid allsolid:&allsolid];
        length = UDFxLength(UDFxSub(endpos, _origin));
    }
    UDFxVecStore(UDFxMA(_origin, length, _forward), entity.end);
    [self colourBytes:entity.rgba];
    [system drawEntity:&entity model:nil];
    return YES;
}

@end

// ---------------------------------------------------------------------------
// MARK: - Lights and flashes
// ---------------------------------------------------------------------------

@interface UDEffectLight : UDEffectPiece
@end

@implementation UDEffectLight

- (BOOL)update {
    float radius = [self valueOf:_size];
    float rgb[3];
    [self colour:rgb];
    [_system drawLightAt:_origin radius:radius red:rgb[0] green:rgb[1] blue:rgb[2]];
    return YES;
}

@end

@interface UDEffectFlash : UDEffectPiece {
    BOOL _localized, _onScreen;
    float _screenX, _screenY, _sizeFactor;
}
@end

@implementation UDEffectFlash

- (BOOL)madeWithOrigin2:(UDFxVec)origin2 {
    if (_shader == nil) return NO;
    UDEffectView view = _system.refdef;
    UDFxVec viewForward = UDFxVecOf(view.axis[0]);
    UDFxVec d = UDFxSub(_origin, UDFxVecOf(view.origin));
    float distance = UDFxLength(d), far = UDFxPlayFlashFarDistance, near = UDFxPlayFlashNearDistance;
    float m = UDFxDot(_forward, viewForward);
    if (distance > far || (m < UDFxPlayFlashFacing && distance > near)) {
        m = 0;
    } else {
        if (m < UDFxPlayFlashFacing) m += UDFxPlayFlashFacingBoost;
        m *= 1 - distance * distance / (far * far);
    }
    for (int i = 0; i < 3; i++) {
        _rgbStart[i] *= m;
        _rgbEnd[i] *= m;
    }
    _sizeFactor = 1;
    _localized = _multiplayer && (_flags & UDFxLocalizedFlash);
    if (_localized) {
        UDFxVec right = UDFxScale(UDFxVecOf(view.axis[1]), -1), up = UDFxVecOf(view.axis[2]);
        float z = UDFxDot(d, viewForward);
        _onScreen = z >= UDFxPlayFlashMinDepth;
        if (_onScreen) {
            float halfWidth = UDFxPlayFlashScreenWidth / 2.0f, halfHeight = UDFxPlayFlashScreenHeight / 2.0f;
            _screenX = halfWidth + (halfWidth / z) * (90.0f / view.fovX) * UDFxDot(d, right);
            _screenY = halfHeight - (halfHeight / z) * (90.0f / view.fovY) * UDFxDot(d, up);
        }
        if (distance > near && distance < far) _sizeFactor = 1 - distance * distance / (far * far);
    }
    return YES;
}

- (BOOL)update {
    UDEffectSystem *system = _system;
    float size = [self valueOf:_size] * _sizeFactor;
    uint8_t rgba[4];
    [self colourBytes:rgba];
    if (_localized) {
        if (!_onScreen) return YES;
        float color[4] = { rgba[0] / 255.0f, rgba[1] / 255.0f, rgba[2] / 255.0f, (_flags & UDFxUseAlpha) ? rgba[3] / 255.0f : 1 };
        [system addPictureX:_screenX y:_screenY w:size h:size color:color shader:_shader];
        return YES;
    }
    UDEffectView view = system.refdef;
    UDEffectEntity entity = [self entityOfKind:UDEffectEntitySprite];
    UDFxVecStore(UDFxMA(UDFxVecOf(view.origin), UDFxPlayFlashSpriteDistance, UDFxVecOf(view.axis[0])), entity.origin);
    entity.radius = UDFxPlayFlashSpriteDistance * tanf(UDFxRadians(view.fovX / 2));
    memcpy(entity.rgba, rgba, 4);
    [system drawEntity:&entity model:nil];
    return YES;
}

@end

static Class UDFxPieceClass(UDEffectPrimitiveType type) {
    switch (type) {
        case UDEffectPrimitiveParticle: return [UDEffectParticle class];
        case UDEffectPrimitiveOrientedParticle: return [UDEffectOrientedParticle class];
        case UDEffectPrimitiveTail: return [UDEffectTail class];
        case UDEffectPrimitiveEmitter: return [UDEffectEmitter class];
        case UDEffectPrimitiveLine: return [UDEffectLine class];
        case UDEffectPrimitiveElectricity: return [UDEffectElectricity class];
        case UDEffectPrimitiveCylinder: return [UDEffectCylinder class];
        case UDEffectPrimitiveLight: return [UDEffectLight class];
        case UDEffectPrimitiveScreenFlash: return [UDEffectFlash class];
        default: return Nil;
    }
}

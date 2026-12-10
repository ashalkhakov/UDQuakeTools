/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectSystem.m — OpenJK's codemp/client/FxScheduler.cpp (PlayEffect,
 * AddScheduledEffects, CreateEffect, Add2DEffect, Draw2DEffects),
 * FxUtil.cpp (the effect list, FX_Add, FX_AddPrimitive and the FX_Add*
 * of the primitives the files make) and FxSystem.cpp (AdjustTime),
 * ported. Nothing is bolted to a model here (no ghoul2, no entity
 * numbers), nothing is in a sky portal, there is no wind.
 */

#import "UDEffectSystem.h"
#import "UDEffectPrimitives.h"
#import "UDEffectTemplate.h"
#import "UDEffectDialect.h"
#import "UDQMath.h"

#define MAX_EFFECTS             1800
#define FX_MAX_2DEFFECTS        64
#define MAX_MESSAGES            200
#define PI                      3.14159f

/// SScheduledEffect: a primitive to make at its time.
@interface UDScheduledEffect : NSObject {
@public
    UDPrimitiveTemplate *_template;
    int _startTime;
    float _origin[3];
    float _axis[3][3];
}
@end

@implementation UDScheduledEffect
@end

/// CScheduled2DEffect
typedef struct {
    float x, y, w, h;
    float color[4];
    __unsafe_unretained UDShaderParser *shader;
} UDScheduled2DEffect;

@interface UDEffectSystem () {
    UDFxHelper _fxHelper;
    // effectList: the effects (NSNull for none) and their kill times
    NSMutableArray *_effectsList;
    int _killTimes[MAX_EFFECTS];
    int _nextValidEffect;
    int _activeFx;
    UDScheduled2DEffect _2DEffects[FX_MAX_2DEFFECTS];
    NSMutableArray *_2DShaders;     // keeps the 2D effects' shaders
    int _nextFree2DEffect;
}
@property (nonatomic, readwrite) UDEffectDialect *dialect;
/// mFxSchedule, the newest first (push_front).
@property (nonatomic, strong) NSMutableArray<UDScheduledEffect *> *schedule;
/// mEffectIDs: the effects registered, by their stripped, lower-cased path
/// (NSNull for one not found).
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *effects;
/// The shaders registered, by their lower-cased name (NSNull for the default).
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *shaders;
@property (nonatomic, strong) NSMutableArray<NSString *> *mutableMessages;
@end

@implementation UDEffectSystem

- (instancetype)initWithDialect:(UDEffectDialect *)dialect media:(id<UDEffectMedia>)media {
    self = [super init];
    if (self) {
        _dialect = dialect;
        _media = media;
        _schedule = [NSMutableArray array];
        _effects = [NSMutableDictionary dictionary];
        _shaders = [NSMutableDictionary dictionary];
        _mutableMessages = [NSMutableArray array];
        _2DShaders = [NSMutableArray array];
        _effectsList = [NSMutableArray arrayWithCapacity:MAX_EFFECTS];
        for ( int i = 0; i < MAX_EFFECTS; i++ ) [_effectsList addObject:[NSNull null]];
        _countScale = 1;
        memset( &_fxHelper, 0, sizeof( _fxHelper ) );
        _fxHelper.nearCull = 16;
        _fxHelper.singlePlayerPhysics = !dialect.isMultiplayer;
        // the view: from 128 units before the origin, looking at it down −X
        _fxHelper.refdef.width = 640;
        _fxHelper.refdef.height = 480;
        _fxHelper.refdef.fovX = 90;
        _fxHelper.refdef.fovY = 73.74f;
        _fxHelper.refdef.vieworg[0] = 128;
        _fxHelper.refdef.viewaxis[0][0] = -1;
        _fxHelper.refdef.viewaxis[1][1] = -1;
        _fxHelper.refdef.viewaxis[2][2] = 1;
        [self resetWithSeed:0x89abcdef];
    }
    return self;
}

- (NSArray<NSString *> *)messages {
    return [self.mutableMessages copy];
}

- (void)print:(NSString *)message {
    if ( self.mutableMessages.count >= MAX_MESSAGES ) {
        [self.mutableMessages removeObjectAtIndex:0];
    }
    [self.mutableMessages addObject:message];
}

- (UDRefDef)refdef {
    return _fxHelper.refdef;
}

- (void)setRefdef:(UDRefDef)refdef {
    _fxHelper.refdef = refdef;
}

- (float)nearCull {
    return _fxHelper.nearCull;
}

- (void)setNearCull:(float)nearCull {
    _fxHelper.nearCull = nearCull;
}

- (int)time {
    return _fxHelper.time;
}

- (NSUInteger)activeCount {
    return (NSUInteger)_activeFx;
}

- (NSUInteger)scheduledCount {
    return self.schedule.count;
}

#pragma mark - FX_Stop, ReInit, AdjustTime

- (void)resetWithSeed:(unsigned int)seed {
    for ( int i = 0; i < MAX_EFFECTS; i++ ) _effectsList[(NSUInteger)i] = [NSNull null];
    memset( _killTimes, 0, sizeof( _killTimes ) );
    _nextValidEffect = 0;
    _activeFx = 0;
    [self.schedule removeAllObjects];
    _nextFree2DEffect = 0;
    [_2DShaders removeAllObjects];
    [self.mutableMessages removeAllObjects];
    _fxHelper.time = 0;
    _fxHelper.oldTime = 0;
    _fxHelper.frameTime = 0;
    _fxHelper.realTime = 0;
    _fxHelper.holdrand = seed;
}

- (void)adjustTime:(int)frametime {
    if ( frametime <= _fxHelper.time ) {
        // Allow no time progression when we are paused.
        _fxHelper.frameTime = 0;
        _fxHelper.realTime = 0.0f;
    } else {
        _fxHelper.oldTime = _fxHelper.time;
        _fxHelper.time = frametime;
        _fxHelper.frameTime = _fxHelper.time - _fxHelper.oldTime;

        _fxHelper.realTime = _fxHelper.frameTime * 0.001f;
    }
}

#pragma mark - Media

- (UDEffectTemplate *)effectNamed:(NSString *)name {
    if ( name.length == 0 ) return nil;
    NSString *path = [self.dialect pathOfEffectNamed:name];
    NSString *key = path.stringByDeletingPathExtension.lowercaseString;
    id known = self.effects[key];
    if ( known == nil ) {
        known = [self.media effectAtPath:path dialect:self.dialect] ?: (id)[NSNull null];
        self.effects[key] = known;
    }
    return known == [NSNull null] ? nil : known;
}

- (UDShaderParser *)shaderNamed:(NSString *)name {
    if ( name.length == 0 ) return nil;
    NSString *key = name.stringByDeletingPathExtension.lowercaseString;
    id known = self.shaders[key];
    if ( known == nil ) {
        known = [self.media shaderNamed:name] ?: (id)[NSNull null];
        self.shaders[key] = known;
    }
    return known == [NSNull null] ? nil : known;
}

/// CMediaHandles::GetHandle: one of @a names, at random; nil for none.
- (nullable NSString *)handleOf:(NSArray<NSString *> *)names {
    if ( names.count == 0 ) return nil;
    return names[(NSUInteger)UDFxIrand( &_fxHelper, 0, (int)names.count - 1 )];
}

/// CFxRange::GetVal()
static float UDGetVal( UDFxHelper *h, UDFxRange range ) {
    if ( range.min != range.max ) { return UDFxFlrand( h, range.min, range.max ); } else { return range.min; }
}

/// CFxRange::GetVal( fraction )
static float UDGetValAt( UDFxRange range, float fraction ) {
    if ( range.min != range.max ) { return range.min + fraction * ( range.max - range.min ); } else { return range.min; }
}

/// Round
static int UDRound( float value ) {
    return (int)floorf( value + 0.5f );
}

#pragma mark - PlayEffect

- (void)playEffect:(UDEffectTemplate *)fx origin:(const float *)origin forward:(const float *)forward {
    float axis[3][3];

    // Take the forward vector and create two arbitrary but perpendicular vectors
    UDQVectorCopy( forward, axis[0] );
    UDQMakeNormalVectors( forward, axis[1], axis[2] );

    [self playEffect:fx origin:origin axis:(const float (*)[3])axis];
}

- (void)playEffect:(UDEffectTemplate *)fx origin:(const float *)origin axis:(const float (*)[3])axis {
    int count = 0, delay = 0;
    float factor = 0.0f, fxscale;

    if ( fx == nil ) {
        // Now you've done it!
        [self print:@"CFxScheduler::PlayEffect called with invalid effect ID: 0"];
        return;
    }

    // Loop through the primitives and schedule each bit
    for ( UDPrimitiveTemplate *prim in fx.primitives ) {
        if ( prim.cullRange ) {
            if ( UDQDistanceSquared( origin, _fxHelper.refdef.vieworg ) > prim.cullRange ) { // cullrange gets squared on load
                // is too far away
                continue;
            }
        }

        // Scale the particles based on the countscale factor.  Never, ever scale the particles upwards, however.
        fxscale = self.countScale;
        if ( fxscale > 1.0f ) {
            fxscale = 1.0f;
        }

        // Only use scalability if there is a range
        // Temp fix until I have time to reweight all the scalability files
        if ( fabsf( prim.spawnCount.max - prim.spawnCount.min ) > 1.0f ) {
            count = UDRound( UDGetVal( &_fxHelper, prim.spawnCount ) * fxscale );
        } else {
            count = UDRound( UDGetVal( &_fxHelper, prim.spawnCount ) );
        }

        // Make sure we have at least one particle after scaling
        if ( prim.spawnCount.min >= 1.0f && count < 1 ) {
            count = 1;
        }

        if ( prim.spawnFlags & UDFxEvenDistribution ) {
            factor = fabsf( prim.spawnDelay.max - prim.spawnDelay.min ) / (float)count;
        }

        // Schedule the random number of bits
        for ( int t = 0; t < count; t++ ) {
            if ( prim.spawnFlags & UDFxEvenDistribution ) {
                delay = (int)( t * factor );
            } else {
                delay = (int)UDGetVal( &_fxHelper, prim.spawnDelay );
            }

            // if the delay is so small, we may as well just create this bit right now
            if ( delay < 1 ) {
                [self createEffect:prim origin:origin axis:axis lateTime:-delay];
            } else {
                UDScheduledEffect *sfx = [[UDScheduledEffect alloc] init];
                sfx->_startTime = _fxHelper.time + delay;
                sfx->_template = prim;
                // we aren't bolting, so make sure the spawn system knows this
                if ( origin ) {
                    UDQVectorCopy( origin, sfx->_origin );
                } else {
                    UDQVectorClear( sfx->_origin );
                }
                memcpy( sfx->_axis, axis, sizeof( sfx->_axis ) );
                [self.schedule insertObject:sfx atIndex:0];
            }
        }
    }
}

#pragma mark - AddScheduledEffects

- (void)addScheduledEffects {
    id<UDEffectScene> scene = self.scene;

    NSUInteger i = 0;
    while ( i < self.schedule.count ) {
        UDScheduledEffect *effect = self.schedule[i];
        if ( effect->_startTime <= _fxHelper.time ) {
            NSUInteger before = self.schedule.count;
            [self createEffect:effect->_template origin:effect->_origin axis:(const float (*)[3])effect->_axis
                      lateTime:_fxHelper.time - effect->_startTime];
            // what it scheduled went to the front, before it
            i += self.schedule.count - before;
            [self.schedule removeObjectAtIndex:i];
        } else {
            i++;
        }
    }

    // Add all active effects into the scene
    [self addEffects];

    // Draw2DEffects: after the scene, over it
    for ( int k = 0; k < _nextFree2DEffect; k++ ) {
        UDScheduled2DEffect *e = &_2DEffects[k];
        [scene add2DPictureX:e->x - ( e->w * 0.5f ) y:e->y - ( e->h * 0.5f ) w:e->w h:e->h color:e->color shader:e->shader];
    }
    // now that all 2D effects have been drawn we can consider the entire array to be free
    _nextFree2DEffect = 0;
    [_2DShaders removeAllObjects];
}

- (void)add2DEffectX:(float)x y:(float)y w:(float)w h:(float)h color:(const float *)color shader:(UDShaderParser *)shader {
    // need some sort of scale here because the effect was created using world units, not pixels
    float fxScale2D = 10.0f;

    if ( _nextFree2DEffect < FX_MAX_2DEFFECTS ) {
        UDScheduled2DEffect *e = &_2DEffects[_nextFree2DEffect];
        e->x = x;
        e->y = y;
        e->w = w * fxScale2D;
        e->h = h * fxScale2D;
        memcpy( e->color, color, sizeof( e->color ) );
        if ( shader ) [_2DShaders addObject:shader];
        e->shader = shader;
        _nextFree2DEffect++;
    }
}

#pragma mark - The effect list (FxUtil.cpp)

/// FX_FreeMember
- (void)freeMember:(int)index {
    UDFxEffect *effect = _effectsList[(NSUInteger)index];
    [effect die];
    _effectsList[(NSUInteger)index] = [NSNull null];

    // May as well mark this to be used next
    _nextValidEffect = index;

    _activeFx--;
}

/// FX_GetValidEffect: an unused slot.
- (int)validEffect {
    if ( _effectsList[(NSUInteger)_nextValidEffect] == [NSNull null] ) {
        return _nextValidEffect;
    }

    // Blah..plow through the list till we find something that is currently untainted
    for ( int i = 0; i < MAX_EFFECTS; i++ ) {
        if ( _effectsList[(NSUInteger)i] == [NSNull null] ) {
            return i;
        }
    }

    // report the error.
    [self print:@"FX system out of effects"];

    // Hmmm.. just trashing the first effect in the list is a poor approach
    [self freeMember:0];

    // Recursive call
    return _nextValidEffect;
}

/// FX_Add
- (void)addEffects {
    int numFx = _activeFx;  //but stop when there can't be any more left!

    for ( int i = 0; i < MAX_EFFECTS && numFx; i++ ) {
        id slot = _effectsList[(NSUInteger)i];
        if ( slot != [NSNull null] ) {
            UDFxEffect *effect = slot;
            --numFx;

            // Effect is active
            if ( _fxHelper.time > _killTimes[i] ) {
                // Clean up old effects, calling any death effects as needed
                // this flag just has to be cleared otherwise death effects might not happen correctly
                effect->_flags &= ~UDFxKillOnImpact;
                [self freeMember:i];
            } else {
                if ( [effect update] == NO ) {
                    // We've been marked for death
                    [self freeMember:i];
                    continue;
                }
            }
        }
    }
}

/// FX_AddPrimitive
- (void)addPrimitive:(UDFxEffect *)effect killTime:(int)killTime {
    int item = [self validEffect];

    _effectsList[(NSUInteger)item] = effect;
    _killTimes[item] = _fxHelper.time + killTime;

    _activeFx++;

    // Stash these in the primitive so it has easy access to the vals
    [effect setTimeStart:_fxHelper.time];
    [effect setTimeEnd:_fxHelper.time + killTime];
}

/// The parm of a group (its flags' @a shift): a wave's frequency, or a
/// time, as FX_Add* set it.
static float UDParm( UDFxHelper *h, uint32_t flags, int shift, float parm, int killTime, float current ) {
    uint32_t mask = (uint32_t)UDFxParmMask << shift;
    if ( ( flags & mask ) == ( (uint32_t)UDFxWave << shift ) ) {
        return parm * PI * 0.001f;
    } else if ( flags & mask ) {
        // parm should be a value from 0-100..
        return parm * 0.01f * killTime + h->time;
    }
    return current;
}

/// What FX_AddParticle and the others set alike: the colors, the alpha,
/// the size, the flags and the shader.
- (void)setUp:(UDFxParticle *)fx size1:(float)size1 size2:(float)size2 sizeParm:(float)sizeParm
       alpha1:(float)alpha1 alpha2:(float)alpha2 alphaParm:(float)alphaParm
         sRGB:(const float *)sRGB eRGB:(const float *)eRGB rgbParm:(float)rgbParm
     killTime:(int)killTime shader:(nullable UDShaderParser *)shader flags:(uint32_t)flags {
    // RGB----------------
    if ( sRGB ) { UDQVectorCopy( sRGB, fx->_rgbStart ); } else { UDQVectorClear( fx->_rgbStart ); }
    if ( eRGB ) { UDQVectorCopy( eRGB, fx->_rgbEnd ); } else { UDQVectorClear( fx->_rgbEnd ); }
    fx->_rgbParm = UDParm( &_fxHelper, flags, UDFxRGBShift, rgbParm, killTime, fx->_rgbParm );

    // Alpha----------------
    fx->_alphaStart = alpha1;
    fx->_alphaEnd = alpha2;
    fx->_alphaParm = UDParm( &_fxHelper, flags, UDFxAlphaShift, alphaParm, killTime, fx->_alphaParm );

    // Size----------------
    fx->_sizeStart = size1;
    fx->_refEnt.radius = size1;
    fx->_sizeEnd = size2;
    fx->_sizeParm = UDParm( &_fxHelper, flags, UDFxSizeShift, sizeParm, killTime, fx->_sizeParm );

    fx->_flags = flags;
    fx->_shader = shader;
}

#pragma mark - CreateEffect

/// GetRGB_Colors
- (void)RGBColorsOf:(UDPrimitiveTemplate *)fx start:(float *)outStartRGB end:(float *)outEndRGB {
    float percent;

    if ( fx.spawnFlags & UDFxRGBComponentInterp ) {
        percent = UDFxFlrand( &_fxHelper, 0.0f, 1.0f );

        UDQVectorSet( outStartRGB, UDGetValAt( fx.redStart, percent ), UDGetValAt( fx.greenStart, percent ), UDGetValAt( fx.blueStart, percent ) );
        UDQVectorSet( outEndRGB, UDGetValAt( fx.redEnd, percent ), UDGetValAt( fx.greenEnd, percent ), UDGetValAt( fx.blueEnd, percent ) );
    } else {
        float r = UDGetVal( &_fxHelper, fx.redStart ), g = UDGetVal( &_fxHelper, fx.greenStart ), b = UDGetVal( &_fxHelper, fx.blueStart );
        UDQVectorSet( outStartRGB, r, g, b );
        r = UDGetVal( &_fxHelper, fx.redEnd ); g = UDGetVal( &_fxHelper, fx.greenEnd ); b = UDGetVal( &_fxHelper, fx.blueEnd );
        UDQVectorSet( outEndRGB, r, g, b );
    }
}

/// Three values of ranges, in order.
- (void)values:(float *)out x:(UDFxRange)x y:(UDFxRange)y z:(UDFxRange)z {
    out[0] = UDGetVal( &_fxHelper, x );
    out[1] = UDGetVal( &_fxHelper, y );
    out[2] = UDGetVal( &_fxHelper, z );
}

- (void)createEffect:(UDPrimitiveTemplate *)fx origin:(const float *)origin axis:(const float (*)[3])axis lateTime:(int)lateTime {
    float org[3], org2[3] = { 0, 0, 0 }, temp[3],
          vel[3] = { 0, 0, 0 }, accel[3] = { 0, 0, 0 },
          sRGB[3] = { 0, 0, 0 }, eRGB[3] = { 0, 0, 0 },
          ang[3], angDelta[3],
          ax[3][3];
    float v[3];
    UDFxTrace tr;

    // We may modify the axis, so make a work copy
    memcpy( ax, axis, sizeof( ax ) );

    uint32_t flags = fx.flags;
    UDEffectPrimitiveType type = fx.type;

    if ( fx.spawnFlags & UDFxRandRotAroundFwd ) {
        UDQRotatePointAroundVector( ax[1], ax[0], axis[1], UDFxFlrand( &_fxHelper, 0.0f, 360.0f ) );
        UDQCrossProduct( ax[0], ax[1], ax[2] );
    }

    // Origin calculations
    //-------------------------------------
    [self values:v x:fx.origin1X y:fx.origin1Y z:fx.origin1Z];
    if ( ( fx.spawnFlags & UDFxCheapOrgCalc ) || ( flags & UDFxRelative ) ) {
        // let's take the easy way out
        UDQVectorCopy( v, org );
    } else {
        // time for some extra work
        UDQVectorScale( ax[0], v[0], org );
        UDQVectorMA( org, v[1], ax[1], org );
        UDQVectorMA( org, v[2], ax[2], org );
    }

    // We always add our calculated offset to the passed in origin, unless relative!
    if ( !( flags & UDFxRelative ) ) {
        UDQVectorAdd( org, origin, org );
    }

    // Now, we may need to calc a point on a sphere/ellipsoid/cylinder/disk and add that to it
    //----------------------------------------------------------------
    if ( fx.spawnFlags & UDFxOrgOnSphere ) {
        float x, y;
        float width, height;

        x = UDQ_DEG2RAD( UDFxFlrand( &_fxHelper, 0.0f, 360.0f ) );
        y = UDQ_DEG2RAD( UDFxFlrand( &_fxHelper, 0.0f, 180.0f ) );

        width = UDGetVal( &_fxHelper, fx.radius );
        height = UDGetVal( &_fxHelper, fx.height );

        // calculate point on ellipse
        UDQVectorSet( temp, sinf( x ) * width * sinf( y ), cosf( x ) * width * sinf( y ), cosf( y ) * height ); // sinx * siny, cosx * siny, cosy
        UDQVectorAdd( org, temp, org );

        if ( fx.spawnFlags & UDFxAxisFromSphere ) {
            // well, we will now override the axis at the users request
            UDQVectorNormalize2( temp, ax[0] );
            UDQMakeNormalVectors( ax[0], ax[1], ax[2] );
        }
    } else if ( fx.spawnFlags & UDFxOrgOnCylinder ) {
        float pt[3];

        // set up our point, then rotate around the current direction to.  Make unrotated cylinder centered around 0,0,0
        UDQVectorScale( ax[1], UDGetVal( &_fxHelper, fx.radius ), pt );
        float along = UDFxFlrand( &_fxHelper, -1.0f, 1.0f ) * 0.5f;
        UDQVectorMA( pt, along * UDGetVal( &_fxHelper, fx.height ), ax[0], pt );
        UDQRotatePointAroundVector( temp, ax[0], pt, UDFxFlrand( &_fxHelper, 0.0f, 360.0f ) );

        UDQVectorAdd( org, temp, org );

        if ( fx.spawnFlags & UDFxAxisFromSphere ) {
            float up[3] = { 0, 0, 1 };

            // well, we will now override the axis at the users request
            UDQVectorNormalize2( temp, ax[0] );

            if ( ax[0][2] == 1.0f ) {
                // readjust up
                UDQVectorSet( up, 0, 1, 0 );
            }

            UDQCrossProduct( up, ax[0], ax[1] );
            UDQCrossProduct( ax[0], ax[1], ax[2] );
        }
    }

    if ( type == UDEffectPrimitiveOrientedParticle ) {
        //bolted oriented particles use origin2 as an angular rotation offset...
        if ( flags & UDFxRelative ) {
            [self values:ax[0] x:fx.origin2X y:fx.origin2Y z:fx.origin2Z];
        }
    }

    // There are only a few types that really use velocity and acceleration, so do extra work for those types
    //--------------------------------------------------------------------------------------------------------
    if ( type == UDEffectPrimitiveParticle || type == UDEffectPrimitiveOrientedParticle
         || type == UDEffectPrimitiveTail || type == UDEffectPrimitiveEmitter ) {
        // Velocity calculations
        //-------------------------------------
        [self values:v x:fx.velX y:fx.velY z:fx.velZ];
        if ( ( fx.spawnFlags & UDFxVelIsAbsolute ) || ( flags & UDFxRelative ) ) {
            UDQVectorCopy( v, vel );
        } else {
            // bah, do some extra work to coerce it
            UDQVectorScale( ax[0], v[0], vel );
            UDQVectorMA( vel, v[1], ax[1], vel );
            UDQVectorMA( vel, v[2], ax[2], vel );
        }

        // (FX_AFFECTED_BY_WIND: commented out in the game)

        // Acceleration calculations
        //-------------------------------------
        [self values:v x:fx.accelX y:fx.accelY z:fx.accelZ];
        if ( ( fx.spawnFlags & UDFxAccelIsAbsolute ) || ( flags & UDFxRelative ) ) {
            UDQVectorCopy( v, accel );
        } else {
            UDQVectorScale( ax[0], v[0], accel );
            UDQVectorMA( accel, v[1], ax[1], accel );
            UDQVectorMA( accel, v[2], ax[2], accel );
        }

        // Gravity is completely decoupled from acceleration since it is __always__ absolute
        // NOTE: I only effect Z ( up/down in the Quake world )
        accel[2] += UDGetVal( &_fxHelper, fx.gravity );

        // There may be a lag between when the effect should be created and when it actually gets created.
        //  Since we know what the discrepancy is, we can attempt to compensate...
        if ( lateTime > 0 ) {
            // Calc the time differences
            float ftime = lateTime * 0.001f;
            float time2 = ftime * ftime * 0.5f;

            UDQVectorMA( vel, ftime, accel, vel );

            // Predict the new position
            for ( int i = 0 ; i < 3 ; i++ ) {
                org[i] = org[i] + ftime * vel[i] + time2 * vel[i];
            }
        }
    } // end moving types

    // Line type primitives work with an origin2, so do the extra work for them
    //--------------------------------------------------------------------------
    if ( type == UDEffectPrimitiveLine || type == UDEffectPrimitiveElectricity ) {
        // We may have to do a trace to find our endpoint
        if ( fx.spawnFlags & UDFxOrg2FromTrace ) {
            UDQVectorMA( org, UDFxMaxTraceDistance, ax[0], temp );

            if ( fx.spawnFlags & UDFxOrg2IsOffset ) {
                // add a random flair to the endpoint...note: org2 will have to be pretty large to affect this much
                // we also do this pre-trace as opposed to post trace since we may have to render an impact effect
                //  and we will want the normal at the exact endpos...
                [self values:v x:fx.origin2X y:fx.origin2Y z:fx.origin2Z];
                if ( ( fx.spawnFlags & UDFxCheapOrg2Calc ) || ( flags & UDFxRelative ) ) {
                    UDQVectorCopy( v, org2 );
                    UDQVectorAdd( org2, temp, temp );
                } else {
                    // I can only imagine a few cases where you might want to do this...
                    UDQVectorMA( temp, v[0], ax[0], temp );
                    UDQVectorMA( temp, v[1], ax[1], temp );
                    UDQVectorMA( temp, v[2], ax[2], temp );
                }
            }

            [self trace:&tr start:org mins:NULL maxs:NULL end:temp];

            UDQVectorCopy( tr.endpos, org2 );

            if ( fx.spawnFlags & UDFxTraceImpactFx ) {
                [self playEffect:[self effectNamed:[self handleOf:fx.impactFx]] origin:org2 forward:tr.normal];
            }
        } else {
            [self values:v x:fx.origin2X y:fx.origin2Y z:fx.origin2Z];
            if ( ( fx.spawnFlags & UDFxCheapOrg2Calc ) || ( flags & UDFxRelative ) ) {
                UDQVectorCopy( v, org2 );
            } else {
                UDQVectorScale( ax[0], v[0], org2 );
                UDQVectorMA( org2, v[1], ax[1], org2 );
                UDQVectorMA( org2, v[2], ax[2], org2 );
            }
            if ( !( flags & UDFxRelative ) ) {
                UDQVectorAdd( org2, origin, org2 );
            }
        }
    } // end special org2 types

    // handle RGB color, but only for types that will use it
    //---------------------------------------------------------------------------
    if ( type != UDEffectPrimitiveSound && type != UDEffectPrimitiveFxRunner && type != UDEffectPrimitiveCameraShake ) {
        [self RGBColorsOf:fx start:sRGB end:eRGB];
    }

    // Now create the appropriate effect entity
    //------------------------
    switch ( type ) {
        case UDEffectPrimitiveParticle:
        case UDEffectPrimitiveOrientedParticle: {
            if ( _fxHelper.frameTime < 1 ) break;   // disallow adding effects when the system is paused
            UDFxParticle *p = type == UDEffectPrimitiveParticle
                ? [[UDFxParticle alloc] initWithSystem:self helper:&_fxHelper]
                : [[UDFxOrientedParticle alloc] initWithSystem:self helper:&_fxHelper];
            [p setOrigin1:org];
            if ( type == UDEffectPrimitiveOrientedParticle ) {
                UDQVectorCopy( ax[0], ( (UDFxOrientedParticle *)p )->_normal );
            }
            UDQVectorCopy( vel, p->_vel );
            UDQVectorCopy( accel, p->_accel );
            float size1 = UDGetVal( &_fxHelper, fx.sizeStart ), size2 = UDGetVal( &_fxHelper, fx.sizeEnd ), sizeParm = UDGetVal( &_fxHelper, fx.sizeParm );
            float alpha1 = UDGetVal( &_fxHelper, fx.alphaStart ), alpha2 = UDGetVal( &_fxHelper, fx.alphaEnd ), alphaParm = UDGetVal( &_fxHelper, fx.alphaParm );
            float rgbParm = UDGetVal( &_fxHelper, fx.rgbParm );
            float rotation = UDGetVal( &_fxHelper, fx.rotation ), rotationDelta = UDGetVal( &_fxHelper, fx.rotationDelta );
            float elasticity = UDGetVal( &_fxHelper, fx.elasticity );
            UDEffectTemplate *deathFx = [self effectNamed:[self handleOf:fx.deathFx]];
            UDEffectTemplate *impactFx = [self effectNamed:[self handleOf:fx.impactFx]];
            int killTime = (int)UDGetVal( &_fxHelper, fx.life );
            UDShaderParser *shader = [self shaderNamed:[self handleOf:fx.media]];
            [self setUp:p size1:size1 size2:size2 sizeParm:sizeParm alpha1:alpha1 alpha2:alpha2 alphaParm:alphaParm
                   sRGB:sRGB eRGB:eRGB rgbParm:rgbParm killTime:killTime shader:shader flags:flags];
            p->_refEnt.rotation = rotation;
            p->_rotationDelta = rotationDelta;
            p->_elasticity = elasticity;
            float min[3] = { fx.minX, fx.minY, fx.minZ }, max[3] = { fx.maxX, fx.maxY, fx.maxZ };
            [p setMin:min];
            [p setMax:max];
            p->_deathFx = deathFx;
            p->_impactFx = impactFx;
            if ( type == UDEffectPrimitiveParticle ) {
                [p initialize];
            }
            [self addPrimitive:p killTime:killTime];
            break;
        }
        case UDEffectPrimitiveLine:
        case UDEffectPrimitiveElectricity: {
            if ( _fxHelper.frameTime < 1 ) break;   // disallow adding new effects when the system is paused
            UDFxLine *l = type == UDEffectPrimitiveLine
                ? [[UDFxLine alloc] initWithSystem:self helper:&_fxHelper]
                : [[UDFxElectricity alloc] initWithSystem:self helper:&_fxHelper];
            [l setOrigin1:org];
            UDQVectorCopy( org2, l->_origin2 );
            float size1 = UDGetVal( &_fxHelper, fx.sizeStart ), size2 = UDGetVal( &_fxHelper, fx.sizeEnd ), sizeParm = UDGetVal( &_fxHelper, fx.sizeParm );
            float alpha1 = UDGetVal( &_fxHelper, fx.alphaStart ), alpha2 = UDGetVal( &_fxHelper, fx.alphaEnd ), alphaParm = UDGetVal( &_fxHelper, fx.alphaParm );
            float rgbParm = UDGetVal( &_fxHelper, fx.rgbParm );
            float chaos = type == UDEffectPrimitiveElectricity ? UDGetVal( &_fxHelper, fx.elasticity ) : 0;
            int killTime = (int)UDGetVal( &_fxHelper, fx.life );
            UDShaderParser *shader = [self shaderNamed:[self handleOf:fx.media]];
            [self setUp:l size1:size1 size2:size2 sizeParm:sizeParm alpha1:alpha1 alpha2:alpha2 alphaParm:alphaParm
                   sRGB:sRGB eRGB:eRGB rgbParm:rgbParm killTime:killTime shader:shader flags:flags];
            l->_refEnt.shaderTexCoord[0] = 1.0f;
            l->_refEnt.shaderTexCoord[1] = 1.0f;
            if ( type == UDEffectPrimitiveElectricity ) {
                ( (UDFxElectricity *)l )->_chaos = chaos;
            }
            [self addPrimitive:l killTime:killTime];
            if ( type == UDEffectPrimitiveElectricity ) {
                [(UDFxElectricity *)l initializeBolt];
            }
            break;
        }
        case UDEffectPrimitiveTail: {
            if ( _fxHelper.frameTime < 1 ) break;   // disallow adding effects when the system is paused
            UDFxTail *t = [[UDFxTail alloc] initWithSystem:self helper:&_fxHelper];
            [t setOrigin1:org];
            UDQVectorCopy( vel, t->_vel );
            UDQVectorCopy( accel, t->_accel );
            float size1 = UDGetVal( &_fxHelper, fx.sizeStart ), size2 = UDGetVal( &_fxHelper, fx.sizeEnd ), sizeParm = UDGetVal( &_fxHelper, fx.sizeParm );
            float length1 = UDGetVal( &_fxHelper, fx.lengthStart ), length2 = UDGetVal( &_fxHelper, fx.lengthEnd ), lengthParm = UDGetVal( &_fxHelper, fx.lengthParm );
            float alpha1 = UDGetVal( &_fxHelper, fx.alphaStart ), alpha2 = UDGetVal( &_fxHelper, fx.alphaEnd ), alphaParm = UDGetVal( &_fxHelper, fx.alphaParm );
            float rgbParm = UDGetVal( &_fxHelper, fx.rgbParm );
            float elasticity = UDGetVal( &_fxHelper, fx.elasticity );
            UDEffectTemplate *deathFx = [self effectNamed:[self handleOf:fx.deathFx]];
            UDEffectTemplate *impactFx = [self effectNamed:[self handleOf:fx.impactFx]];
            int killTime = (int)UDGetVal( &_fxHelper, fx.life );
            UDShaderParser *shader = [self shaderNamed:[self handleOf:fx.media]];
            [self setUp:t size1:size1 size2:size2 sizeParm:sizeParm alpha1:alpha1 alpha2:alpha2 alphaParm:alphaParm
                   sRGB:sRGB eRGB:eRGB rgbParm:rgbParm killTime:killTime shader:shader flags:flags];
            // Length----------------
            t->_lengthStart = length1;
            t->_lengthEnd = length2;
            t->_lengthParm = UDParm( &_fxHelper, flags, UDFxLengthShift, lengthParm, killTime, t->_lengthParm );
            t->_elasticity = elasticity;
            float min[3] = { fx.minX, fx.minY, fx.minZ }, max[3] = { fx.maxX, fx.maxY, fx.maxZ };
            [t setMin:min];
            [t setMax:max];
            t->_refEnt.shaderTexCoord[0] = 1.0f;
            t->_refEnt.shaderTexCoord[1] = 1.0f;
            t->_deathFx = deathFx;
            t->_impactFx = impactFx;
            [self addPrimitive:t killTime:killTime];
            break;
        }
        case UDEffectPrimitiveCylinder: {
            if ( _fxHelper.frameTime < 1 ) break;   // disallow adding new effects when the system is paused
            UDFxCylinder *c = [[UDFxCylinder alloc] initWithSystem:self helper:&_fxHelper];
            [c setOrigin1:org];
            c->_traceEnd = ( fx.spawnFlags & UDFxOrg2FromTrace ) != 0;
            UDQVectorCopy( ax[0], c->_refEnt.axis[0] );     // SetNormal
            float size1s = UDGetVal( &_fxHelper, fx.sizeStart ), size1e = UDGetVal( &_fxHelper, fx.sizeEnd ), size1Parm = UDGetVal( &_fxHelper, fx.sizeParm );
            float size2s = UDGetVal( &_fxHelper, fx.size2Start ), size2e = UDGetVal( &_fxHelper, fx.size2End ), size2Parm = UDGetVal( &_fxHelper, fx.size2Parm );
            float length1 = UDGetVal( &_fxHelper, fx.lengthStart ), length2 = UDGetVal( &_fxHelper, fx.lengthEnd ), lengthParm = UDGetVal( &_fxHelper, fx.lengthParm );
            float alpha1 = UDGetVal( &_fxHelper, fx.alphaStart ), alpha2 = UDGetVal( &_fxHelper, fx.alphaEnd ), alphaParm = UDGetVal( &_fxHelper, fx.alphaParm );
            float rgbParm = UDGetVal( &_fxHelper, fx.rgbParm );
            int killTime = (int)UDGetVal( &_fxHelper, fx.life );
            UDShaderParser *shader = [self shaderNamed:[self handleOf:fx.media]];
            [self setUp:c size1:size1s size2:size1e sizeParm:size1Parm alpha1:alpha1 alpha2:alpha2 alphaParm:alphaParm
                   sRGB:sRGB eRGB:eRGB rgbParm:rgbParm killTime:killTime shader:shader flags:flags];
            // Size2----------------
            c->_size2Start = size2s;
            c->_size2End = size2e;
            c->_size2Parm = UDParm( &_fxHelper, flags, UDFxSize2Shift, size2Parm, killTime, c->_size2Parm );
            // Length1---------------
            c->_lengthStart = length1;
            c->_lengthEnd = length2;
            c->_lengthParm = UDParm( &_fxHelper, flags, UDFxLengthShift, lengthParm, killTime, c->_lengthParm );
            [self addPrimitive:c killTime:killTime];
            break;
        }
        case UDEffectPrimitiveEmitter: {
            if ( _fxHelper.frameTime < 1 ) break;   // disallow adding effects when the system is paused
            // for chunk angles, you don't really need much control over the end result...you just want variation..
            [self values:ang x:fx.angle1 y:fx.angle2 z:fx.angle3];
            UDQVectorToAngles( ax[0], temp );
            UDQVectorAdd( ang, temp, ang );
            [self values:angDelta x:fx.angle1Delta y:fx.angle2Delta z:fx.angle3Delta];
            NSString *emitterModel = [self handleOf:fx.media];

            UDFxEmitter *e = [[UDFxEmitter alloc] initWithSystem:self helper:&_fxHelper];
            [e setOrigin1:org];
            UDQVectorCopy( vel, e->_vel );
            UDQVectorCopy( accel, e->_accel );
            float size1 = UDGetVal( &_fxHelper, fx.sizeStart ), size2 = UDGetVal( &_fxHelper, fx.sizeEnd ), sizeParm = UDGetVal( &_fxHelper, fx.sizeParm );
            float alpha1 = UDGetVal( &_fxHelper, fx.alphaStart ), alpha2 = UDGetVal( &_fxHelper, fx.alphaEnd ), alphaParm = UDGetVal( &_fxHelper, fx.alphaParm );
            float rgbParm = UDGetVal( &_fxHelper, fx.rgbParm );
            float elasticity = UDGetVal( &_fxHelper, fx.elasticity );
            UDEffectTemplate *deathFx = [self effectNamed:[self handleOf:fx.deathFx]];
            UDEffectTemplate *impactFx = [self effectNamed:[self handleOf:fx.impactFx]];
            UDEffectTemplate *emitterFx = [self effectNamed:[self handleOf:fx.emitterFx]];
            float density = UDGetVal( &_fxHelper, fx.density ), variance = UDGetVal( &_fxHelper, fx.variance );
            int killTime = (int)UDGetVal( &_fxHelper, fx.life );
            [self setUp:e size1:size1 size2:size2 sizeParm:sizeParm alpha1:alpha1 alpha2:alpha2 alphaParm:alphaParm
                   sRGB:sRGB eRGB:eRGB rgbParm:rgbParm killTime:killTime shader:nil flags:flags];
            UDQVectorCopy( ang, e->_angles );
            UDQVectorCopy( angDelta, e->_angleDelta );
            e->_model = emitterModel;
            e->_elasticity = elasticity;
            float min[3] = { fx.minX, fx.minY, fx.minZ }, max[3] = { fx.maxX, fx.maxY, fx.maxZ };
            [e setMin:min];
            [e setMax:max];
            e->_deathFx = deathFx;
            e->_impactFx = impactFx;
            e->_emitterFx = emitterFx;
            e->_density = density;
            e->_variance = variance;
            e->_oldTime = _fxHelper.time;
            UDQVectorCopy( org, e->_lastOrigin );
            UDQVectorCopy( vel, e->_oldVelocity );
            [self addPrimitive:e killTime:killTime];
            break;
        }
        case UDEffectPrimitiveDecal: {
            UDShaderParser *shader = [self shaderNamed:[self handleOf:fx.media]];
            float rotation = UDGetVal( &_fxHelper, fx.rotation );
            float alpha = UDGetVal( &_fxHelper, fx.alphaStart );
            float size = UDGetVal( &_fxHelper, fx.sizeStart );
            [self.world addDecal:shader origin:org dir:ax[0] orientation:rotation red:sRGB[0] green:sRGB[1] blue:sRGB[2]
                           alpha:alpha alphaFade:YES radius:size temporary:NO];
            // (FX_GHOUL2_DECALS: on ghoul2 models, of which there are none here)
            break;
        }
        case UDEffectPrimitiveSound: {
            NSString *sound = [self handleOf:fx.media];
            if ( sound ) {
                [self.scene playSound:sound at:org volume:-1 radius:-1];
            }
            break;
        }
        case UDEffectPrimitiveFxRunner:
            [self playEffect:[self effectNamed:[self handleOf:fx.playFx]] origin:org axis:(const float (*)[3])ax];
            break;
        case UDEffectPrimitiveLight: {
            if ( _fxHelper.frameTime < 1 ) break;   // disallow adding effects when the system is paused
            UDFxLight *light = [[UDFxLight alloc] initWithSystem:self helper:&_fxHelper];
            [light setOrigin1:org];
            float size1 = UDGetVal( &_fxHelper, fx.sizeStart ), size2 = UDGetVal( &_fxHelper, fx.sizeEnd ), sizeParm = UDGetVal( &_fxHelper, fx.sizeParm );
            float rgbParm = UDGetVal( &_fxHelper, fx.rgbParm );
            int killTime = (int)UDGetVal( &_fxHelper, fx.life );
            // RGB----------------
            UDQVectorCopy( sRGB, light->_rgbStart );
            UDQVectorCopy( eRGB, light->_rgbEnd );
            light->_rgbParm = UDParm( &_fxHelper, flags, UDFxRGBShift, rgbParm, killTime, light->_rgbParm );
            // Size----------------
            light->_sizeStart = size1;
            light->_sizeEnd = size2;
            light->_sizeParm = UDParm( &_fxHelper, flags, UDFxSizeShift, sizeParm, killTime, light->_sizeParm );
            light->_flags = flags;
            [self addPrimitive:light killTime:killTime];
            break;
        }
        case UDEffectPrimitiveCameraShake: {
            // It calculates how intense the shake should be based on how close you are to the origin you pass in here
            //  elasticity is actually the intensity...radius is the distance in which the shake will have some effect
            //  life is how long the effect lasts.
            float intensity = UDGetVal( &_fxHelper, fx.elasticity );
            float radius = UDGetVal( &_fxHelper, fx.radius );
            float life = UDGetVal( &_fxHelper, fx.life );
            [self.scene shakeCameraAt:org intensity:intensity radius:(int)radius time:(int)life];
            break;
        }
        case UDEffectPrimitiveScreenFlash: {
            if ( _fxHelper.frameTime < 1 ) break;   // disallow adding new effects when the system is paused
            UDShaderParser *shader = [self shaderNamed:[self handleOf:fx.media]];
            float size1 = UDGetVal( &_fxHelper, fx.sizeStart ), size2 = UDGetVal( &_fxHelper, fx.sizeEnd ), sizeParm = UDGetVal( &_fxHelper, fx.sizeParm );
            float alpha1 = UDGetVal( &_fxHelper, fx.alphaStart ), alpha2 = UDGetVal( &_fxHelper, fx.alphaEnd ), alphaParm = UDGetVal( &_fxHelper, fx.alphaParm );
            float rgbParm = UDGetVal( &_fxHelper, fx.rgbParm );
            int killTime = (int)UDGetVal( &_fxHelper, fx.life );
            if ( !shader ) {
                //yeah..this is bad, I guess, but SP seems to handle it by not drawing the flash, so I will too.
                break;
            }
            UDFxFlash *f = [[UDFxFlash alloc] initWithSystem:self helper:&_fxHelper];
            [f setOrigin1:org];
            [self setUp:f size1:size1 size2:size2 sizeParm:sizeParm alpha1:alpha1 alpha2:alpha2 alphaParm:alphaParm
                   sRGB:sRGB eRGB:eRGB rgbParm:rgbParm killTime:killTime shader:shader flags:flags];
            [f initialize];
            [self addPrimitive:f killTime:killTime];
            break;
        }
        default:
            break;
    }
}

#pragma mark - What SFxHelper does for the primitives

- (void)addFxToScene:(UDFxEffect *)effect {
    id<UDEffectScene> scene = self.scene;
    if ( scene == nil ) return;
    UDRefEntity entity = effect->_refEnt;
    entity.customShader = effect->_shader;
    [scene addRefEntity:&entity model:effect->_model];
}

- (void)addLightAt:(const float *)origin radius:(float)radius red:(float)red green:(float)green blue:(float)blue {
    [self.scene addLightAt:origin radius:radius red:red green:green blue:blue];
}

- (BOOL)isSolidAt:(const float *)point {
    id<UDEffectWorld> world = self.world;
    return world != nil && [world isSolidAt:point];
}

- (void)trace:(UDFxTrace *)trace start:(const float *)start mins:(const float *)mins maxs:(const float *)maxs end:(const float *)end {
    memset( trace, 0, sizeof( *trace ) );
    trace->fraction = 1;
    UDQVectorCopy( end, trace->endpos );
    id<UDEffectWorld> world = self.world;
    if ( world == nil ) return;
    [world traceFrom:start to:end mins:mins maxs:maxs fraction:&trace->fraction endpos:trace->endpos normal:trace->normal
          startsolid:&trace->startsolid allsolid:&trace->allsolid];
}

@end

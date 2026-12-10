/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectPrimitives.m — OpenJK's codemp/client/FxPrimitives.cpp, ported,
 * and q_math.c's flrand and irand. An effect bolted to a model
 * (FX_RELATIVE: a ghoul2 bolt) has nothing to be bolted to here: it dies
 * at its first update, as the game's does when its bolt is no longer
 * valid.
 */

#import "UDEffectPrimitives.h"
#import "UDEffectSystem.h"
#import "UDEffectDialect.h"
#import "UDQMath.h"

#define QRAND_MAX 32768

float UDFxFlrand(UDFxHelper *helper, float min, float max) {
    float result;

    helper->holdrand = ( helper->holdrand * 214013u ) + 2531011u;
    result = (float)( helper->holdrand >> 17 );                     // 0 - 32767 range
    result = ( ( result * ( max - min ) ) / (float)QRAND_MAX ) + min;

    return result;
}

int UDFxIrand(UDFxHelper *helper, int min, int max) {
    int result;

    max++;
    helper->holdrand = ( helper->holdrand * 214013u ) + 2531011u;
    result = (int)( helper->holdrand >> 17 );
    result = ( ( result * ( max - min ) ) >> 15 ) + min;

    return result;
}

static float UDClampf( float min, float max, float value ) {
    if ( value < min ) return min;
    if ( value > max ) return max;
    return value;
}

/// ClampRGB
static void UDClampRGB( const float in[3], unsigned char *out ) {
    int r;

    for ( int i = 0; i < 3; i++ ) {
        r = (int)( in[i] * 255.0f );    // Q_ftol

        if ( r < 0 )
            r = 0;
        else if ( r > 255 )
            r = 255;

        out[i] = (unsigned char)r;
    }
}

/// The perc of UpdateSize, UpdateRGB, UpdateLength and UpdateSize2: how
/// far toward the start a value is, by its flags (@a linear and @a mask,
/// shifted to its group) and @a parm.
static float UDPercent( UDFxHelper *h, uint32_t flags, int shift, float parm, int timeStart, int timeEnd, BOOL rand ) {
    // completely biased towards start if it doesn't get overridden
    float perc1 = 1.0f, perc2 = 1.0f;
    uint32_t linear = (uint32_t)UDFxLinear << shift;
    uint32_t parmMask = (uint32_t)UDFxParmMask << shift;

    if ( flags & linear ) {
        // calculate element biasing
        perc1 = 1.0f - (float)( h->time - timeStart ) / (float)( timeEnd - timeStart );
    }

    // We can combine FX_LINEAR with _either_ FX_NONLINEAR, FX_WAVE, or FX_CLAMP
    if ( ( flags & parmMask ) == ( (uint32_t)UDFxNonLinear << shift ) ) {
        if ( h->time > parm ) {
            // get percent done, using parm as the start of the non-linear fade
            perc2 = 1.0f - (float)( h->time - parm ) / (float)( timeEnd - parm );
        }

        if ( flags & linear ) {
            // do an even blend
            perc1 = perc1 * 0.5f + perc2 * 0.5f;
        } else {
            // just copy it over...sigh
            perc1 = perc2;
        }
    } else if ( ( flags & parmMask ) == ( (uint32_t)UDFxWave << shift ) ) {
        // wave gen, with parm being the frequency multiplier
        perc1 = perc1 * cosf( ( h->time - timeStart ) * parm );
    } else if ( ( flags & parmMask ) == ( (uint32_t)UDFxClamp << shift ) ) {
        if ( h->time < parm ) {
            // get percent done, using parm as the start of the non-linear fade
            perc2 = (float)( parm - h->time ) / (float)( parm - timeStart );
        } else {
            perc2 = 0.0f; // make it full size??
        }

        if ( flags & linear ) {
            // do an even blend
            perc1 = perc1 * 0.5f + perc2 * 0.5f;
        } else {
            // just copy it over...sigh
            perc1 = perc2;
        }
    }

    // If needed, RAND can coexist with linear and either non-linear or wave.
    if ( rand && ( flags & ( (uint32_t)UDFxRand << shift ) ) ) {
        // Random simply modulates the existing value
        perc1 = UDFxFlrand( h, 0.0f, perc1 );
    }
    return perc1;
}

#pragma mark - CEffect

@implementation UDFxEffect

- (instancetype)initWithSystem:(UDEffectSystem *)system helper:(UDFxHelper *)helper {
    self = [super init];
    if (self) {
        _system = system;
        _helper = helper;
        memset( &_refEnt, 0, sizeof( _refEnt ) );
    }
    return self;
}

- (void)die {
}

- (BOOL)update {
    return YES;
}

- (void)draw {
}

- (void)setTimeStart:(int)time {
    _timeStart = time;
    if ( _flags & UDFxSetShaderTime ) {
        _refEnt.shaderTime = time * 0.001f;
    }
}

- (void)setTimeEnd:(int)time {
    _timeEnd = time;
}

- (void)setOrigin1:(const float *)origin {
    if ( origin ) { UDQVectorCopy( origin, _origin1 ); } else { UDQVectorClear( _origin1 ); }
}

- (void)setMin:(const float *)min {
    if ( min ) { UDQVectorCopy( min, _min ); } else { UDQVectorClear( _min ); }
}

- (void)setMax:(const float *)max {
    if ( max ) { UDQVectorCopy( max, _max ); } else { UDQVectorClear( _max ); }
}

@end

#pragma mark - CParticle

@implementation UDFxParticle

- (instancetype)initWithSystem:(UDEffectSystem *)system helper:(UDFxHelper *)helper {
    self = [super initWithSystem:system helper:helper];
    if (self) {
        _refEnt.reType = UDRefEntitySprite;
    }
    return self;
}

- (void)initialize {
    _refEnt.radius = 0.0f;

    if ( _flags & UDFxPlayerView ) {
        _origin1[0] = UDFxIrand( _helper, 0, 639 );
        _origin1[1] = UDFxIrand( _helper, 0, 479 );
    }
}

- (void)die {
    if ( ( _flags & UDFxDeathRunsFx ) && !( _flags & UDFxKillOnImpact ) ) {
        float norm[3];

        // Man, this just seems so, like, uncool and stuff...
        float x = UDFxFlrand( _helper, -1.0f, 1.0f );
        float y = UDFxFlrand( _helper, -1.0f, 1.0f );
        float z = UDFxFlrand( _helper, -1.0f, 1.0f );
        UDQVectorSet( norm, x, y, z );
        UDQVectorNormalize( norm );

        [_system playEffect:_deathFx origin:_origin1 forward:norm];
    }
}

- (BOOL)cull {
    float dir[3];

    if ( _flags & UDFxPlayerView ) {
        // this will be drawn as a 2D effect so don't cull it
        return NO;
    }

    // Get the direction to the view
    UDQVectorSubtract( _origin1, _helper->refdef.vieworg, dir );

    // Check if it's behind the viewer
    if ( UDQDotProduct( _helper->refdef.viewaxis[0], dir ) < 0 ) {
        return YES;
    }

    // don't cull if this is hacked to show up close to the inview wpn
    if ( _flags & UDFxDepthHack ) {
        return NO;
    }

    // Can't be too close
    float len = UDQVectorLengthSquared( dir );
    if ( len < _helper->nearCull ) {
        return YES;
    }

    return NO;
}

- (void)draw {
    if ( _flags & UDFxDepthHack ) {
        // Not sure if first person needs to be set, but it can't hurt?
        _refEnt.renderfx |= UDRenderFxDepthHack;
    }

    if ( _flags & UDFxPlayerView ) {
        float color[4];

        color[0] = _refEnt.shaderRGBA[0] / 255.0f;
        color[1] = _refEnt.shaderRGBA[1] / 255.0f;
        color[2] = _refEnt.shaderRGBA[2] / 255.0f;
        color[3] = _refEnt.shaderRGBA[3] / 255.0f;

        // add this 2D effect to the proper list. it will get drawn after the trap->RenderScene call
        [_system add2DEffectX:_origin1[0] y:_origin1[1] w:_refEnt.radius h:_refEnt.radius color:color shader:_shader];
    } else {
        // Add our refEntity to the scene
        UDQVectorCopy( _origin1, _refEnt.origin );
        [_system addFxToScene:self];
    }
}

/// The bolt's place and axis: there is none here (FX_RELATIVE dies).
- (BOOL)updateRelative {
    return NO;
}

- (BOOL)update {
    // Game pausing can cause dumb time things to happen, so kill the effect in this instance
    if ( _timeStart > _helper->time ) {
        return NO;
    }

    if ( _flags & UDFxRelative ) {
        // the thing we are bolted to is no longer valid, so we may as well just die.
        return NO;
    } else if ( ( _timeStart < _helper->time ) && [self updateOrigin] == NO ) {
        // we are marked for death
        return NO;
    }

    if ( ![self cull] ) {
        // Only update these if the thing is visible.
        [self updateSize];
        [self updateRGB];
        [self updateAlpha];
        [self updateRotation];

        [self draw];
    }

    return YES;
}

/// Single player's CParticle::UpdateOrigin (code/cgame/FxPrimitives.cpp,
/// fx_expensivePhysics 1): a trace when the new place is in the world, or
/// always for expensive physics.
- (BOOL)updateOriginAsSinglePlayer {
    float new_origin[3];

    // UpdateVelocity
    UDQVectorMA( _vel, _helper->realTime, _accel, _vel );

    // Predict the new position
    new_origin[0] = _origin1[0] + _helper->realTime * _vel[0];
    new_origin[1] = _origin1[1] + _helper->realTime * _vel[1];
    new_origin[2] = _origin1[2] + _helper->realTime * _vel[2];

    // Only perform physics if this object is tagged to do so
    if ( _flags & UDFxApplyPhysics ) {
        BOOL solid;

        if ( _flags & UDFxExpensivePhysics ) {
            solid = YES; // by setting this to true, we force a real trace to happen
        } else {
            // if this returns solid, we need to do a trace
            solid = [_system isSolidAt:new_origin];
        }

        if ( solid ) {
            UDFxTrace trace;
            float dot;

            if ( _flags & UDFxUseBBox ) {
                [_system trace:&trace start:_origin1 mins:_min maxs:_max end:new_origin];
            } else {
                [_system trace:&trace start:_origin1 mins:NULL maxs:NULL end:new_origin];
            }

            // Hit something
            if ( trace.fraction < 1.0f ) {
                if ( _flags & UDFxImpactRunsFx ) {
                    [_system playEffect:_impactFx origin:trace.endpos forward:trace.normal];
                }

                if ( _flags & UDFxKillOnImpact ) {
                    // time to die
                    return NO;
                }

                UDQVectorMA( _vel, _helper->realTime * trace.fraction, _accel, _vel );

                dot = UDQDotProduct( _vel, trace.normal );

                UDQVectorMA( _vel, -2 * dot, trace.normal, _vel );

                UDQVectorScale( _vel, _elasticity, _vel );

                // If the velocity is too low, make it stop moving, rotating, and turn off physics to avoid
                //  doing expensive operations when they aren't needed
                if ( trace.normal[2] > 0 && _vel[2] < 4 ) {
                    UDQVectorClear( _vel );
                    UDQVectorClear( _accel );

                    _flags &= ~( UDFxApplyPhysics | UDFxImpactRunsFx );
                }

                // Set the origin to the exact impact point
                UDQVectorCopy( trace.endpos, _origin1 );
                return YES;
            }
        }
    }

    // No physics were done to this object, move it
    UDQVectorCopy( new_origin, _origin1 );

    return YES;
}

- (BOOL)updateOrigin {
    float new_origin[3];

    if ( _helper->singlePlayerPhysics && !( _flags & UDFxPlayerView ) ) {
        return [self updateOriginAsSinglePlayer];
    }

    UDQVectorMA( _vel, _helper->realTime, _accel, _vel );

    // Predict the new position
    new_origin[0] = _origin1[0] + ( _helper->realTime * _vel[0] );
    new_origin[1] = _origin1[1] + ( _helper->realTime * _vel[1] );
    new_origin[2] = _origin1[2] + ( _helper->realTime * _vel[2] );

    // Only perform physics if this object is tagged to do so
    if ( ( _flags & UDFxApplyPhysics ) && !( _flags & UDFxPlayerView ) ) {
        if ( _flags & UDFxExpensivePhysics ) {
            UDFxTrace trace;
            float dot;

            if ( _flags & UDFxUseBBox ) {
                [_system trace:&trace start:_origin1 mins:_min maxs:_max end:new_origin];
            } else {
                [_system trace:&trace start:_origin1 mins:NULL maxs:NULL end:new_origin];
            }

            // Hit something
            if ( trace.startsolid || trace.allsolid ) {
                UDQVectorClear( _vel );
                UDQVectorClear( _accel );

                if ( ( _flags & UDFxGhoul2Trace ) && ( _flags & UDFxImpactRunsFx ) ) {
                    static const float bsNormal[3] = { 0, 1, 0 };
                    [_system playEffect:_impactFx origin:trace.endpos forward:bsNormal];
                }

                _flags &= ~( UDFxApplyPhysics | UDFxImpactRunsFx );

                return YES;
            } else if ( trace.fraction < 1.0f ) {
                if ( _flags & UDFxImpactRunsFx ) {
                    [_system playEffect:_impactFx origin:trace.endpos forward:trace.normal];
                }

                // may need to interact with the material type we hit
                // (CFxScheduler::MaterialImpact: commented out in the game)

                if ( _flags & UDFxKillOnImpact ) {
                    // time to die
                    return NO;
                }

                UDQVectorMA( _vel, _helper->realTime * trace.fraction, _accel, _vel );

                dot = UDQDotProduct( _vel, trace.normal );

                UDQVectorMA( _vel, -2.0f * dot, trace.normal, _vel );

                UDQVectorScale( _vel, _elasticity, _vel );
                _elasticity *= 0.5f;

                // If the velocity is too low, make it stop moving, rotating, and turn off physics to avoid
                //  doing expensive operations when they aren't needed
                if ( UDQVectorLengthSquared( _vel ) < 100.0f ) {
                    UDQVectorClear( _vel );
                    UDQVectorClear( _accel );

                    _flags &= ~( UDFxApplyPhysics | UDFxImpactRunsFx );
                }

                // Set the origin to the exact impact point
                UDQVectorMA( trace.endpos, 1.0f, trace.normal, _origin1 );
                return YES;
            }
        }
    }

    // No physics were done to this object, move it
    UDQVectorCopy( new_origin, _origin1 );

    if ( _flags & UDFxPlayerView ) {
        if ( _origin1[0] < 0 || _origin1[0] > 639 || _origin1[1] < 0 || _origin1[1] > 479 ) {
            return NO;
        }
    }

    return YES;
}

- (void)updateSize {
    float perc1 = UDPercent( _helper, _flags, UDFxSizeShift, _sizeParm, _timeStart, _timeEnd, YES );
    _refEnt.radius = ( _sizeStart * perc1 ) + ( _sizeEnd * ( 1.0f - perc1 ) );
}

- (void)updateRGB {
    float res[3];
    float perc1 = UDPercent( _helper, _flags, UDFxRGBShift, _rgbParm, _timeStart, _timeEnd, YES );

    // Now get the correct color
    UDQVectorScale( _rgbStart, perc1, res );
    UDQVectorMA( res, 1.0f - perc1, _rgbEnd, res );

    UDClampRGB( res, _refEnt.shaderRGBA );
}

- (void)updateAlpha {
    int alpha;
    // the random modulation comes after the clamp
    float perc1 = UDPercent( _helper, _flags, UDFxAlphaShift, _alphaParm, _timeStart, _timeEnd, NO );

    perc1 = ( _alphaStart * perc1 ) + ( _alphaEnd * ( 1.0f - perc1 ) );

    // We should be in the right range, but clamp to ensure
    perc1 = UDClampf( 0.0f, 1.0f, perc1 );

    // If needed, RAND can coexist with linear and either non-linear or wave.
    if ( _flags & UDFxRand << UDFxAlphaShift ) {
        // Random simply modulates the existing value
        perc1 = UDFxFlrand( _helper, 0.0f, perc1 );
    }

    alpha = (int)UDClampf( 0, 255, perc1 * 255.0f );

    if ( _flags & UDFxUseAlpha ) {
        // should use this when using art that has an alpha channel
        _refEnt.shaderRGBA[3] = (unsigned char)alpha;
    } else {
        // Modulate the rgb fields by the alpha value to do the fade, works fine for additive blending
        _refEnt.shaderRGBA[0] = (unsigned char)( ( (int)_refEnt.shaderRGBA[0] * alpha ) >> 8 );
        _refEnt.shaderRGBA[1] = (unsigned char)( ( (int)_refEnt.shaderRGBA[1] * alpha ) >> 8 );
        _refEnt.shaderRGBA[2] = (unsigned char)( ( (int)_refEnt.shaderRGBA[2] * alpha ) >> 8 );
    }
}

- (void)updateRotation {
    _refEnt.rotation += _helper->frameTime * 0.01f * _rotationDelta;
    _rotationDelta *= ( 1.0f - ( _helper->frameTime * 0.0007f ) ); // decay rotationDelta
}

@end

#pragma mark - COrientedParticle

@implementation UDFxOrientedParticle

- (instancetype)initWithSystem:(UDEffectSystem *)system helper:(UDFxHelper *)helper {
    self = [super initWithSystem:system helper:helper];
    if (self) {
        _refEnt.reType = UDRefEntityOrientedQuad;
    }
    return self;
}

- (BOOL)cull {
    float dir[3];

    // Get the direction to the view
    UDQVectorSubtract( _origin1, _helper->refdef.vieworg, dir );

    // Check if it's behind the viewer
    if ( UDQDotProduct( _helper->refdef.viewaxis[0], dir ) < 0 ) {
        return YES;
    }

    return NO;
}

- (void)draw {
    if ( _flags & UDFxDepthHack ) {
        // Not sure if first person needs to be set
        _refEnt.renderfx |= UDRenderFxDepthHack;
    }

    // Add our refEntity to the scene
    UDQVectorCopy( _origin1, _refEnt.origin );
    if ( !( _flags & UDFxRelative ) ) {
        UDQVectorCopy( _normal, _refEnt.axis[0] );
        UDQMakeNormalVectors( _refEnt.axis[0], _refEnt.axis[1], _refEnt.axis[2] );
    }

    [_system addFxToScene:self];
}

// update: CParticle's (the relative branch dies here)

@end

#pragma mark - CLine

@implementation UDFxLine

- (instancetype)initWithSystem:(UDEffectSystem *)system helper:(UDFxHelper *)helper {
    self = [super initWithSystem:system helper:helper];
    if (self) {
        _refEnt.reType = UDRefEntityLine;
    }
    return self;
}

- (void)die {
}

- (BOOL)cull {
    float dir[3];

    UDQVectorSubtract( _origin1, _helper->refdef.vieworg, dir );

    //Check if it's in front of the viewer
    if ( UDQDotProduct( _helper->refdef.viewaxis[0], dir ) >= 0 ) {
        return NO;   //don't cull
    }

    UDQVectorSubtract( _origin2, _helper->refdef.vieworg, dir );

    //Check if it's in front of the viewer
    if ( UDQDotProduct( _helper->refdef.viewaxis[0], dir ) >= 0 ) {
        return NO;
    }

    return YES; //all points behind viewer
}

- (void)draw {
    if ( _flags & UDFxDepthHack ) {
        // Not sure if first person needs to be set, but it can't hurt?
        _refEnt.renderfx |= UDRenderFxDepthHack;
    }

    UDQVectorCopy( _origin1, _refEnt.origin );
    UDQVectorCopy( _origin2, _refEnt.oldorigin );

    [_system addFxToScene:self];
}

- (BOOL)update {
    // Game pausing can cause dumb time things to happen, so kill the effect in this instance
    if ( _timeStart > _helper->time ) {
        return NO;
    }

    if ( _flags & UDFxRelative ) {
        // the thing we are bolted to is no longer valid, so we may as well just die.
        return NO;
    }

    if ( ![self cull] ) {
        // Only update these if the thing is visible.
        [self updateSize];
        [self updateRGB];
        [self updateAlpha];

        [self draw];
    }

    return YES;
}

@end

#pragma mark - CElectricity

@implementation UDFxElectricity

- (instancetype)initWithSystem:(UDEffectSystem *)system helper:(UDFxHelper *)helper {
    self = [super initWithSystem:system helper:helper];
    if (self) {
        _refEnt.reType = UDRefEntityElectricity;
    }
    return self;
}

- (void)initializeBolt {
    _refEnt.frame = (int)( UDFxFlrand( _helper, 0.0f, 1.0f ) * 1265536.0f );
    _refEnt.axis[0][2] = _helper->time + ( _timeEnd - _timeStart ); // endtime

    if ( _flags & UDFxDepthHack ) {
        _refEnt.renderfx |= UDRenderFxDepthHack;
    }

    if ( _flags & UDFxBranch ) {
        _refEnt.renderfx |= UDRenderFxForked;
    }

    if ( _flags & UDFxTaper ) {
        _refEnt.renderfx |= UDRenderFxTapered;
    }

    if ( _flags & UDFxGrow ) {
        _refEnt.renderfx |= UDRenderFxGrow;
    }
}

- (void)draw {
    UDQVectorCopy( _origin1, _refEnt.origin );
    UDQVectorCopy( _origin2, _refEnt.oldorigin );
    _refEnt.axis[0][0] = _chaos;
    _refEnt.axis[0][1] = _timeEnd - _timeStart;

    [_system addFxToScene:self];
}

// update: CLine's

@end

#pragma mark - CTail

@implementation UDFxTail

- (instancetype)initWithSystem:(UDEffectSystem *)system helper:(UDFxHelper *)helper {
    self = [super initWithSystem:system helper:helper];
    if (self) {
        _refEnt.reType = UDRefEntityLine;
    }
    return self;
}

- (void)draw {
    if ( _flags & UDFxDepthHack ) {
        // Not sure if first person needs to be set
        _refEnt.renderfx |= UDRenderFxDepthHack;
    }

    UDQVectorCopy( _origin1, _refEnt.origin );

    [_system addFxToScene:self];
}

- (BOOL)update {
    // Game pausing can cause dumb time things to happen, so kill the effect in this instance
    if ( _timeStart > _helper->time ) {
        return NO;
    }

    if ( _flags & UDFxRelative ) {
        // the thing we are bolted to is no longer valid, so we may as well just die.
        return NO;
    } else {
        UDQVectorCopy( _origin1, _oldOrigin );
    }

    if ( ( _timeStart < _helper->time ) && [self updateOrigin] == NO ) {
        // we are marked for death
        return NO;
    }

    if ( ![self cull] ) {
        // Only update these if the thing is visible.
        [self updateSize];
        [self updateLength];
        [self updateRGB];
        [self updateAlpha];

        [self calcNewEndpoint];

        [self draw];
    }

    return YES;
}

- (void)updateLength {
    float perc1 = UDPercent( _helper, _flags, UDFxLengthShift, _lengthParm, _timeStart, _timeEnd, YES );
    _length = ( _lengthStart * perc1 ) + ( _lengthEnd * ( 1.0f - perc1 ) );
}

- (void)calcNewEndpoint {
    float temp[3];

    // FIXME:  Hmmm, this looks dumb when physics are on and a bounce happens
    UDQVectorSubtract( _oldOrigin, _origin1, temp );

    // I wish we didn't have to do a VectorNormalize every frame.....
    UDQVectorNormalize( temp );

    UDQVectorMA( _origin1, _length, temp, _refEnt.oldorigin );
}

@end

#pragma mark - CCylinder

@implementation UDFxCylinder

- (instancetype)initWithSystem:(UDEffectSystem *)system helper:(UDFxHelper *)helper {
    self = [super initWithSystem:system helper:helper];
    if (self) {
        _refEnt.reType = UDRefEntityCylinder;
        _traceEnd = NO;
    }
    return self;
}

- (BOOL)cull {
    if ( _traceEnd ) {
        //eh, don't cull variable-length cylinders
        return NO;
    }

    return [super cull];
}

- (void)updateLength {
    if ( _traceEnd ) {
        float temp[3];
        UDFxTrace tr;

        UDQVectorMA( _origin1, UDFxMaxTraceDistance, _refEnt.axis[0], temp );
        [_system trace:&tr start:_origin1 mins:NULL maxs:NULL end:temp];
        UDQVectorSubtract( tr.endpos, _origin1, temp );
        _length = UDQVectorLength( temp );
    } else {
        [super updateLength];
    }
}

- (void)draw {
    if ( _flags & UDFxDepthHack ) {
        // Not sure if first person needs to be set, but it can't hurt?
        _refEnt.renderfx |= UDRenderFxDepthHack;
    }

    UDQVectorCopy( _origin1, _refEnt.origin );
    UDQVectorMA( _origin1, _length, _refEnt.axis[0], _refEnt.oldorigin );

    [_system addFxToScene:self];
}

- (void)updateSize2 {
    float perc1 = UDPercent( _helper, _flags, UDFxSize2Shift, _size2Parm, _timeStart, _timeEnd, YES );
    _refEnt.rotation = ( _size2Start * perc1 ) + ( _size2End * ( 1.0f - perc1 ) );
}

- (BOOL)update {
    // Game pausing can cause dumb time things to happen, so kill the effect in this instance
    if ( _timeStart > _helper->time ) {
        return NO;
    }

    if ( _flags & UDFxRelative ) {
        // the thing we are bolted to is no longer valid, so we may as well just die.
        return NO;
    }

    if ( ![self cull] ) {
        // Only update these if the thing is visible.
        [self updateSize];
        [self updateSize2];
        [self updateLength];
        [self updateRGB];
        [self updateAlpha];

        [self draw];
    }

    return YES;
}

@end

#pragma mark - CEmitter

#define TRAIL_RATE 12 // we "think" at about a 60hz rate

@implementation UDFxEmitter

- (instancetype)initWithSystem:(UDEffectSystem *)system helper:(UDFxHelper *)helper {
    self = [super initWithSystem:system helper:helper];
    if (self) {
        // There may or may not be a model, but if there isn't one,
        //  we just won't bother adding the refEnt in our Draw func
        _refEnt.reType = UDRefEntityModel;
    }
    return self;
}

- (BOOL)cull {
    return NO;
}

- (void)draw {
    // Emitters don't draw themselves, but they may need to add an attached model
    if ( _flags & UDFxAttachedModel ) {
        UDQVectorCopy( _origin1, _refEnt.origin );

        UDQVectorScale( _refEnt.axis[0], _refEnt.radius, _refEnt.axis[0] );
        UDQVectorScale( _refEnt.axis[1], _refEnt.radius, _refEnt.axis[1] );
        UDQVectorScale( _refEnt.axis[2], _refEnt.radius, _refEnt.axis[2] );

        [_system addFxToScene:self];
    }

    // If we are emitting effects, we had better be careful because just calling it every cgame frame could
    //  either choke up the effects system on a fast machine, or look really nasty on a low end one.
    if ( _flags & UDFxEmitFx ) {
        float org[3], v[3];
        float ftime, time2, step;
        int t, dif;

        // Pick a target step distance and square it
        step = _density + UDFxFlrand( _helper, -_variance, _variance );
        step *= step;

        dif = 0;

        for ( t = _oldTime; t <= _helper->time; t += TRAIL_RATE ) {
            dif += TRAIL_RATE;

            // ?Not sure if it's better to update this before or after updating the origin
            UDQVectorMA( _oldVelocity, dif * 0.001f, _accel, v );

            // Calc the time differences
            ftime = dif * 0.001f;
            time2 = ftime * ftime * 0.5f;

            // Predict the new position
            org[0] = _oldOrigin[0] + ( ftime * v[0] ) + ( time2 * v[0] );
            org[1] = _oldOrigin[1] + ( ftime * v[1] ) + ( time2 * v[1] );
            org[2] = _oldOrigin[2] + ( ftime * v[2] ) + ( time2 * v[2] );

            // Is it time to draw an effect?
            if ( UDQDistanceSquared( org, _oldOrigin ) >= step ) {
                // Pick a new target step distance and square it
                step = _density + UDFxFlrand( _helper, -_variance, _variance );
                step *= step;

                // We met the step criteria so, we should add in the effect
                [_system playEffect:_emitterFx origin:org axis:(const float (*)[3])_refEnt.axis];

                UDQVectorCopy( org, _oldOrigin );
                UDQVectorCopy( v, _oldVelocity );
                dif = 0;
                _oldTime = t;
            }
        }
    }
}

- (BOOL)update {
    // Game pausing can cause dumb time things to happen, so kill the effect in this instance
    if ( _timeStart > _helper->time ) {
        return NO;
    }

    // Use this to track if we've stopped moving
    UDQVectorCopy( _origin1, _oldOrigin );
    UDQVectorCopy( _vel, _oldVelocity );

    if ( _flags & UDFxRelative ) {
        // the thing we are bolted to is no longer valid, so we may as well just die.
        return NO;
    }

    if ( ( _timeStart < _helper->time ) && [self updateOrigin] == NO ) {
        // we are marked for death
        return NO;
    }

    BOOL moving = NO;

    // If the thing is no longer moving, kill the angle delta, but don't do it too quickly or it will
    //  look very artificial.  Don't do it too slowly or it will look like there is no friction.
    if ( UDQVectorCompare( _oldOrigin, _origin1 ) ) {
        UDQVectorScale( _angleDelta, 0.7f, _angleDelta );
    } else {
        moving = YES;
    }

    if ( _flags & UDFxPaperPhysics ) {
        // do this in a more framerate independent manner
        float sc = ( 20.0f / _helper->frameTime );

        // bah, evil clamping
        if ( sc >= 1.0f ) {
            sc = 1.0f;
        }

        if ( moving ) {
            // scale the velocity down, basically inducing drag.  Acceleration ( gravity ) should keep it pulling down, which is what we want.
            UDQVectorScale( _vel, ( sc * 0.8f + 0.2f ) * 0.92f, _vel );

            // add some chaotic motion based on the way we are oriented
            UDQVectorMA( _vel, ( 1.5f - sc ) * 4.0f, _refEnt.axis[0], _vel );
            UDQVectorMA( _vel, ( 1.5f - sc ) * 4.0f, _refEnt.axis[1], _vel );
        }

        // make us settle so we can lay flat
        _angles[0] *= ( 0.97f * ( sc * 0.4f + 0.6f ) );
        _angles[2] *= ( 0.97f * ( sc * 0.4f + 0.6f ) );

        // decay our angle delta so we don't rotate as quickly
        UDQVectorScale( _angleDelta, ( 0.96f * ( sc * 0.1f + 0.9f ) ), _angleDelta );
    }

    [self updateAngles];
    [self updateSize];

    [self draw];

    return YES;
}

- (void)updateAngles {
    UDQVectorMA( _angles, _helper->frameTime * 0.01f, _angleDelta, _angles ); // was 0.001f, but then you really have to jack up the delta to even notice anything
    UDQAnglesToAxis( _angles, _refEnt.axis );
}

@end

#pragma mark - CLight

@implementation UDFxLight

- (void)draw {
    [_system addLightAt:_origin1 radius:_refEnt.radius red:_refEnt.origin[0] green:_refEnt.origin[1] blue:_refEnt.origin[2]];
}

- (BOOL)update {
    // Game pausing can cause dumb time things to happen, so kill the effect in this instance
    if ( _timeStart > _helper->time ) {
        return NO;
    }

    if ( _flags & UDFxRelative ) {
        // the thing we are bolted to is no longer valid, so we may as well just die.
        return NO;
    }

    [self updateSize];
    [self updateRGB];

    [self draw];

    return YES;
}

- (void)updateSize {
    float perc1 = UDPercent( _helper, _flags, UDFxSizeShift, _sizeParm, _timeStart, _timeEnd, YES );
    _refEnt.radius = ( _sizeStart * perc1 ) + ( _sizeEnd * ( 1.0f - perc1 ) );
}

- (void)updateRGB {
    float res[3];
    float perc1 = UDPercent( _helper, _flags, UDFxRGBShift, _rgbParm, _timeStart, _timeEnd, YES );

    // Now get the correct color
    UDQVectorScale( _rgbStart, perc1, res );
    UDQVectorMA( res, ( 1.0f - perc1 ), _rgbEnd, _refEnt.origin );
}

@end

#pragma mark - CFlash

/// FX_WorldToScreen
static BOOL UDFxWorldToScreen( UDFxHelper *h, const float worldCoord[3], float *x, float *y ) {
    int xcenter, ycenter;
    float local[3], transformed[3];
    const float *vfwd = h->refdef.viewaxis[0];
    float vright[3], vup[3];

    //NOTE: did it this way because most draw functions expect virtual 640x480 coords
    //  and adjust them for current resolution
    xcenter = 640 / 2;//gives screen coords in virtual 640x480, to be adjusted when drawn
    ycenter = 480 / 2;//gives screen coords in virtual 640x480, to be adjusted when drawn

    UDQVectorSubtract( worldCoord, h->refdef.vieworg, local );

    // AngleVectors( viewangles ): the view's axis, its right the left's opposite
    UDQVectorScale( h->refdef.viewaxis[1], -1, vright );
    UDQVectorCopy( h->refdef.viewaxis[2], vup );

    transformed[0] = UDQDotProduct( local, vright );
    transformed[1] = UDQDotProduct( local, vup );
    transformed[2] = UDQDotProduct( local, vfwd );

    // Make sure Z is not negative.
    if ( transformed[2] < 0.01 ) {
        return NO;
    }

    // Simple convert to screen coords.
    float xzi = xcenter / transformed[2] * ( 90.0f / h->refdef.fovX );
    float yzi = ycenter / transformed[2] * ( 90.0f / h->refdef.fovY );

    *x = ( xcenter + xzi * transformed[0] );
    *y = ( ycenter - yzi * transformed[1] );

    return YES;
}

@implementation UDFxFlash

- (instancetype)initWithSystem:(UDEffectSystem *)system helper:(UDFxHelper *)helper {
    self = [super initWithSystem:system helper:helper];
    if (self) {
        _screenX = 0;
        _screenY = 0;
        _radiusModifier = 1;
    }
    return self;
}

- (BOOL)cull {
    return NO;
}

- (BOOL)update {
    if ( [self updateOrigin] == NO ) {
        // we are marked for death
        return NO;
    }

    [self updateSize];
    _refEnt.radius *= _radiusModifier;
    [self updateRGB];
    [self updateAlpha];

    [self draw];

    return YES;
}

- (void)initialize {
    // 10/19/01 kef -- maybe we want to do something different here for localized flashes, but right
    //now I want to be sure that whatever RGB changes occur to a non-localized flash will also occur
    //to a localized flash (so I'll have the same initial RGBA values for both...I need them sync'd for an effect)
    float dif[3];
    float mod = 1.0f, dis = 0.0f, maxRange = 900;

    UDQVectorSubtract( _origin1, _helper->refdef.vieworg, dif );
    dis = UDQVectorNormalize( dif );

    mod = UDQDotProduct( dif, _helper->refdef.viewaxis[0] );

    if ( dis > maxRange || ( mod < 0.5f && dis > 100 ) ) {
        mod = 0.0f;
    } else if ( mod < 0.5f && dis <= 100 ) {
        mod += 1.1f;
    }

    mod *= ( 1.0f - ( ( dis * dis ) / ( maxRange * maxRange ) ) );

    UDQVectorScale( _rgbStart, mod, _rgbStart );
    UDQVectorScale( _rgbEnd, mod, _rgbEnd );

    if ( _flags & UDFxLocalizedFlash ) {
        UDFxWorldToScreen( _helper, _origin1, &_screenX, &_screenY );

        // modify size of localized flash based on distance to effect (but not orientation)
        if ( dis > 100 && dis < maxRange ) {
            _radiusModifier = ( 1.0f - ( ( dis * dis ) / ( maxRange * maxRange ) ) );
        }
    }
}

- (void)draw {
    // Interestingly, if znear is set > than this, then the flash
    // doesn't appear at all.
    const float FLASH_DISTANCE_FROM_VIEWER = 12.0f;
    _refEnt.reType = UDRefEntitySprite;

    if ( _flags & UDFxLocalizedFlash ) {
        float color[4];

        color[0] = _refEnt.shaderRGBA[0] / 255.0f;
        color[1] = _refEnt.shaderRGBA[1] / 255.0f;
        color[2] = _refEnt.shaderRGBA[2] / 255.0f;
        color[3] = _refEnt.shaderRGBA[3] / 255.0f;

        // add this 2D effect to the proper list. it will get drawn after the trap->RenderScene call
        [_system add2DEffectX:_screenX y:_screenY w:_refEnt.radius h:_refEnt.radius color:color shader:_shader];
    } else {
        UDQVectorCopy( _helper->refdef.vieworg, _refEnt.origin );
        UDQVectorMA( _refEnt.origin, FLASH_DISTANCE_FROM_VIEWER, _helper->refdef.viewaxis[0], _refEnt.origin );

        // This is assuming that the screen is wider than it is tall.
        _refEnt.radius = FLASH_DISTANCE_FROM_VIEWER * tanf( UDQ_DEG2RAD( _helper->refdef.fovX * 0.5f ) );

        [_system addFxToScene:self];
    }
}

@end

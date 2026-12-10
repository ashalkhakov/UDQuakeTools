/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectPrimitives.h — the effects a primitive's template makes, as Jedi
 * Academy's multiplayer effects system has them (OpenJK's
 * codemp/client/FxPrimitives.cpp): CEffect and the ones the effect files
 * make (CParticle, COrientedParticle, CLine, CElectricity, CTail,
 * CCylinder, CEmitter, CLight, CFlash), each updated at a frame and
 * drawn into the scene; SFxHelper's time and random numbers. CTrail,
 * CBezier and CPoly are the game code's own, not the files': not here.
 *
 * The system's (UDEffectSystem): its own header, not the library's.
 */

#import <Foundation/Foundation.h>
#import "UDShaderRenderer.h"
#import "UDEffectSystem.h"

@class UDEffectSystem, UDEffectTemplate, UDShaderParser;

NS_ASSUME_NONNULL_BEGIN

/// SFxHelper's time and view, and q_math.c's flrand and irand's holdrand.
typedef struct {
    int time;           // mTime
    int oldTime;        // mOldTime
    int frameTime;      // mFrameTime
    float realTime;     // mRealTime: the frame's seconds
    UDRefDef refdef;
    unsigned int holdrand;
    float nearCull;     // fx_nearCull
    /// Single player's particle physics (code/cgame's CParticle::
    /// UpdateOrigin: a cheap one collides where it goes into the world).
    BOOL singlePlayerPhysics;
} UDFxHelper;

/// flrand: min <= x < max.
float UDFxFlrand(UDFxHelper *helper, float min, float max);
/// irand: min <= x <= max.
int UDFxIrand(UDFxHelper *helper, int min, int max);

/// CEffect
@interface UDFxEffect : NSObject {
@public
    __unsafe_unretained UDEffectSystem *_system;
    UDFxHelper *_helper;
    float _origin1[3];
    int _timeStart;
    int _timeEnd;
    uint32_t _flags;
    float _min[3], _max[3];
    UDEffectTemplate *_impactFx;    // mImpactFxID's
    UDEffectTemplate *_deathFx;     // mDeathFxID's
    UDRefEntity _refEnt;
    UDShaderParser *_shader;        // mRefEnt.customShader's
    NSString *_model;               // mRefEnt.hModel's
}
- (instancetype)initWithSystem:(UDEffectSystem *)system helper:(UDFxHelper *)helper;
- (void)die;
/// NO when it is marked for death.
- (BOOL)update;
- (void)draw;
- (void)setTimeStart:(int)time;
- (void)setTimeEnd:(int)time;
- (void)setOrigin1:(nullable const float *)origin;
- (void)setMin:(nullable const float *)min;
- (void)setMax:(nullable const float *)max;
@end

/// CParticle
@interface UDFxParticle : UDFxEffect {
@public
    float _orgOffset[3];
    float _vel[3];
    float _accel[3];
    float _sizeStart, _sizeEnd, _sizeParm;
    float _rgbStart[3], _rgbEnd[3], _rgbParm;
    float _alphaStart, _alphaEnd, _alphaParm;
    float _rotationDelta;
    float _elasticity;
}
- (void)initialize;     // Init()
- (BOOL)cull;
- (BOOL)updateOrigin;
- (void)updateSize;
- (void)updateRGB;
- (void)updateAlpha;
- (void)updateRotation;
@end

/// CFlash
@interface UDFxFlash : UDFxParticle {
@public
    float _screenX, _screenY;
    float _radiusModifier;
}
@end

/// CLine
@interface UDFxLine : UDFxParticle {
@public
    float _origin2[3];
}
@end

/// CElectricity
@interface UDFxElectricity : UDFxLine {
@public
    float _chaos;
}
- (void)initializeBolt;     // Initialize()
@end

/// COrientedParticle
@interface UDFxOrientedParticle : UDFxParticle {
@public
    float _normal[3];
}
@end

/// CTail
@interface UDFxTail : UDFxParticle {
@public
    float _oldOrigin[3];
    float _lengthStart, _lengthEnd, _lengthParm;
    float _length;
}
- (void)updateLength;
- (void)calcNewEndpoint;
@end

/// CCylinder
@interface UDFxCylinder : UDFxTail {
@public
    float _size2Start, _size2End, _size2Parm;
    BOOL _traceEnd;
}
@end

/// CEmitter
@interface UDFxEmitter : UDFxParticle {
@public
    float _oldOrigin[3];
    float _lastOrigin[3];
    float _oldVelocity[3];
    int _oldTime;
    float _angles[3];
    float _angleDelta[3];
    UDEffectTemplate *_emitterFx;
    float _density;
    float _variance;
}
@end

/// CLight
@interface UDFxLight : UDFxEffect {
@public
    float _sizeStart, _sizeEnd, _sizeParm;
    float _orgOffset[3];
    float _rgbStart[3], _rgbEnd[3], _rgbParm;
}
@end

NS_ASSUME_NONNULL_END

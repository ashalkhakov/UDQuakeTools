/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectSystem.m — effects scheduled, made and kept alive frame by frame
 * (docs/specs/jka/effects.md, section e): the clock, the random sequence,
 * the slots of what is alive, what waits, what the system said; the pieces
 * (UDEffectPieces.m) move and draw themselves.
 */

#import "UDEffectSystem.h"
#import "UDEffectPieces.h"
#import "UDEffectData.h"
#import "UDShaderParser.h"

static NSString *const UDFxInvalidEffectMessage = @"an effect that could not be loaded was played";

/// A primitive waiting for its time.
@interface UDEffectScheduled : NSObject
@property (nonatomic, strong) UDPrimitiveTemplate *primitive;
@property (nonatomic) BOOL multiplayer;
@property (nonatomic) int start;
@property (nonatomic) UDFxVec origin, forward, right, up;
@end

@implementation UDEffectScheduled
@end

/// A picture of a frame.
typedef struct {
    float x, y, w, h;
    float color[4];
    __unsafe_unretained UDShaderParser *shader;
} UDFxPicture;

@interface UDEffectSystem () {
    uint32_t _random;
    int _frameTime;
    UDFxPicture _pictures[UDFxLimitMax2DPictures];
    int _pictureCount;
}
@property (nonatomic, strong) UDEffectDialect *dialect;
@property (nonatomic) int time;
/// The pieces alive, a slot each (NSNull: free).
@property (nonatomic, strong) NSMutableArray *slots;
@property (nonatomic) NSUInteger activeCount;
@property (nonatomic) NSInteger lastFreed;
/// Newest first.
@property (nonatomic, strong) NSMutableArray<UDEffectScheduled *> *scheduled;
@property (nonatomic, strong) NSMutableArray<NSString *> *mutableMessages;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *effects, *shaders;
/// The shaders the frame's pictures name, held until they are handed on.
@property (nonatomic, strong) NSMutableArray *pictureShaders;
@end

@implementation UDEffectSystem

- (instancetype)initWithDialect:(UDEffectDialect *)dialect media:(id<UDEffectMedia>)media {
    if (!(self = [super init])) return nil;
    _dialect = dialect;
    _media = media;
    UDEffectView view;
    memset(&view, 0, sizeof view);
    view.width = (int)UDFxPlayViewWidth;
    view.height = (int)UDFxPlayViewHeight;
    view.fovX = (float)UDFxPlayViewFovX;
    view.fovY = UDFxPlayViewFovY;
    for (int i = 0; i < 3; i++) {
        view.origin[i] = UDFxPlayViewVieworg[i];
        view.axis[0][i] = UDFxPlayViewForward[i];
        view.axis[1][i] = UDFxPlayViewLeft[i];
        view.axis[2][i] = UDFxPlayViewUp[i];
    }
    _refdef = view;
    _nearCull = (float)UDFxPlayNearCull;
    _countScale = (float)UDFxPlayCountScale;
    _effects = [NSMutableDictionary dictionary];
    _shaders = [NSMutableDictionary dictionary];
    _pictureShaders = [NSMutableArray array];
    [self resetWithSeed:UDFxPlaySeed];
    return self;
}

- (void)resetWithSeed:(unsigned int)seed {
    _slots = [NSMutableArray arrayWithCapacity:(NSUInteger)UDFxLimitMaxEffects];
    for (long long i = 0; i < UDFxLimitMaxEffects; i++) [_slots addObject:[NSNull null]];
    _activeCount = 0;
    _lastFreed = -1;
    _scheduled = [NSMutableArray array];
    _mutableMessages = [NSMutableArray array];
    _pictureCount = 0;
    [_pictureShaders removeAllObjects];
    _time = 0;
    _frameTime = 0;
    _random = seed;
}

- (void)adjustTime:(int)msec {
    if (msec <= _time) {
        _frameTime = 0;
        return;
    }
    _frameTime = msec - _time;
    _time = msec;
}

- (NSUInteger)scheduledCount {
    return _scheduled.count;
}

- (NSArray<NSString *> *)messages {
    return [_mutableMessages copy];
}

- (void)say:(NSString *)message {
    [_mutableMessages addObject:message];
    if (_mutableMessages.count > (NSUInteger)UDFxLimitMaxMessages) [_mutableMessages removeObjectAtIndex:0];
}

// MARK: Media

- (UDEffectTemplate *)effectNamed:(NSString *)name {
    NSString *path = [_dialect pathOfEffectNamed:name];
    NSString *key = path.stringByDeletingPathExtension.lowercaseString;
    id known = _effects[key];
    if (known == nil) {
        known = [self.media effectAtPath:path dialect:_dialect] ?: [NSNull null];
        _effects[key] = known;
    }
    return known == [NSNull null] ? nil : known;
}

- (UDShaderParser *)shaderNamed:(NSString *)name {
    NSString *key = name.stringByDeletingPathExtension.lowercaseString;
    id known = _shaders[key];
    if (known == nil) {
        known = [self.media shaderNamed:name] ?: [NSNull null];
        _shaders[key] = known;
    }
    return known == [NSNull null] ? nil : known;
}

// MARK: Playing

- (void)playEffect:(UDEffectTemplate *)fx origin:(const float *)origin forward:(const float *)forward {
    UDFxVec axes[3];
    axes[0] = UDFxVecOf(forward);
    UDFxAxesOfForward(axes[0], &axes[1], &axes[2]);
    [self play:fx origin:UDFxVecOf(origin) axes:axes];
}

- (void)playEffect:(UDEffectTemplate *)fx origin:(const float *)origin axis:(const float (*)[3])axis {
    UDFxVec axes[3] = { UDFxVecOf(axis[0]), UDFxVecOf(axis[1]), UDFxVecOf(axis[2]) };
    [self play:fx origin:UDFxVecOf(origin) axes:axes];
}

/// Each primitive of @a fx made now or scheduled, as many as its count.
- (void)play:(UDEffectTemplate *)fx origin:(UDFxVec)origin axes:(const UDFxVec *)axes {
    if (fx == nil) {
        [self say:UDFxInvalidEffectMessage];
        return;
    }
    BOOL multiplayer = fx.dialect.isMultiplayer;
    for (UDPrimitiveTemplate *primitive in fx.primitives) {
        // the effects it names, looked up as it is first played
        for (NSArray<NSString *> *names in @[ primitive.impactFx, primitive.deathFx, primitive.emitterFx, primitive.playFx ]) {
            for (NSString *name in names) [self effectNamed:name];
        }
        if (primitive.cullRange != 0) {
            UDFxVec d = UDFxSub(origin, UDFxVecOf(_refdef.origin));
            if (UDFxLengthSquared(d) > (float)primitive.cullRange) continue;
        }
        UDFxRange spawnCount = primitive.spawnCount;
        float scale = MIN(_countScale, 1.0f);
        int count = fabsf(spawnCount.max - spawnCount.min) > 1 ? (int)floorf([self pick:spawnCount] * scale + 0.5f)
                                                                : (int)floorf([self pick:spawnCount] + 0.5f);
        if (spawnCount.min >= 1 && count < 1) count = 1;
        for (int k = 0; k < count; k++) {
            int delay;
            if (primitive.spawnFlags & UDFxEvenDistribution) {
                delay = (int)floorf(k * fabsf(primitive.spawnDelay.max - primitive.spawnDelay.min) / count);
            } else {
                delay = (int)[self pick:primitive.spawnDelay];
            }
            if (delay < 1) {
                [self make:primitive origin:origin axes:axes late:-delay multiplayer:multiplayer];
                continue;
            }
            UDEffectScheduled *item = [[UDEffectScheduled alloc] init];
            item.primitive = primitive;
            item.multiplayer = multiplayer;
            item.start = _time + delay;
            item.origin = origin;
            item.forward = axes[0];
            item.right = axes[1];
            item.up = axes[2];
            [_scheduled insertObject:item atIndex:0];
        }
    }
}

- (void)make:(UDPrimitiveTemplate *)primitive origin:(UDFxVec)origin axes:(const UDFxVec *)axes late:(int)late
 multiplayer:(BOOL)multiplayer {
    UDEffectPiece *piece = [UDEffectPiece pieceOfPrimitive:primitive system:self origin:origin axes:axes late:late
                                               multiplayer:multiplayer];
    if (piece == nil) return;
    NSUInteger slot = [self freeSlot];
    _slots[slot] = piece;
    _activeCount++;
}

/// The last slot freed if it is free, else the first free one; with none,
/// slot 0's piece ended.
- (NSUInteger)freeSlot {
    if (_lastFreed >= 0 && _slots[(NSUInteger)_lastFreed] == [NSNull null]) return (NSUInteger)_lastFreed;
    NSUInteger free = [_slots indexOfObjectIdenticalTo:[NSNull null]];
    if (free != NSNotFound) return free;
    [self say:[NSString stringWithFormat:@"more than %d effects at once: the oldest slot's effect is ended", UDFxLimitMaxEffects]];
    UDEffectPiece *oldest = _slots[0];
    [self freeSlot:0];
    [oldest dieOfAge:NO];
    return 0;
}

- (void)freeSlot:(NSUInteger)slot {
    if (_slots[slot] == [NSNull null]) return;
    _slots[slot] = [NSNull null];
    _activeCount--;
    _lastFreed = (NSInteger)slot;
}

- (void)addScheduledEffects {
    // what is due, made in order; what that schedules waits for a later frame
    for (UDEffectScheduled *item in [_scheduled copy]) {
        if (item.start > _time) continue;
        [_scheduled removeObjectIdenticalTo:item];
        UDFxVec axes[3] = { item.forward, item.right, item.up };
        [self make:item.primitive origin:item.origin axes:axes late:_time - item.start multiplayer:item.multiplayer];
    }
    for (NSUInteger slot = 0; slot < _slots.count; slot++) {
        UDEffectPiece *piece = _slots[slot];
        if ((id)piece == [NSNull null]) continue;
        if (_time > piece.endTime) {
            [self freeSlot:slot];
            [piece dieOfAge:YES];
        } else if (![piece update]) {
            [self freeSlot:slot];
            [piece dieOfAge:NO];
        }
    }
    id<UDEffectScene> scene = self.scene;
    for (int i = 0; i < _pictureCount; i++) {
        UDFxPicture *picture = &_pictures[i];
        [scene add2DPictureX:picture->x y:picture->y w:picture->w h:picture->h color:picture->color shader:picture->shader];
    }
    _pictureCount = 0;
    [_pictureShaders removeAllObjects];
}

@end

// ---------------------------------------------------------------------------
// MARK: - What the pieces ask of it
// ---------------------------------------------------------------------------

@implementation UDEffectSystem (UDEffectPieces)

- (int)frameTime {
    return _frameTime;
}

/// The sequence's next number, 0…32767.
- (uint32_t)nextRandom {
    _random = _random * (uint32_t)UDFxPlayRandomMultiplier + (uint32_t)UDFxPlayRandomIncrement;
    return _random >> UDFxPlayRandomShift;
}

- (float)randomFrom:(float)a to:(float)b {
    return (float)[self nextRandom] * (b - a) / (float)UDFxPlayRandomRange + a;
}

- (int)randomIntegerFrom:(int)a to:(int)b {
    return (int)(((long long)[self nextRandom] * (b - a + 1)) >> 15) + a;
}

- (float)pick:(UDFxRange)range {
    return range.min == range.max ? range.min : [self randomFrom:range.min to:range.max];
}

- (NSString *)pickName:(NSArray<NSString *> *)names {
    if (names.count == 0) return nil;
    return names[(NSUInteger)[self randomIntegerFrom:0 to:(int)names.count - 1]];
}

- (void)traceFrom:(UDFxVec)start to:(UDFxVec)end mins:(const float *)mins maxs:(const float *)maxs
         fraction:(float *)fraction endpos:(UDFxVec *)endpos normal:(UDFxVec *)normal
       startsolid:(BOOL *)startsolid allsolid:(BOOL *)allsolid {
    *fraction = 1;
    *endpos = end;
    *normal = UDFxV(0, 0, 0);
    *startsolid = *allsolid = NO;
    id<UDEffectWorld> world = self.world;
    if (world == nil) return;
    float s[3], e[3], out[3], n[3];
    UDFxVecStore(start, s);
    UDFxVecStore(end, e);
    [world traceFrom:s to:e mins:mins maxs:maxs fraction:fraction endpos:out normal:n startsolid:startsolid allsolid:allsolid];
    *endpos = UDFxVecOf(out);
    *normal = UDFxVecOf(n);
}

- (BOOL)worldIsSolidAt:(UDFxVec)point {
    float p[3];
    UDFxVecStore(point, p);
    return [self.world isSolidAt:p];
}

- (void)playEffectNamed:(NSString *)name origin:(UDFxVec)origin forward:(UDFxVec)forward {
    if (name == nil) return;
    UDFxVec axes[3];
    axes[0] = forward;
    UDFxAxesOfForward(forward, &axes[1], &axes[2]);
    [self play:[self effectNamed:name] origin:origin axes:axes];
}

- (void)playEffectNamed:(NSString *)name origin:(UDFxVec)origin axes:(const UDFxVec *)axes {
    if (name == nil) return;
    [self play:[self effectNamed:name] origin:origin axes:axes];
}

- (void)drawEntity:(const UDEffectEntity *)entity model:(NSString *)model {
    [self.scene addRefEntity:entity model:model];
}

- (void)drawLightAt:(UDFxVec)origin radius:(float)radius red:(float)red green:(float)green blue:(float)blue {
    float o[3];
    UDFxVecStore(origin, o);
    [self.scene addLightAt:o radius:radius red:red green:green blue:blue];
}

- (void)addPictureX:(float)x y:(float)y w:(float)w h:(float)h color:(const float *)color shader:(UDShaderParser *)shader {
    if (_pictureCount >= UDFxLimitMax2DPictures) return;
    w *= (float)UDFxLimitPicture2DScale;
    h *= (float)UDFxLimitPicture2DScale;
    UDFxPicture *picture = &_pictures[_pictureCount++];
    picture->x = x - w / 2;
    picture->y = y - h / 2;
    picture->w = w;
    picture->h = h;
    for (int i = 0; i < 4; i++) picture->color[i] = color[i];
    picture->shader = shader;
    if (shader) [_pictureShaders addObject:shader];
}

@end

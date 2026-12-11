/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectSystemTests.m — original effects played as Jedi Academy's
 * effects system plays them: made at their time, living their life,
 * colliding with a floor, playing the effects they name; and the scene the
 * shader renderer draws them in.
 */

#import <XCTest/XCTest.h>
#import "UDEffectFile.h"
#import "UDEffectSystem.h"
#import "UDEffectFloor.h"
#import "UDShaderParser.h"
#import "UDShaderRenderer.h"
#import "UDSoftwareRenderer.h"
#import "UDQMath.h"

/// Effects and shaders by name: effect files' texts, every shader an image's.
@interface UDFakeEffectMedia : NSObject <UDEffectMedia>
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *files;
@property (nonatomic, strong) NSMutableArray<NSString *> *pathsAsked;
@end

@implementation UDFakeEffectMedia
- (instancetype)init {
    self = [super init];
    if (self) _pathsAsked = [NSMutableArray array];
    return self;
}
- (UDShaderParser *)shaderNamed:(NSString *)name {
    return [[UDShaderParser alloc] initWithText:nil name:name lightmapIndex:UDShaderLightmapNone mipRawImage:YES
                                           game:UDGameTypeJediAcademy fileSystem:nil];
}
- (UDEffectTemplate *)effectAtPath:(NSString *)path dialect:(UDEffectDialect *)dialect {
    [self.pathsAsked addObject:path];
    NSString *text = self.files[path];
    if (text == nil) return nil;
    return [[UDEffectFile fileOfText:[text dataUsingEncoding:NSISOLatin1StringEncoding] files:nil] templateOfDialect:dialect];
}
@end

/// What a frame drew and played.
@interface UDRecordingScene : NSObject <UDEffectScene>
@property (nonatomic, strong) NSMutableArray<NSValue *> *entities;     // UDEffectEntity
@property (nonatomic) int polys;
@property (nonatomic) int pictures;
@property (nonatomic, strong) NSMutableArray<NSString *> *lights;
@property (nonatomic, strong) NSMutableArray<NSString *> *sounds;      // "name x y z"
@property (nonatomic, strong) NSMutableArray<NSString *> *shakes;
@end

@implementation UDRecordingScene
- (instancetype)init {
    self = [super init];
    if (self) {
        _entities = [NSMutableArray array];
        _lights = [NSMutableArray array];
        _sounds = [NSMutableArray array];
        _shakes = [NSMutableArray array];
    }
    return self;
}
- (void)clearFrame {
    [self.entities removeAllObjects];
    [self.lights removeAllObjects];
    self.polys = 0;
    self.pictures = 0;
}
- (UDEffectEntity)entityAt:(NSUInteger)index {
    UDEffectEntity e;
    [self.entities[index] getValue:&e];
    return e;
}
- (void)addRefEntity:(const UDEffectEntity *)entity model:(NSString *)model {
    [self.entities addObject:[NSValue valueWithBytes:entity objCType:@encode(UDEffectEntity)]];
}
- (void)addPoly:(UDShaderParser *)shader verts:(const UDEffectVertex *)verts count:(int)count {
    self.polys++;
}
- (void)addLightAt:(const float *)origin radius:(float)radius red:(float)red green:(float)green blue:(float)blue {
    [self.lights addObject:[NSString stringWithFormat:@"%g %g %g %g", radius, red, green, blue]];
}
- (void)add2DPictureX:(float)x y:(float)y w:(float)w h:(float)h color:(const float *)color shader:(UDShaderParser *)shader {
    self.pictures++;
}
- (void)playSound:(NSString *)sound at:(const float *)origin volume:(int)volume radius:(int)radius {
    [self.sounds addObject:[NSString stringWithFormat:@"%@ %g %g %g", sound, origin[0], origin[1], roundf(origin[2])]];
}
- (void)shakeCameraAt:(const float *)origin intensity:(float)intensity radius:(int)radius time:(int)time {
    [self.shakes addObject:[NSString stringWithFormat:@"%g %d %d", intensity, radius, time]];
}
@end

@interface UDEffectSystemTests : XCTestCase
@property (nonatomic, strong) UDFakeEffectMedia *media;
@property (nonatomic, strong) UDRecordingScene *scene;
@property (nonatomic, strong) UDEffectFloor *floor;
@end

@implementation UDEffectSystemTests

- (void)setUp {
    self.media = [[UDFakeEffectMedia alloc] init];
    self.scene = [[UDRecordingScene alloc] init];
    self.floor = [[UDEffectFloor alloc] initWithHeight:0 extent:256];
}

- (UDEffectTemplate *)effect:(NSString *)text dialect:(UDEffectDialect *)dialect {
    return [[UDEffectFile fileOfText:[text dataUsingEncoding:NSISOLatin1StringEncoding] files:nil] templateOfDialect:dialect];
}

- (UDEffectSystem *)systemOf:(UDEffectDialect *)dialect seed:(unsigned)seed {
    UDEffectSystem *system = [[UDEffectSystem alloc] initWithDialect:dialect media:self.media];
    system.world = self.floor;
    system.scene = self.scene;
    [system resetWithSeed:seed];
    return system;
}

/// A frame at @a msec: the floor's time, what is due made, all drawn.
- (void)frame:(UDEffectSystem *)system at:(int)msec {
    [self.scene clearFrame];
    [system adjustTime:msec];
    self.floor.time = msec;
    [system addScheduledEffects];
    [self.floor addDecalsTo:self.scene];
}

/// @a effect played at @a origin, facing up, in the frame at 16.
- (void)play:(UDEffectTemplate *)effect in:(UDEffectSystem *)system origin:(const float *)origin {
    static const float up[3] = { 0, 0, 1 };
    [system adjustTime:16];
    self.floor.time = 16;
    [system playEffect:effect origin:origin forward:up];
    [system addScheduledEffects];
}

/// Frames every 16 milliseconds from 32 to @a msec.
- (void)run:(UDEffectSystem *)system to:(int)msec {
    for (int t = 32; t <= msec; t += 16) [self frame:system at:t];
}

- (void)testAParticleLivesItsLife {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectSystem *system = [self systemOf:mp seed:1];
    UDEffectTemplate *fx = [self effect:@"Particle\n{\n\tcount 3\n\tlife 500\n\tsize\n\t{\n\t\tstart 4\n\t}\n\tshaders\n\t[\n\t\tgfx/test/spark\n\t]\n}\n" dialect:mp];
    static const float origin[3] = { 0, 0, 32 };
    [self play:fx in:system origin:origin];
    XCTAssertEqual(system.activeCount, 3u);
    XCTAssertEqual(self.scene.entities.count, 3u, @"drawn as it is made");
    UDEffectEntity e = [self.scene entityAt:0];
    XCTAssertEqual(e.kind, UDEffectEntitySprite);
    XCTAssertEqualWithAccuracy(e.origin[2], 32.0f, 0.001f);
    XCTAssertEqualWithAccuracy(e.radius, 4.0f, 0.001f);
    XCTAssertEqualObjects(e.shader.name, @"gfx/test/spark");
    [self run:system to:496];
    XCTAssertEqual(system.activeCount, 3u);
    [self run:system to:528];
    XCTAssertEqual(system.activeCount, 0u, @"dead once its life is over");
    XCTAssertEqual(self.scene.entities.count, 0u);
    XCTAssertEqual(system.messages.count, 0u);
}

- (void)testADelayedPrimitiveIsMadeAtItsTime {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectSystem *system = [self systemOf:mp seed:1];
    UDEffectTemplate *fx = [self effect:@"Particle\n{\n\tcount 2\n\tdelay 100\n\tlife 300\n\tshaders\n\t[\n\t\tgfx/test/spark\n\t]\n}\n" dialect:mp];
    static const float origin[3] = { 0, 0, 0 };
    [self play:fx in:system origin:origin];
    XCTAssertEqual(system.scheduledCount, 2u);
    XCTAssertEqual(system.activeCount, 0u);
    [self frame:system at:112];
    XCTAssertEqual(system.scheduledCount, 2u, @"not due yet: played at 16, due at 116");
    [self frame:system at:128];
    XCTAssertEqual(system.scheduledCount, 0u);
    XCTAssertEqual(system.activeCount, 2u);
}

/// The origins drawn at @a msec of a spray played with @a seed.
- (NSArray<NSString *> *)originsOfSprayWithSeed:(unsigned)seed at:(int)msec {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectSystem *system = [self systemOf:mp seed:seed];
    UDEffectTemplate *fx = [self effect:@"Particle\n{\n\tcount 5\n\tlife 1000\n\torigin -10 -10 0 10 10 10\n"
                                        @"\tvelocity -20 -20 20 20 20 60\n\tshaders\n\t[\n\t\tgfx/test/spark\n\t]\n}\n" dialect:mp];
    static const float origin[3] = { 0, 0, 16 };
    [self play:fx in:system origin:origin];
    [self run:system to:msec];
    NSMutableArray *origins = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.scene.entities.count; i++) {
        UDEffectEntity e = [self.scene entityAt:i];
        [origins addObject:[NSString stringWithFormat:@"%.3f %.3f %.3f", e.origin[0], e.origin[1], e.origin[2]]];
    }
    return origins;
}

- (void)testTheSameSeedPlaysTheSameFrames {
    NSArray *first = [self originsOfSprayWithSeed:7 at:496];
    XCTAssertEqual(first.count, 5u);
    XCTAssertEqualObjects([self originsOfSprayWithSeed:7 at:496], first, @"a frame played again is the same frame");
    XCTAssertNotEqualObjects([self originsOfSprayWithSeed:8 at:496], first);
}

/// Where a ball dropped onto the floor is at @a msec, in @a dialect (nil:
/// not drawn).
- (NSNumber *)heightOfBallIn:(UDEffectDialect *)dialect flags:(NSString *)flags at:(int)msec {
    UDEffectSystem *system = [self systemOf:dialect seed:1];
    NSString *text = [NSString stringWithFormat:@"Particle\n{\n\tlife 3000\n\tgravity -800\n\tbounce 0.5\n\tflags %@\n"
                                                @"\tshaders\n\t[\n\t\tgfx/test/ball\n\t]\n}\n", flags];
    static const float origin[3] = { 0, 0, 64 };
    [self play:[self effect:text dialect:dialect] in:system origin:origin];
    [self run:system to:msec];
    if (self.scene.entities.count == 0) return nil;
    return @([self.scene entityAt:0].origin[2]);
}

- (void)testParticlesCollideAsEachGamesDo {
    // single player: going into the world is what traces
    NSNumber *sp = [self heightOfBallIn:[UDEffectDialect singlePlayer] flags:@"usePhysics" at:1600];
    XCTAssertNotNil(sp);
    XCTAssertGreaterThanOrEqual(sp.floatValue, 0.0f, @"on the floor, not through it");
    XCTAssertLessThan(sp.floatValue, 8.0f);
    // multiplayer: only expensive physics traces
    NSNumber *mp = [self heightOfBallIn:[UDEffectDialect multiplayer] flags:@"usePhysics" at:1600];
    XCTAssertTrue(mp == nil || mp.floatValue < 0.0f, @"through the floor: %@", mp);
    NSNumber *expensive = [self heightOfBallIn:[UDEffectDialect multiplayer] flags:@"usePhysics expensivePhysics" at:1600];
    XCTAssertNotNil(expensive);
    XCTAssertGreaterThanOrEqual(expensive.floatValue, 0.0f);
    XCTAssertLessThan(expensive.floatValue, 8.0f);
}

- (void)testAnImpactPlaysItsImpactfx {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    self.media.files = @{ @"effects/test/tick.efx": @"Sound\n{\n\tsounds\n\t[\n\t\tsound/test/tick.wav\n\t]\n}\n" };
    UDEffectSystem *system = [self systemOf:mp seed:1];
    UDEffectTemplate *fx = [self effect:@"Particle\n{\n\tlife 2000\n\tgravity -800\n\tflags usePhysics expensivePhysics impactFx impactKills\n"
                                        @"\timpactfx\n\t[\n\t\ttest/tick\n\t]\n\tshaders\n\t[\n\t\tgfx/test/ball\n\t]\n}\n" dialect:mp];
    XCTAssertEqualObjects(self.media.pathsAsked, (@[]), @"registered when played");
    static const float origin[3] = { 0, 0, 32 };
    [self play:fx in:system origin:origin];
    XCTAssertEqualObjects(self.media.pathsAsked, (@[ @"effects/test/tick.efx" ]));
    [self run:system to:800];
    XCTAssertEqualObjects(self.scene.sounds, (@[ @"sound/test/tick.wav 0 0 0" ]), @"heard where it hit");
    XCTAssertEqual(system.activeCount, 0u, @"killed by its impact");
}

- (void)testARunnerPlaysItsEffectAndAMissingOneIsSaid {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    self.media.files = @{ @"effects/test/hum.efx": @"Sound\n{\n\tsounds\n\t[\n\t\tsound/test/hum.wav\n\t]\n}\n" };
    UDEffectSystem *system = [self systemOf:mp seed:1];
    UDEffectTemplate *fx = [self effect:@"FxRunner\n{\n\tplayfx\n\t[\n\t\ttest/hum\n\t]\n}\nFxRunner\n{\n\tdelay 50\n\tplayfx\n\t[\n\t\ttest/none\n\t]\n}\n" dialect:mp];
    static const float origin[3] = { 0, 0, 8 };
    [self play:fx in:system origin:origin];
    XCTAssertEqualObjects(self.scene.sounds, (@[ @"sound/test/hum.wav 0 0 8" ]), @"heard as it is played");
    [self run:system to:96];
    XCTAssertEqualObjects(system.messages, (@[ @"an effect that could not be loaded was played" ]));
}

- (void)testADecalLandsOnTheFloorAndStays {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectSystem *system = [self systemOf:mp seed:1];
    UDEffectTemplate *fx = [self effect:@"Decal\n{\n\tsize\n\t{\n\t\tstart 16\n\t}\n\tshaders\n\t[\n\t\tgfx/test/scorch\n\t]\n}\n" dialect:mp];
    static const float origin[3] = { 0, 0, 0 };
    [self play:fx in:system origin:origin];
    XCTAssertEqual(self.floor.decalCount, 2, @"a fragment on each of the floor's two triangles");
    [self run:system to:2000];
    XCTAssertEqual(self.floor.decalCount, 2, @"kept until newer ones push it out");
    XCTAssertEqual(self.scene.polys, 2);
    [self.floor clearDecals];
    XCTAssertEqual(self.floor.decalCount, 0);
    // off the floor: no fragment to put it on
    static const float away[3] = { 1000, 0, 0 };
    [self play:fx in:[self systemOf:mp seed:1] origin:away];
    XCTAssertEqual(self.floor.decalCount, 0);
}

- (void)testAnEmitterLeavesItsEmitfxBehind {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    self.media.files = @{ @"effects/test/puff.efx": @"Particle\n{\n\tlife 1000\n\tshaders\n\t[\n\t\tgfx/test/puff\n\t]\n}\n" };
    UDEffectSystem *system = [self systemOf:mp seed:1];
    UDEffectTemplate *fx = [self effect:@"Emitter\n{\n\tlife 400\n\tvelocity 0 0 100\n\tdensity 10\n\tflags emitFx\n"
                                        @"\temitfx\n\t[\n\t\ttest/puff\n\t]\n}\n" dialect:mp];
    static const float origin[3] = { 0, 0, 0 };
    [self play:fx in:system origin:origin];
    [self run:system to:304];
    XCTAssertGreaterThan(system.activeCount, 2u, @"the emitter and the puffs along its way");
}

- (void)testLightsSoundsAndShakesAreReported {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectSystem *system = [self systemOf:mp seed:1];
    UDEffectTemplate *fx = [self effect:@"Light\n{\n\tlife 200\n\tsize\n\t{\n\t\tstart 100\n\t}\n\trgb\n\t{\n\t\tstart 1 0.5 0\n\t}\n}\n"
                                        @"CameraShake\n{\n\tlife 400\n\tintensity 2\n\tradius 300\n}\n"
                                        @"Sound\n{\n\tsounds\n\t[\n\t\tsound/test/boom.wav\n\t]\n}\n" dialect:mp];
    static const float origin[3] = { 0, 0, 0 };
    [self play:fx in:system origin:origin];
    XCTAssertEqualObjects(self.scene.lights, (@[ @"100 1 0.5 0" ]));
    XCTAssertEqualObjects(self.scene.shakes, (@[ @"2 300 400" ]));
    XCTAssertEqualObjects(self.scene.sounds, (@[ @"sound/test/boom.wav 0 0 0" ]));
    [self frame:system at:32];
    XCTAssertEqual(self.scene.lights.count, 1u, @"lit each frame it lives");
    XCTAssertEqual(self.scene.sounds.count, 1u, @"heard once");
}

- (void)testAFrameWithNoSceneDrawsAndPlaysNothing {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectSystem *system = [self systemOf:mp seed:1];
    system.scene = nil;
    UDEffectTemplate *fx = [self effect:@"Particle\n{\n\tlife 200\n\tshaders\n\t[\n\t\tgfx/test/spark\n\t]\n}\n"
                                        @"Sound\n{\n\tsounds\n\t[\n\t\tsound/test/boom.wav\n\t]\n}\n" dialect:mp];
    static const float origin[3] = { 0, 0, 0 };
    [self play:fx in:system origin:origin];
    XCTAssertEqual(system.activeCount, 1u, @"made all the same");
    XCTAssertEqual(self.scene.entities.count, 0u);
    XCTAssertEqual(self.scene.sounds.count, 0u);
}

- (void)testOpacityAndColourFollowTheLife {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectSystem *system = [self systemOf:mp seed:1];
    NSString *particle = @"Particle\n{\n\tlife 1000\n\tflags %@\n\talpha\n\t{\n\t\tstart 1\n\t\tend 0\n\t\tflags linear\n\t}\n"
                         @"\tshaders gfx/test/spark\n}\n";
    NSString *text = [[NSString stringWithFormat:particle, @"useAlpha"] stringByAppendingFormat:particle, @"depthHack"];
    static const float origin[3] = { 0, 0, 32 };
    [self play:[self effect:text dialect:mp] in:system origin:origin];
    UDEffectEntity faded = [self.scene entityAt:0];
    XCTAssertEqual(faded.rgba[3], 255, @"opaque at its start");
    [self frame:system at:516];
    faded = [self.scene entityAt:0];
    XCTAssertEqual(faded.rgba[0], 255);
    XCTAssertEqual(faded.rgba[3], 127, @"half way: half its opacity");
    UDEffectEntity darkened = [self.scene entityAt:1];
    XCTAssertEqual(darkened.rgba[0], (255 * 127) >> 8, @"without useAlpha the colour is darkened");
    XCTAssertEqual(darkened.rgba[3], 0);
    XCTAssertTrue(darkened.depthHack);
}

- (void)testAPausedFrameMakesOnlyWhatIsDoneAtOnce {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectSystem *system = [self systemOf:mp seed:1];
    UDEffectTemplate *fx = [self effect:@"Particle\n{\n\tlife 200\n\tshaders gfx/test/spark\n}\n"
                                        @"Sound\n{\n\tsounds sound/test/boom.wav\n}\n" dialect:mp];
    static const float origin[3] = { 0, 0, 0 }, up[3] = { 0, 0, 1 };
    [system adjustTime:16];
    [system adjustTime:16];         // no time passed: paused
    [system playEffect:fx origin:origin forward:up];
    [system addScheduledEffects];
    XCTAssertEqual(system.activeCount, 0u);
    XCTAssertEqual(self.scene.sounds.count, 1u);
}

- (void)testMoreThanTheSlotsEndsTheOldest {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectSystem *system = [self systemOf:mp seed:1];
    system.scene = nil;
    UDEffectTemplate *fx = [self effect:@"Particle\n{\n\tcount 1801\n\tlife 1000\n}\n" dialect:mp];
    static const float origin[3] = { 0, 0, 0 };
    [self play:fx in:system origin:origin];
    XCTAssertEqual(system.activeCount, 1800u);
    XCTAssertEqualObjects(system.messages, (@[ @"more than 1800 effects at once: the oldest slot's effect is ended" ]));
}

- (void)testADecalPushedOutFadesForASecond {
    UDEffectDialect *mp = [UDEffectDialect multiplayer];
    UDEffectSystem *system = [self systemOf:mp seed:1];
    self.floor.markCount = 1;
    UDEffectTemplate *fx = [self effect:@"Decal\n{\n\tsize\n\t{\n\t\tstart 16\n\t}\n\tshaders gfx/test/scorch\n}\n" dialect:mp];
    static const float origin[3] = { 0, 0, 0 }, up[3] = { 0, 0, 1 };
    [self play:fx in:system origin:origin];
    XCTAssertEqual(self.floor.decalCount, 2);
    [system adjustTime:100];
    self.floor.time = 100;
    [system playEffect:fx origin:origin forward:up];
    XCTAssertEqual(self.floor.decalCount, 4, @"the new one, and the one it pushed out fading");
    self.floor.time = 1099;
    XCTAssertEqual(self.floor.decalCount, 4);
    self.floor.time = 1100;
    XCTAssertEqual(self.floor.decalCount, 2, @"gone a second later");
}

#pragma mark - The renderer's scene

- (UDRefDef)view {
    UDRefDef refdef;
    memset(&refdef, 0, sizeof(refdef));
    refdef.width = 640;
    refdef.height = 480;
    refdef.fovX = 90;
    refdef.fovY = 73.74f;
    refdef.vieworg[0] = 128;
    // looking down -X: forward, left, up
    refdef.viewaxis[0][0] = -1;
    refdef.viewaxis[1][1] = -1;
    refdef.viewaxis[2][2] = 1;
    return refdef;
}

- (void)testTheSceneDrawsSpritesCylindersAndPolys {
    UDShaderRenderer *renderer = [[UDShaderRenderer alloc] initWithGame:UDGameTypeJediAcademy fileSystem:nil];
    // an image there is with no files: the renderer's own
    UDShaderParser *shader = [[UDShaderParser alloc] initWithText:@"{\n\t{\n\t\tmap *white\n\t\tblendFunc GL_ONE GL_ONE\n\t}\n}\n"
                                                             name:@"gfx/test/spark" game:UDGameTypeJediAcademy fileSystem:nil];
    UDRefDef refdef = [self view];

    UDRefEntity sprite;
    memset(&sprite, 0, sizeof(sprite));
    sprite.reType = UDRefEntitySprite;
    sprite.radius = 8;
    sprite.customShader = shader;
    memset(sprite.shaderRGBA, 255, 4);
    [renderer clearScene];
    [renderer addRefEntityToScene:&sprite];
    UDTriangleList *list = [[UDTriangleList alloc] init];
    [renderer renderScene:&refdef into:list];
    XCTAssertNil(renderer.problem);
    XCTAssertEqual(list.count, 2u, @"a sprite is a quad");

    UDRefEntity cylinder = sprite;
    cylinder.reType = UDRefEntityCylinder;
    cylinder.axis[0][2] = 1;
    cylinder.radius = 8;
    cylinder.rotation = 8;              // its top's radius
    cylinder.oldorigin[2] = 32;         // its height (the length)
    [renderer clearScene];
    [renderer addRefEntityToScene:&cylinder];
    list = [[UDTriangleList alloc] init];
    [renderer renderScene:&refdef into:list];
    XCTAssertGreaterThan(list.count, 2u, @"a cylinder is a ring of quads");

    UDPolyVert verts[4];
    memset(verts, 0, sizeof(verts));
    const float corners[4][2] = { { -8, -8 }, { 8, -8 }, { 8, 8 }, { -8, 8 } };
    for (int i = 0; i < 4; i++) {
        verts[i].xyz[1] = corners[i][0];
        verts[i].xyz[2] = corners[i][1];
        memset(verts[i].modulate, 255, 4);
    }
    [renderer clearScene];
    [renderer addPolyToScene:shader verts:verts count:4];
    list = [[UDTriangleList alloc] init];
    [renderer renderScene:&refdef into:list];
    XCTAssertEqual(list.count, 2u, @"a four-cornered poly is a fan of two");

    // a scene cleared draws nothing
    [renderer clearScene];
    list = [[UDTriangleList alloc] init];
    [renderer renderScene:&refdef into:list];
    XCTAssertEqual(list.count, 0u);
}

/// The triangles @a entity is drawn with, alone in a scene at @a time ms.
- (UDTriangleList *)trianglesOfEntity:(const UDRefEntity *)entity renderer:(UDShaderRenderer *)renderer time:(int)time {
    UDRefDef refdef = [self view];
    refdef.time = time;
    [renderer clearScene];
    [renderer addRefEntityToScene:entity];
    UDTriangleList *list = [[UDTriangleList alloc] init];
    [renderer renderScene:&refdef into:list];
    XCTAssertNil(renderer.problem);
    return list;
}

- (void)testEveryKindOfEntityIsDrawn {
    UDShaderRenderer *renderer = [[UDShaderRenderer alloc] initWithGame:UDGameTypeJediAcademy fileSystem:nil];
    UDShaderParser *shader = [[UDShaderParser alloc] initWithText:@"{\n\t{\n\t\tmap *white\n\t\trgbGen vertex\n\t}\n}\n"
                                                             name:@"gfx/test/vertex" game:UDGameTypeJediAcademy fileSystem:nil];
    UDRefEntity entity;
    memset(&entity, 0, sizeof(entity));
    entity.customShader = shader;
    entity.shaderRGBA[0] = 255;
    entity.shaderRGBA[1] = 128;
    entity.shaderRGBA[3] = 255;

    UDRefEntity quad = entity;
    quad.reType = UDRefEntityOrientedQuad;
    quad.radius = 8;
    quad.rotation = 45;
    quad.axis[0][0] = 1;
    quad.axis[1][1] = 1;
    quad.axis[2][2] = 1;
    XCTAssertEqual([self trianglesOfEntity:&quad renderer:renderer time:0].count, 2u, @"an oriented quad is a quad");

    UDRefEntity line = entity;
    line.reType = UDRefEntityLine;
    line.radius = 2;
    line.oldorigin[2] = 64;
    UDTriangleList *lineList = [self trianglesOfEntity:&line renderer:renderer time:0];
    XCTAssertEqual(lineList.count, 2u, @"a line is a band of two triangles");
    const UDScreenVert *corner = &lineList.triangles[0].v[0];
    XCTAssertEqualWithAccuracy(corner->r / corner->invW, 1.0f, 1e-3, @"the entity's colour on its vertices");
    XCTAssertEqualWithAccuracy(corner->g / corner->invW, 128 / 255.0f, 1e-3);

    UDRefEntity cylinder = entity;
    cylinder.reType = UDRefEntityCylinder;
    cylinder.axis[0][2] = 1;
    cylinder.radius = 8;
    cylinder.rotation = 4;
    cylinder.oldorigin[2] = 32;
    // 32 sides less one for each 1024th of the way to its middle (about 129 units)
    XCTAssertEqual([self trianglesOfEntity:&cylinder renderer:renderer time:0].count, 2u * 27,
                   @"27 sides of two triangles");

    UDRefEntity bolt = entity;
    bolt.reType = UDRefEntityElectricity;
    bolt.radius = 2;
    bolt.oldorigin[2] = 100;
    bolt.axis[0][0] = 0.5f;         // chaos
    bolt.axis[0][1] = 1000;         // its life, ms
    bolt.axis[0][2] = 1500;         // its end, ms
    bolt.frame = 7;
    XCTAssertEqual([self trianglesOfEntity:&bolt renderer:renderer time:0].count, 5u * 3 * 2,
                   @"five steps of 20 units, three segments each");
    bolt.renderfx = UDRenderFxGrow | UDRenderFxTapered | UDRenderFxForked;
    XCTAssertEqual([self trianglesOfEntity:&bolt renderer:renderer time:1000].count, 2u * 3 * 2,
                   @"half grown: 50 units, two steps; no forks");
    XCTAssertEqual([self trianglesOfEntity:&bolt renderer:renderer time:500].count, 0u, @"not grown yet");

    UDRefEntity model = entity;
    model.reType = UDRefEntityModel;
    XCTAssertEqual([self trianglesOfEntity:&model renderer:renderer time:0].count, 0u, @"models are not drawn");
}

- (void)testTheSceneSortsByTheShadersSort {
    UDShaderRenderer *renderer = [[UDShaderRenderer alloc] initWithGame:UDGameTypeJediAcademy fileSystem:nil];
    UDShaderParser *additive = [[UDShaderParser alloc] initWithText:@"{\n\t{\n\t\tmap *white\n\t\tblendFunc add\n\t}\n}\n"
                                                               name:@"gfx/test/add" game:UDGameTypeJediAcademy fileSystem:nil];
    UDShaderParser *opaque = [[UDShaderParser alloc] initWithText:@"{\n\t{\n\t\tmap *default\n\t}\n}\n"
                                                             name:@"gfx/test/solid" game:UDGameTypeJediAcademy fileSystem:nil];
    UDRefEntity sprite;
    memset(&sprite, 0, sizeof(sprite));
    sprite.reType = UDRefEntitySprite;
    sprite.radius = 8;
    memset(sprite.shaderRGBA, 255, 4);
    UDRefEntity first = sprite, second = sprite;
    first.customShader = additive;
    second.customShader = opaque;
    UDRefDef refdef = [self view];
    [renderer clearScene];
    [renderer addRefEntityToScene:&first];
    [renderer addRefEntityToScene:&second];
    UDTriangleList *list = [[UDTriangleList alloc] init];
    [renderer renderScene:&refdef into:list];
    XCTAssertEqual(list.count, 4u);
    XCTAssertEqual(list.triangles[0].drawStateBits, 0, @"the opaque one first (sort 3), though added last");
    XCTAssertNotEqual(list.triangles[2].drawStateBits, 0, @"then the additive one (sort 15)");
}

- (void)testARotationIsRightHanded {
    const float axis[3] = { 0, 0, 1 }, x[3] = { 1, 0, 0 };
    float out[3];
    UDQRotateAboutAxis(out, axis, x, 90);
    XCTAssertEqualWithAccuracy(out[0], 0, 1e-6);
    XCTAssertEqualWithAccuracy(out[1], 1, 1e-6);
    XCTAssertEqualWithAccuracy(out[2], 0, 1e-6);
    float right[3], up[3];
    UDQMakeNormalVectors(axis, right, up);
    XCTAssertEqualWithAccuracy(right[0], 1, 1e-6);
    XCTAssertEqualWithAccuracy(up[1], -1, 1e-6);
}

@end

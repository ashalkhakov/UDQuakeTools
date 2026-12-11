/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectPreview.m
 */

#import "UDEffectPreview.h"
#import "UDEffectFile.h"
#import "UDEffectDialect.h"
#import "UDEffectFloor.h"
#import "UDGuiGLView.h"
#import "UDShaderParser.h"
#import "UDShaderRenderer.h"
#import "UDSoftwareRenderer.h"
#import "UDImageProgram.h"
#import "UDImageAppKit.h"
#import "UDGameWorkspace.h"
#import "UDGameProfile.h"
#import "idFileSystem.h"
#import "idDeclManager.h"
#include <math.h>

/// A frame of the game's (the client's at 60 Hz, near enough).
static const int UDEffectFrameMsec = 16;
/// The system's time when the effect plays: its first frame's.
static const int UDEffectStartTime = 16;
/// The picture: the game's screen.
static const int UDEffectPictureWidth = 640, UDEffectPictureHeight = 480;
/// The floor's grid: a line every so many units, so far each way.
static const float UDEffectGridStep = 32, UDEffectGridExtent = 256;

/// The effects' view as the renderer's.
static UDEffectView UDEffectViewOfRefDef( const UDRefDef *refdef ) {
    UDEffectView view;
    memset( &view, 0, sizeof view );
    view.width = refdef->width;
    view.height = refdef->height;
    view.fovX = refdef->fovX;
    view.fovY = refdef->fovY;
    memcpy( view.origin, refdef->vieworg, sizeof view.origin );
    memcpy( view.axis, refdef->viewaxis, sizeof view.axis );
    view.time = refdef->time;
    return view;
}

/// What the renderer draws an effect's primitive as (a model: not drawn).
static UDRefEntityType UDRefEntityTypeOfKind( UDEffectEntityKind kind ) {
    switch ( kind ) {
        case UDEffectEntitySprite: return UDRefEntitySprite;
        case UDEffectEntityOrientedQuad: return UDRefEntityOrientedQuad;
        case UDEffectEntityLine: return UDRefEntityLine;
        case UDEffectEntityCylinder: return UDRefEntityCylinder;
        case UDEffectEntityElectricity: return UDRefEntityElectricity;
        case UDEffectEntityModel: break;
    }
    return UDRefEntityModel;
}

/// An effect's primitive as the renderer's entity: a cylinder's radius at
/// its end is the entity's radius, at its origin the entity's rotation (as
/// the game hands its sizes over); a bolt's numbers go in axis[0] and frame.
static UDRefEntity UDRefEntityOfEffectEntity( const UDEffectEntity *entity ) {
    UDRefEntity e;
    memset( &e, 0, sizeof e );
    e.reType = UDRefEntityTypeOfKind( entity->kind );
    if ( entity->depthHack ) e.renderfx |= UDRenderFxDepthHack;
    memcpy( e.origin, entity->origin, sizeof e.origin );
    memcpy( e.oldorigin, entity->end, sizeof e.oldorigin );
    memcpy( e.axis, entity->axis, sizeof e.axis );
    e.customShader = entity->shader;
    memcpy( e.shaderRGBA, entity->rgba, sizeof e.shaderRGBA );
    memcpy( e.shaderTexCoord, entity->texCoord, sizeof e.shaderTexCoord );
    e.radius = entity->radius;
    e.rotation = entity->rotation;
    e.shaderTime = entity->shaderTime;
    switch ( entity->kind ) {
        case UDEffectEntityCylinder:
            e.rotation = entity->radius2;
            break;
        case UDEffectEntityElectricity:
            e.axis[0][0] = entity->boltChaos;
            e.axis[0][1] = (float)entity->boltLife;
            e.axis[0][2] = (float)entity->boltEndTime;
            e.frame = entity->boltSeed;
            if ( entity->boltBranches ) e.renderfx |= UDRenderFxForked;
            if ( entity->boltTapers ) e.renderfx |= UDRenderFxTapered;
            if ( entity->boltGrows ) e.renderfx |= UDRenderFxGrow;
            break;
        default:
            break;
    }
    return e;
}

/// The timer's target: the preview, not held (the preview holds the timer).
@interface UDEffectPreviewTicker : NSObject
@property (nonatomic, weak) UDEffectPreview *preview;
- (void)tick:(NSTimer *)timer;
@end

/// Where the frames played to catch up go: nothing drawn; the sounds
/// listed (the preview names them, it plays none) and the camera's shakes
/// kept (they last past their frame).
@interface UDEffectQuietScene : NSObject <UDEffectScene>
@property (nonatomic, weak) id<UDEffectScene> scene;
@end

/// A camera shake going on.
@interface UDEffectShake : NSObject
@property (nonatomic) int start, duration;
@property (nonatomic) float intensity;
@end

/// A picture over the scene (Draw2DEffects').
@interface UDEffectPicture : NSObject
@property (nonatomic) float x, y, w, h;
@property (nonatomic) float *color;    // 4
@property (nonatomic, strong, nullable) UDShaderParser *shader;
@end

@interface UDEffectPreview ()
@property (nonatomic, weak) NSImageView *imageView;
@property (nonatomic, strong, nullable) UDGameWorkspace *workspace;
@property (nonatomic, strong, nullable) UDGuiGLView *glView;
@property (nonatomic, strong) UDEffectSystem *system;
@property (nonatomic, strong) UDEffectFloor *floor;
@property (nonatomic, strong) UDShaderRenderer *renderer;
@property (nonatomic, strong) UDEffectQuietScene *quietScene;
@property (nonatomic, strong, nullable) NSTimer *timer;
@property (nonatomic, strong) NSDate *start;
@property (nonatomic, readwrite) int time;
@property (nonatomic, readwrite) int span;
@property (nonatomic, readwrite, strong, nullable) UDTriangleList *triangles;
@property (nonatomic, readwrite) NSUInteger activeCount, lightCount, pictureCount;
@property (nonatomic, readwrite, copy) NSString *notes;
/// Shaders by their names (lower case, no extension); NSNull for the default.
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *shaders;
/// Each shader's picture (pictureOfShaderNamed:), NSNull for none.
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *shaderPictures;
/// The other effect files by their paths (lower case); NSNull where none is.
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *otherFiles;
@property (nonatomic, strong) UDShaderParser *floorShader, *lightShader, *markerShader;
@property (nonatomic, strong) NSMutableArray<UDEffectShake *> *shakes;
/// What was heard: [name, time] each.
@property (nonatomic, strong) NSMutableArray<NSArray *> *sounds;
@property (nonatomic, strong) NSMutableArray<UDEffectPicture *> *pictures;
/// The time played to (-1: the effect not played yet).
@property (nonatomic) int simulated;
/// The file or the seed changed: played again from the start.
@property (nonatomic) BOOL stale;
/// The timer's: the frame of the time it is, if it plays and is shown.
- (void)tick;
@end

@implementation UDEffectPreviewTicker

- (void)tick:(NSTimer *)timer {
    UDEffectPreview *preview = self.preview;
    if (preview == nil) {
        [timer invalidate];
        return;
    }
    [preview tick];
}

@end

@implementation UDEffectQuietScene
- (void)addRefEntity:(const UDEffectEntity *)entity model:(NSString *)model {}
- (void)addPoly:(UDShaderParser *)shader verts:(const UDEffectVertex *)verts count:(int)count {}
- (void)addLightAt:(const float *)origin radius:(float)radius red:(float)red green:(float)green blue:(float)blue {}
- (void)add2DPictureX:(float)x y:(float)y w:(float)w h:(float)h color:(const float *)color shader:(UDShaderParser *)shader {}
- (void)playSound:(NSString *)sound at:(const float *)origin volume:(int)volume radius:(int)radius {
    [self.scene playSound:sound at:origin volume:volume radius:radius];
}
- (void)shakeCameraAt:(const float *)origin intensity:(float)intensity radius:(int)radius time:(int)time {
    [self.scene shakeCameraAt:origin intensity:intensity radius:radius time:time];
}
@end

@implementation UDEffectShake
@end

@implementation UDEffectPicture {
    float _rgba[4];
}
- (float *)color {
    return _rgba;
}
- (void)setColor:(float *)color {
    memcpy(_rgba, color, sizeof _rgba);
}
@end

@implementation UDEffectPreview {
    /// The effect's axes: forward (up from the floor), right, up.
    float _axis[3][3];
    UDGameType _shaderGame;     // the dialect its shaders are read in
}

- (instancetype)initWithImageView:(NSImageView *)imageView workspace:(UDGameWorkspace *)workspace {
    self = [super init];
    if (self) {
        _imageView = imageView;
        _workspace = workspace;
        _dialect = [UDEffectDialect multiplayer];
        _seed = 1;
        _yaw = 30;
        _pitch = 20;
        _distance = 192;
        _showsFloor = YES;
        _shaders = [NSMutableDictionary dictionary];
        _shaderPictures = [NSMutableDictionary dictionary];
        _otherFiles = [NSMutableDictionary dictionary];
        _shakes = [NSMutableArray array];
        _sounds = [NSMutableArray array];
        _pictures = [NSMutableArray array];
        _notes = @"";
        _span = 1000;
        // MakeNormalVectors( { 0, 0, 1 }, right, up ), as PlayEffect( id, origin, fwd ) makes them
        _axis[0][2] = 1;
        _axis[1][0] = 1;
        _axis[2][1] = -1;
        _simulated = -1;
        _stale = YES;
        // the shaders read in the dialect the workspace's profile says (an
        // effect's are Jedi Academy's where there is no workspace)
        _shaderGame = workspace ? workspace.profile.shaderDialect : UDGameTypeJediAcademy;
        _renderer = [[UDShaderRenderer alloc] initWithGame:_shaderGame fileSystem:workspace.fileSystem];
        _floor = [[UDEffectFloor alloc] initWithHeight:0 extent:UDEffectGridExtent * 2];
        _system = [[UDEffectSystem alloc] initWithDialect:_dialect media:self];
        _system.world = _floor;
        _quietScene = [[UDEffectQuietScene alloc] init];
        _quietScene.scene = self;
        // the floor's grid: its vertices' colours; a light's dot: its colour, added
        _floorShader = [[UDShaderParser alloc] initWithText:@"{\n\t{\n\t\tmap *white\n\t\trgbGen vertex\n\t}\n}\n"
                                                       name:@"preview/floor" game:_shaderGame fileSystem:nil];
        _lightShader = [[UDShaderParser alloc] initWithText:@"{\n\t{\n\t\tmap *white\n\t\tblendFunc GL_ONE GL_ONE\n\t\trgbGen entity\n\t}\n}\n"
                                                       name:@"preview/light" game:_shaderGame fileSystem:nil];
        _markerShader = [[UDShaderParser alloc] initWithText:@"{\n\tnopicmip\n\t{\n\t\tmap *white\n\t\trgbGen vertex\n\t}\n}\n"
                                                        name:@"preview/marker" game:_shaderGame fileSystem:nil];
        _playing = YES;
        _start = [NSDate date];
        // GL over the image view, where there is GL
        _glView = [UDGuiGLView viewWithFrame:imageView.frame];
        if (_glView != nil && imageView.superview != nil) {
            _glView.autoresizingMask = imageView.autoresizingMask;
            _glView.toolTip = imageView.toolTip;
            [imageView.superview addSubview:_glView positioned:NSWindowAbove relativeTo:imageView];
            imageView.hidden = YES;
        } else {
            _glView = nil;
        }
        UDEffectPreviewTicker *ticker = [[UDEffectPreviewTicker alloc] init];
        ticker.preview = self;
        _timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 30 target:ticker selector:@selector(tick:) userInfo:nil repeats:YES];
    }
    return self;
}

- (void)dealloc {
    [_timer invalidate];
}

- (void)tick {
    if (self.imageView.window == nil || !self.playing) return;     // not shown, or paused
    int elapsed = (int)(-[self.start timeIntervalSinceNow] * 1000);
    [self renderAtTime:elapsed % MAX(self.span, 1)];
}

#pragma mark - What plays

- (nullable UDEffectTemplate *)playedTemplate {
    return [self.effectFile templateOfDialect:self.dialect];
}

- (void)setEffectFile:(UDEffectFile *)effectFile {
    _effectFile = effectFile;
    [self _changed];
}

- (void)setDialect:(UDEffectDialect *)dialect {
    if (dialect == _dialect) return;
    _dialect = dialect;
    UDEffectSystem *system = [[UDEffectSystem alloc] initWithDialect:dialect media:self];
    system.world = self.floor;
    self.system = system;
    [self.otherFiles removeAllObjects];
    [self _changed];
}

- (void)setSeed:(unsigned int)seed {
    _seed = seed;
    [self _changed];
}

/// Played again to the time it is at.
- (void)_changed {
    self.stale = YES;
    self.span = [self _spanOfTemplate:[self playedTemplate]];
    [self renderAtTime:MIN(self.time, self.span - 1)];
}

- (int)_spanOfTemplate:(nullable UDEffectTemplate *)fx {
    int span = fx.repeatDelay > 0 ? fx.repeatDelay : [self _endOfTemplate:fx depth:0] + 250;
    return MIN(MAX(span, 250), 60000);
}

/// When what @a fx makes is over (what its primitives play, @a depth
/// effects down: as late as it could be).
- (int)_endOfTemplate:(nullable UDEffectTemplate *)fx depth:(int)depth {
    int end = 0;
    for (UDPrimitiveTemplate *primitive in fx.primitives) {
        int last = (int)(MAX(primitive.spawnDelay.min, primitive.spawnDelay.max) + MAX(primitive.life.min, primitive.life.max));
        int played = 0;
        if (depth < 3) {
            NSMutableArray<NSString *> *names = [NSMutableArray array];
            [names addObjectsFromArray:primitive.playFx];
            [names addObjectsFromArray:primitive.impactFx];
            [names addObjectsFromArray:primitive.deathFx];
            [names addObjectsFromArray:primitive.emitterFx];
            for (NSString *name in names) {
                UDEffectTemplate *other = [self effectAtPath:[self.dialect pathOfEffectNamed:name] dialect:self.dialect];
                if (other != fx) played = MAX(played, [self _endOfTemplate:other depth:depth + 1]);
            }
        }
        end = MAX(end, last + played);
    }
    return end;
}

#pragma mark - Playing

- (void)setPlaying:(BOOL)playing {
    if (playing && !_playing) {
        // on from where it was
        self.start = [NSDate dateWithTimeIntervalSinceNow:-self.time / 1000.0];
    }
    _playing = playing;
}

- (void)seekTo:(int)msec {
    self.playing = NO;
    [self renderAtTime:msec];
}

- (void)restart {
    self.start = [NSDate date];
    self.stale = YES;
    if (!self.playing) [self renderAtTime:0];
}

/// The effect played from its start: nothing alive, the floor clean.
- (void)_startOver {
    [self.system resetWithSeed:self.seed];
    [self.floor clearDecals];
    [self.shakes removeAllObjects];
    [self.sounds removeAllObjects];
    self.simulated = -1;
    self.stale = NO;
}

/// The frame at @a msec played, into @a scene.
- (void)_playFrame:(int)msec into:(id<UDEffectScene>)scene {
    UDEffectSystem *system = self.system;
    system.scene = scene;
    int now = msec + UDEffectStartTime;
    self.floor.time = now;
    [system adjustTime:now];
    if (self.simulated < 0) {
        const float origin[3] = { 0, 0, 0 };
        [system playEffect:[self playedTemplate] origin:origin axis:(const float (*)[3])_axis];
    }
    [system addScheduledEffects];
    system.scene = nil;
    self.simulated = msec;
}

- (void)renderAtTime:(int)msec {
    msec = MAX(msec, 0);
    if (self.stale || msec < self.simulated) [self _startOver];
    if (msec != self.simulated) {
        // the frames before it, not drawn
        int from = self.simulated < 0 ? 0 : self.simulated + UDEffectFrameMsec;
        for (int t = from; t < msec; t += UDEffectFrameMsec) [self _playFrame:t into:self.quietScene];
        self.time = msec;
        UDShaderRenderer *renderer = self.renderer;
        [renderer clearScene];
        [self.pictures removeAllObjects];
        self.lightCount = 0;
        if (self.showsFloor) [self _addFloor];
        UDRefDef view = [self _refdefShaken:NO];
        self.system.refdef = UDEffectViewOfRefDef( &view );
        [self _playFrame:msec into:self];
        [self.floor addDecalsTo:self];
        self.activeCount = self.system.activeCount;
        self.pictureCount = self.pictures.count;
    }
    [self _draw];
}

/// The scene as it is drawn again (the camera moved).
- (void)_draw {
    UDShaderRenderer *renderer = self.renderer;
    UDRefDef refdef = [self _refdefShaken:YES];
    UDTriangleList *list = [[UDTriangleList alloc] init];
    [renderer renderScene:&refdef into:list];
    if (self.pictures.count > 0) {
        renderer.size = UDEffectPictureWidth;
        [renderer begin2DInto:list time:refdef.time * 0.001];
        for (UDEffectPicture *picture in self.pictures) {
            [renderer setColor2D:picture.color];
            if (picture.shader != nil) {
                [renderer stretchPicX:picture.x y:picture.y w:picture.w h:picture.h s1:0 t1:0 s2:1 t2:1 shader:picture.shader];
            }
        }
        [renderer end2D];
    }
    [self _addMarkerTo:list refdef:&refdef];
    self.triangles = list;
    self.notes = [self _notes];

    UDGuiGLView *glView = self.glView;
    if (glView != nil) {
        // the picture fitted into the view, 4:3, in its middle
        NSRect bounds = glView.bounds;
        CGFloat scale = MIN(NSWidth(bounds) / UDEffectPictureWidth, NSHeight(bounds) / UDEffectPictureHeight);
        CGFloat w = floor(UDEffectPictureWidth * scale), h = floor(UDEffectPictureHeight * scale);
        glView.pictureSize = NSMakeSize(UDEffectPictureWidth, UDEffectPictureHeight);
        glView.guiRect = NSMakeRect(floor((NSWidth(bounds) - w) / 2), floor((NSHeight(bounds) - h) / 2), w, h);
        glView.triangles = list;
    } else if (self.imageView != nil) {
        NSBitmapImageRep *rep = [self softwarePicture];
        NSImage *picture = [[NSImage alloc] initWithSize:NSMakeSize(rep.pixelsWide, rep.pixelsHigh)];
        [picture addRepresentation:rep];
        self.imageView.image = picture;
    }
    [self.transport update];
    id target = self.target;
    if (target != nil && self.action != NULL) [NSApp sendAction:self.action to:target from:self];
}

- (NSString *)_notes {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSString *message in self.system.messages) {
        NSString *line = [message stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (line.length > 0 && ![lines containsObject:line]) [lines addObject:line];
    }
    if (self.renderer.problem != nil) [lines addObject:self.renderer.problem];
    for (UDPrimitiveTemplate *primitive in [self playedTemplate].primitives) {
        if (primitive.models.count > 0) {
            [lines addObject:@"Models are not drawn."];
            break;
        }
    }
    return [lines componentsJoinedByString:@"\n"];
}

- (NSArray<NSString *> *)recentSounds {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSArray *heard in self.sounds) {
        int at = [heard[1] intValue];
        if (at <= self.time && at > self.time - 1000) [names addObject:heard[0]];
    }
    return names;
}

#pragma mark - The view

/// The camera's view, looking at the effect from where it orbits (shaken
/// as the shakes going on shake it, if @a shaken).
- (UDRefDef)_refdefShaken:(BOOL)shaken {
    UDRefDef refdef;
    memset(&refdef, 0, sizeof refdef);
    refdef.width = UDEffectPictureWidth;
    refdef.height = UDEffectPictureHeight;
    refdef.fovX = 90;
    refdef.fovY = (float)(atan(tan(M_PI / 4) * UDEffectPictureHeight / UDEffectPictureWidth) * 360 / M_PI);
    refdef.time = self.time + UDEffectStartTime;
    float yaw = self.yaw * (float)M_PI / 180, pitch = self.pitch * (float)M_PI / 180;
    const float target[3] = { 0, 0, 24 };
    float *forward = refdef.viewaxis[0], *left = refdef.viewaxis[1], *up = refdef.viewaxis[2];
    forward[0] = -cosf(pitch) * cosf(yaw);
    forward[1] = -cosf(pitch) * sinf(yaw);
    forward[2] = -sinf(pitch);
    // left: the world's up × forward; up: forward × left
    float length = sqrtf(forward[0] * forward[0] + forward[1] * forward[1]);
    left[0] = -forward[1] / length;
    left[1] = forward[0] / length;
    left[2] = 0;
    up[0] = forward[1] * left[2] - forward[2] * left[1];
    up[1] = forward[2] * left[0] - forward[0] * left[2];
    up[2] = forward[0] * left[1] - forward[1] * left[0];
    for (int i = 0; i < 3; i++) refdef.vieworg[i] = target[i] - forward[i] * self.distance;
    if (shaken) {
        float amount = 0;
        for (UDEffectShake *shake in self.shakes) {
            int into = self.time + UDEffectStartTime - shake.start;
            if (into < 0 || into >= shake.duration) continue;
            amount += shake.intensity * (1 - (float)into / shake.duration);
        }
        if (amount > 0) {
            // a wobble the time decides: the same frame, the same shake
            float t = refdef.time * 0.001f;
            refdef.vieworg[0] += amount * sinf(t * 47.0f);
            refdef.vieworg[1] += amount * sinf(t * 53.0f + 1.3f);
            refdef.vieworg[2] += amount * sinf(t * 59.0f + 2.1f);
        }
    }
    return refdef;
}

- (void)setYaw:(float)yaw {
    _yaw = fmodf(yaw, 360);
}

- (void)setPitch:(float)pitch {
    _pitch = MIN(MAX(pitch, -89), 89);
}

- (void)setDistance:(float)distance {
    _distance = MIN(MAX(distance, 16), 4096);
}

- (void)orbitByX:(CGFloat)dx y:(CGFloat)dy {
    self.yaw -= (float)dx * 0.5f;
    self.pitch += (float)dy * 0.5f;
    [self _draw];
}

- (void)zoomBy:(CGFloat)factor {
    self.distance *= (float)factor;
    [self _draw];
}

- (void)setShowsFloor:(BOOL)showsFloor {
    _showsFloor = showsFloor;
    self.stale = YES;
    [self renderAtTime:self.time];
}

/// The floor's grid: thin quads on it, the X and Y axes coloured.
- (void)_addFloor {
    const float half = 0.6f;
    for (float at = -UDEffectGridExtent; at <= UDEffectGridExtent; at += UDEffectGridStep) {
        BOOL axis = at == 0;
        unsigned char x[4] = { 60, 60, 60, 255 }, y[4] = { 60, 60, 60, 255 };
        if (axis) {
            x[0] = 150; x[1] = 60; x[2] = 60;       // along X: red
            y[0] = 60; y[1] = 150; y[2] = 60;       // along Y: green
        }
        const float alongX[4][2] = { { -UDEffectGridExtent, at - half }, { UDEffectGridExtent, at - half },
                                     { UDEffectGridExtent, at + half }, { -UDEffectGridExtent, at + half } };
        const float alongY[4][2] = { { at - half, -UDEffectGridExtent }, { at + half, -UDEffectGridExtent },
                                     { at + half, UDEffectGridExtent }, { at - half, UDEffectGridExtent } };
        [self _addFloorQuad:alongX color:x];
        [self _addFloorQuad:alongY color:y];
    }
}

- (void)_addFloorQuad:(const float (*)[2])corners color:(const unsigned char *)color {
    UDPolyVert verts[4];
    memset(verts, 0, sizeof verts);
    for (int i = 0; i < 4; i++) {
        verts[i].xyz[0] = corners[i][0];
        verts[i].xyz[1] = corners[i][1];
        memcpy(verts[i].modulate, color, 4);
    }
    [self.renderer addPolyToScene:self.floorShader verts:verts count:4];
}

- (NSBitmapImageRep *)softwarePicture {
    UDSoftwareRenderer *software = [[UDSoftwareRenderer alloc] initWithWidth:UDEffectPictureWidth height:UDEffectPictureHeight
                                                                 declManager:nil fileSystem:nil];
    const float black[4] = { 0, 0, 0, 1 };
    [software clearToColor:black];
    if (self.triangles != nil) [software drawTriangles:self.triangles];
    UDImage *image = [software image];
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:image.width pixelsHigh:image.height
                                                                 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
                                                                colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:image.width * 4
                                                                  bitsPerPixel:32];
    memcpy(rep.bitmapData, image.pixels.bytes, (size_t)(image.width * image.height * 4));
    // opaque, as the screen shows it
    for (int i = 0; i < image.width * image.height; i++) rep.bitmapData[i * 4 + 3] = 255;
    return rep;
}

#pragma mark - Origins

- (const float (*)[3])axis {
    return (const float (*)[3])_axis;
}

- (void)setMarkedPrimitive:(UDPrimitiveTemplate *)markedPrimitive {
    _markedPrimitive = markedPrimitive;
    [self _draw];
}

/// @a primitive's origin as written: the middle of its range.
static void UDMiddleOfOrigin(UDPrimitiveTemplate *primitive, float *middle) {
    middle[0] = (primitive.origin1X.min + primitive.origin1X.max) * 0.5f;
    middle[1] = (primitive.origin1Y.min + primitive.origin1Y.max) * 0.5f;
    middle[2] = (primitive.origin1Z.min + primitive.origin1Z.max) * 0.5f;
}

- (void)worldOrigin:(float *)origin ofPrimitive:(UDPrimitiveTemplate *)primitive {
    float written[3];
    UDMiddleOfOrigin(primitive, written);
    if (primitive.spawnFlags & UDFxCheapOrgCalc) {
        memcpy(origin, written, sizeof written);       // the world's axes
        return;
    }
    for (int i = 0; i < 3; i++) origin[i] = written[0] * _axis[0][i] + written[1] * _axis[1][i] + written[2] * _axis[2][i];
}

- (void)originChange:(float *)change ofPrimitive:(UDPrimitiveTemplate *)primitive
            forDragX:(CGFloat)dx y:(CGFloat)dy inViewOfHeight:(CGFloat)height {
    UDRefDef refdef = [self _refdefShaken:NO];
    float at[3];
    [self worldOrigin:at ofPrimitive:primitive];
    // its distance along the view: units a point there
    float depth = 0;
    for (int i = 0; i < 3; i++) depth += (at[i] - refdef.vieworg[i]) * refdef.viewaxis[0][i];
    depth = MAX(depth, 1);
    float perPoint = 2 * depth * tanf(refdef.fovY * (float)M_PI / 360) / (float)MAX(height, 1);
    // right is −left; down is −up
    float world[3];
    for (int i = 0; i < 3; i++) {
        world[i] = (-refdef.viewaxis[1][i] * (float)dx - refdef.viewaxis[2][i] * (float)dy) * perPoint;
    }
    if (primitive.spawnFlags & UDFxCheapOrgCalc) {
        memcpy(change, world, sizeof world);
        return;
    }
    for (int a = 0; a < 3; a++) change[a] = world[0] * _axis[a][0] + world[1] * _axis[a][1] + world[2] * _axis[a][2];
}

/// The marked primitive's cross, over the picture.
- (void)_addMarkerTo:(UDTriangleList *)list refdef:(const UDRefDef *)refdef {
    UDPrimitiveTemplate *primitive = self.markedPrimitive;
    if (primitive == nil) return;
    float at[3], p[3];
    [self worldOrigin:at ofPrimitive:primitive];
    for (int i = 0; i < 3; i++) p[i] = at[i] - refdef->vieworg[i];
    float forward = 0, left = 0, up = 0;
    for (int i = 0; i < 3; i++) {
        forward += p[i] * refdef->viewaxis[0][i];
        left += p[i] * refdef->viewaxis[1][i];
        up += p[i] * refdef->viewaxis[2][i];
    }
    if (forward < 1) return;        // behind the camera
    float halfW = UDEffectPictureWidth * 0.5f, halfH = UDEffectPictureHeight * 0.5f;
    float x = halfW - left / forward * halfW / tanf(refdef->fovX * (float)M_PI / 360);
    float y = halfH - up / forward * halfH / tanf(refdef->fovY * (float)M_PI / 360);
    UDShaderRenderer *renderer = self.renderer;
    renderer.size = UDEffectPictureWidth;
    [renderer begin2DInto:list time:refdef->time * 0.001];
    const float cyan[4] = { 0.2f, 0.9f, 1.0f, 1.0f };
    [renderer setColor2D:cyan];
    const float arm = 10, thick = 1, gap = 3;
    [renderer stretchPicX:x - arm y:y - thick * 0.5f w:arm - gap h:thick s1:0 t1:0 s2:1 t2:1 shader:self.markerShader];
    [renderer stretchPicX:x + gap y:y - thick * 0.5f w:arm - gap h:thick s1:0 t1:0 s2:1 t2:1 shader:self.markerShader];
    [renderer stretchPicX:x - thick * 0.5f y:y - arm w:thick h:arm - gap s1:0 t1:0 s2:1 t2:1 shader:self.markerShader];
    [renderer stretchPicX:x - thick * 0.5f y:y + gap w:thick h:arm - gap s1:0 t1:0 s2:1 t2:1 shader:self.markerShader];
    [renderer end2D];
}

#pragma mark - UDEffectMedia

- (UDShaderParser *)shaderNamed:(NSString *)name {
    if (name.length == 0) return nil;
    // R_FindShader's lookup: the name without its extension, case ignored
    NSString *key = name.stringByDeletingPathExtension.lowercaseString;
    id known = self.shaders[key];
    if (known == nil) {
        UDShaderParser *shader = [[UDShaderParser alloc] initWithText:[self _shaderTextNamed:name.stringByDeletingPathExtension]
                                                                 name:name lightmapIndex:UDShaderLightmapNone mipRawImage:YES
                                                                 game:_shaderGame fileSystem:self.workspace.fileSystem];
        known = shader.defaulted ? (id)[NSNull null] : shader;
        self.shaders[key] = known;
    }
    return [known isKindOfClass:[UDShaderParser class]] ? known : nil;
}

- (NSImage *)pictureOfShaderNamed:(NSString *)name {
    NSString *key = name.stringByDeletingPathExtension.lowercaseString;
    if (key.length == 0) return nil;
    id known = self.shaderPictures[key];
    if (known == nil) {
        UDShaderParser *shader = [self shaderNamed:name];
        UDImage *pixels = nil;
        for (UDShaderStageInfo *stage in shader.stages) {
            if (!stage.active || stage.isLightmap || stage.isVideoMap || stage.imageNames.count == 0) continue;
            if ([stage.imageNames[0] isEqualToString:@"*white"]) continue;
            pixels = [self.renderer imageNamed:stage.imageNames[0]];
            if (pixels != nil) break;
        }
        known = pixels != nil ? [pixels ud_appKitImage] : (id)[NSNull null];
        self.shaderPictures[key] = known;
    }
    return [known isKindOfClass:[NSImage class]] ? known : nil;
}

- (nullable NSString *)_shaderTextNamed:(NSString *)name {
    idDeclBase *decl = [self.workspace.declManager declByName:name type:DECL_SHADER forceParse:NO error:NULL];
    if (decl == nil || decl.textLength <= 0) return nil;
    NSMutableData *text = [NSMutableData data];
    [decl text:text];
    return [[NSString alloc] initWithBytes:text.bytes length:(NSUInteger)decl.textLength encoding:NSISOLatin1StringEncoding];
}

- (BOOL)_isOwnPath:(NSString *)path {
    return self.effectPath != nil && [path caseInsensitiveCompare:self.effectPath] == NSOrderedSame;
}

- (UDEffectTemplate *)effectAtPath:(NSString *)path dialect:(UDEffectDialect *)dialect {
    if ([self _isOwnPath:path]) return [self.effectFile templateOfDialect:dialect];
    NSString *key = path.lowercaseString;
    id known = self.otherFiles[key];
    if (known == nil) {
        NSData *text = [self _read:path];
        known = text != nil ? [UDEffectFile fileOfText:text files:self] : (id)[NSNull null];
        self.otherFiles[key] = known;
    }
    return [known isKindOfClass:[UDEffectFile class]] ? [(UDEffectFile *)known templateOfDialect:dialect] : nil;
}

- (nullable NSData *)_read:(NSString *)path {
    idFileSystem *fileSystem = self.workspace.fileSystem;
    if (fileSystem == nil) return nil;
    void *buffer = NULL;
    int length = [fileSystem readFile:path buffer:&buffer timestamp:NULL error:NULL];
    if (length < 0 || buffer == NULL) return nil;
    NSData *data = [NSData dataWithBytes:buffer length:(NSUInteger)length];
    [fileSystem freeFile:buffer error:NULL];
    return data;
}

#pragma mark - UDEffectFiles

- (long)lengthOfEffectFileAtPath:(NSString *)path {
    if ([self _isOwnPath:path]) return (long)self.effectFile.text.length;
    NSData *text = [self _read:path];
    return text != nil ? (long)text.length : -1;
}

#pragma mark - UDEffectScene

- (void)addRefEntity:(const UDEffectEntity *)entity model:(NSString *)model {
    if (entity->kind == UDEffectEntityModel) return;     // models are not drawn
    UDRefEntity drawn = UDRefEntityOfEffectEntity(entity);
    [self.renderer addRefEntityToScene:&drawn];
}

- (void)addPoly:(UDShaderParser *)shader verts:(const UDEffectVertex *)verts count:(int)count {
    if (count < 3) return;
    NSMutableData *corners = [NSMutableData dataWithLength:sizeof(UDPolyVert) * (NSUInteger)count];
    UDPolyVert *polyVerts = corners.mutableBytes;
    for (int i = 0; i < count; i++) {
        memcpy(polyVerts[i].xyz, verts[i].position, sizeof polyVerts[i].xyz);
        memcpy(polyVerts[i].st, verts[i].texCoord, sizeof polyVerts[i].st);
        memcpy(polyVerts[i].modulate, verts[i].rgba, sizeof polyVerts[i].modulate);
    }
    [self.renderer addPolyToScene:shader verts:polyVerts count:count];
}

- (void)addLightAt:(const float *)origin radius:(float)radius red:(float)red green:(float)green blue:(float)blue {
    // the renderer lights nothing here: a dot of its colour where it is
    UDRefEntity dot;
    memset(&dot, 0, sizeof dot);
    dot.reType = UDRefEntitySprite;
    memcpy(dot.origin, origin, sizeof dot.origin);
    dot.radius = 2;
    dot.customShader = self.lightShader;
    dot.shaderRGBA[0] = (unsigned char)(MIN(MAX(red, 0), 1) * 255);
    dot.shaderRGBA[1] = (unsigned char)(MIN(MAX(green, 0), 1) * 255);
    dot.shaderRGBA[2] = (unsigned char)(MIN(MAX(blue, 0), 1) * 255);
    dot.shaderRGBA[3] = 255;
    [self.renderer addRefEntityToScene:&dot];
    self.lightCount++;
}

- (void)add2DPictureX:(float)x y:(float)y w:(float)w h:(float)h color:(const float *)color shader:(UDShaderParser *)shader {
    UDEffectPicture *picture = [[UDEffectPicture alloc] init];
    picture.x = x;
    picture.y = y;
    picture.w = w;
    picture.h = h;
    picture.color = (float *)color;
    picture.shader = shader;
    [self.pictures addObject:picture];
}

- (void)playSound:(NSString *)sound at:(const float *)origin volume:(int)volume radius:(int)radius {
    [self.sounds addObject:@[sound, @(self.system.time - UDEffectStartTime)]];
}

- (void)shakeCameraAt:(const float *)origin intensity:(float)intensity radius:(int)radius time:(int)time {
    // CGCam_Shake's, fading with the camera's distance from it
    UDRefDef view = [self _refdefShaken:NO];
    float d[3] = { view.vieworg[0] - origin[0], view.vieworg[1] - origin[1], view.vieworg[2] - origin[2] };
    float distance = sqrtf(d[0] * d[0] + d[1] * d[1] + d[2] * d[2]);
    if (radius > 0 && distance >= radius) return;
    UDEffectShake *shake = [[UDEffectShake alloc] init];
    shake.start = self.system.time;
    shake.duration = MAX(time, 1);
    shake.intensity = intensity * (radius > 0 ? 1 - distance / radius : 1);
    [self.shakes addObject:shake];
}

@end

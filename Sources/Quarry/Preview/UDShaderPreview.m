#import "UDShaderPreview.h"
#import "UDGuiGLView.h"
#import "UDShaderParser.h"
#import "UDShaderRenderer.h"
#import "UDSoftwareRenderer.h"
#import "UDImageProgram.h"
#import "UDGameWorkspace.h"

/// The timer's target: the preview, not held (the preview holds the timer).
@interface UDShaderPreviewTicker : NSObject
@property (nonatomic, weak) id preview;
- (void)tick:(NSTimer *)timer;
@end

@interface UDShaderPreview ()
@property (nonatomic, weak) NSImageView *imageView;
@property (nonatomic, readwrite) UDShaderRenderer *renderer;
@property (nonatomic, readwrite, nullable) UDGuiGLView *glView;
@property (nonatomic, strong, nullable) UDTriangleList *triangles;
@property (nonatomic, strong, nullable) NSTimer *timer;
@property (nonatomic, strong) NSDate *start;
@property (nonatomic, readwrite) int time;
/// What of the shader is not drawn (the renderer's notes on it).
@property (nonatomic, copy) NSArray<NSString *> *shaderNotes;
@end

@implementation UDShaderPreviewTicker

- (void)tick:(NSTimer *)timer {
    UDShaderPreview *preview = self.preview;
    if (preview == nil) {
        [timer invalidate];
        return;
    }
    if (preview.imageView.window == nil || !preview.playing) return;     // not shown, or paused
    int elapsed = (int)(-[preview.start timeIntervalSinceNow] * 1000);
    [preview renderAtTime:elapsed % MAX(preview.span, 1)];
}

@end

@implementation UDShaderPreview

- (instancetype)initWithImageView:(NSImageView *)imageView workspace:(UDGameWorkspace *)workspace game:(UDGameType)game {
    self = [super init];
    if (self) {
        _imageView = imageView;
        _renderer = [[UDShaderRenderer alloc] initWithGame:game fileSystem:workspace.fileSystem];
        _start = [NSDate date];
        _playing = YES;
        _shaderNotes = @[];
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
        UDShaderPreviewTicker *ticker = [[UDShaderPreviewTicker alloc] init];
        ticker.preview = self;
        _timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 30 target:ticker selector:@selector(tick:) userInfo:nil repeats:YES];
    }
    return self;
}

- (void)dealloc {
    [_timer invalidate];
}

- (void)setShader:(UDShaderParser *)shader {
    _shader = shader;
    self.shaderNotes = shader != nil ? [self.renderer notesOnShader:shader] : @[];
    [self renderAtTime:self.time];
}

- (NSString *)notes {
    NSString *problem = self.shader != nil ? self.renderer.problem : nil;
    NSArray<NSString *> *lines = problem != nil ? [@[problem] arrayByAddingObjectsFromArray:self.shaderNotes] : self.shaderNotes;
    return [lines componentsJoinedByString:@"\n"];
}

/// A shader runs on: ten seconds of it.
- (int)span {
    return 10000;
}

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
    if (!self.playing) [self renderAtTime:0];
}

- (void)renderAtTime:(int)msec {
    self.time = msec;
    UDShaderParser *shader = self.shader;
    self.triangles = shader != nil ? [self.renderer trianglesOfShader:shader time:msec * 0.001] : [[UDTriangleList alloc] init];
    UDGuiGLView *glView = self.glView;
    if (glView != nil) {
        // the picture fitted into the view, square, in its middle
        NSRect bounds = glView.bounds;
        CGFloat side = MIN(NSWidth(bounds), NSHeight(bounds));
        glView.pictureSize = NSMakeSize(self.renderer.size, self.renderer.size);
        glView.guiRect = NSMakeRect(floor((NSWidth(bounds) - side) / 2), floor((NSHeight(bounds) - side) / 2), side, side);
        glView.triangles = self.triangles;
    } else {
        NSBitmapImageRep *rep = [self softwarePicture];
        NSImage *picture = [[NSImage alloc] initWithSize:NSMakeSize(rep.pixelsWide, rep.pixelsHigh)];
        [picture addRepresentation:rep];
        self.imageView.image = picture;
    }
    [self.transport update];
    id target = self.target;
    if (target != nil && self.action != NULL) {
        [NSApp sendAction:self.action to:target from:self];
    }
}

- (NSBitmapImageRep *)softwarePicture {
    int size = self.renderer.size;
    UDSoftwareRenderer *software = [[UDSoftwareRenderer alloc] initWithWidth:size height:size declManager:nil fileSystem:nil];
    const float black[4] = { 0, 0, 0, 1 };
    [software clearToColor:black];
    if (self.triangles != nil) [software drawTriangles:self.triangles];
    UDImage *image = [software image];
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:image.width pixelsHigh:image.height
                                                                 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
                                                                colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:image.width * 4
                                                                  bitsPerPixel:32];
    memcpy(rep.bitmapData, image.pixels.bytes, (size_t)(image.width * image.height * 4));
    // opaque, as the screen shows it (GL's readPicture's too)
    for (int i = 0; i < image.width * image.height; i++) rep.bitmapData[i * 4 + 3] = 255;
    return rep;
}

@end

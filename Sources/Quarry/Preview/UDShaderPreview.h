#import <AppKit/AppKit.h>
#import "UDTransportController.h"
#import "UDGame.h"

@class UDGameWorkspace, UDShaderParser, UDShaderRenderer, UDGuiGLView;

NS_ASSUME_NONNULL_BEGIN

/**
 * An idTech 3 shader playing in an image view: its stages on a square
 * (UDShaderRenderer, the game's stage iterator ported), drawn by GL over
 * the image view where there is GL (UDGuiGLView), into it by the software
 * renderer where there is not. It plays while its view is in a window,
 * from its start again every ten seconds.
 */
@interface UDShaderPreview : NSObject <UDTransportPlayable>

- (instancetype)initWithImageView:(NSImageView *)imageView
                        workspace:(nullable UDGameWorkspace *)workspace
                             game:(UDGameType)game;

/// What is drawn: the shader's parse (set again after an edit: the time
/// goes on).
@property (nonatomic, strong, nullable) UDShaderParser *shader;
/// What of it is not drawn, and why nothing is if nothing is (the
/// renderer's notes and problem), a sentence a line; empty for nothing.
@property (nonatomic, copy, readonly) NSString *notes;

@property (nonatomic) BOOL playing;
@property (nonatomic, readonly) int time;
@property (nonatomic, readonly) int span;
- (void)restart;
- (void)seekTo:(int)msec;
/// The time controls it keeps up to date at each frame.
@property (nonatomic, weak, nullable) UDTransportController *transport;
/// Told at each frame drawn (target-action, sender the preview).
@property (nonatomic, weak, nullable) id target;
@property (nonatomic, nullable) SEL action;

/// One frame at @a msec, drawn now (the timer's, and a test's).
- (void)renderAtTime:(int)msec;

@property (nonatomic, readonly) UDShaderRenderer *renderer;
/// The GL view it draws with; nil where there is no GL.
@property (nonatomic, readonly, nullable) UDGuiGLView *glView;
/// The frame last drawn, drawn by the software renderer (what the image
/// view shows without GL; a test's to compare GL's with).
- (NSBitmapImageRep *)softwarePicture;

@end

NS_ASSUME_NONNULL_END

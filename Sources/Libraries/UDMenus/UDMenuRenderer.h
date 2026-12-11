/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuRenderer.h — the renderer Team Arena's menus draw with, as the
 * game's (ioq3's renderergl1) does for them: their shaders the game's
 * (R_FindShader over the shader files' text, an image's own shader where
 * none defines it), their fonts its .dat fonts (RE_RegisterFont), what
 * they draw 2D pictures (RE_SetColor, RE_StretchPic) drawn by
 * UDShaderRenderer into a frame's triangles.
 */

#import <Foundation/Foundation.h>
#import "UDMenuRendering.h"

#import "idFileAccess.h"

@class idDeclManager, UDTriangleList;

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuRenderer : NSObject <UDMenuRendering>

/// The game's renderer: its shaders the ones @a declManager knows (its
/// shader decls), its files @a fileSystem's (the decl manager's when nil);
/// its game the file system's (an idFileSystem's settings), else Quake 3.
- (instancetype)initWithDeclManager:(nullable idDeclManager *)declManager fileSystem:(nullable id<idFileSystemReading>)fileSystem;

/// The screen: 640 × 480, the menus' virtual one (xscale and yscale 1).
@property (nonatomic, readonly) NSSize screenSize;

/// A frame begun: what is drawn from now on into a new list, at @a msec
/// (the shaders' time), the color white.
- (void)beginFrameAt:(int)msec;
/// The frame's triangles: what was drawn since it began.
- (UDTriangleList *)endFrame;

/// What registering printed (a font not there, too many fonts).
@property (nonatomic, readonly) NSArray<NSString *> *warnings;

@end

NS_ASSUME_NONNULL_END

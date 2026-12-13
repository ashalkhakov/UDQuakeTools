/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuRenderer.m — RE_RegisterShaderNoMip, RE_RegisterFont, RE_SetColor
 * and RE_StretchPic (ioq3's renderergl1 tr_shader.c, renderercommon
 * tr_font.c, tr_cmds.c), over UDShaderRenderer's 2D drawing.
 */

#import "UDMenuRenderer.h"
#import "UDMenuFontInfo.h"
#import "UDMenuJAFont.h"
#import "UDShaderRenderer.h"
#import "UDSoftwareRenderer.h"
#import "UDShaderParser.h"
#import "idFileSystem.h"
#import "idDeclManager.h"

#define MAX_FONTS 6

@interface UDMenuRenderer ()
@property (nonatomic, strong, nullable) idDeclManager *declManager;
@property (nonatomic, strong, nullable) id<idFileSystemReading> fileSystem;
@property (nonatomic, readonly) UDGameType game;
/// The game whose dialect its shaders are read in: its profile's.
@property (nonatomic, readonly) UDGameType shaderDialect;
@property (nonatomic, strong) UDShaderRenderer *shaderRenderer;
/// R_FindShader's hash table: a stripped name's (lower-cased) shader, or
/// NSNull for one that defaulted (handle 0).
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *shaders;
/// tr.defaultShader, what handle 0 draws.
@property (nonatomic, strong) UDShaderParser *defaultShader;
/// registeredFont[]
@property (nonatomic, strong) NSMutableArray<UDMenuFontInfo *> *registeredFonts;
/// Jedi Academy's fonts, by name (lower-cased): each read once.
@property (nonatomic, strong) NSMutableDictionary<NSString *, UDMenuJAFont *> *jaFonts;
@property (nonatomic, strong) NSMutableArray<NSString *> *mutableWarnings;
@property (nonatomic, strong, nullable) UDTriangleList *frame;
@end

@implementation UDMenuRenderer

- (instancetype)initWithDeclManager:(idDeclManager *)declManager fileSystem:(id<idFileSystemReading>)fileSystem {
    self = [super init];
    if (self) {
        _declManager = declManager;
        _fileSystem = fileSystem ?: declManager.fileSystem;
        idFileSystem *gameFileSystem = [(NSObject *)_fileSystem isKindOfClass:[idFileSystem class]] ? (idFileSystem *)_fileSystem : nil;
        _game = gameFileSystem != nil ? gameFileSystem.settings.game : UDGameTypeQuake3;
        _shaderDialect = gameFileSystem != nil ? gameFileSystem.settings.profile.shaderDialect : UDGameTypeQuake3;
        _shaderRenderer = [[UDShaderRenderer alloc] initWithGame:_game fileSystem:gameFileSystem];
        _shaders = [NSMutableDictionary dictionary];
        _defaultShader = [[UDShaderParser alloc] initWithText:nil name:@"" lightmapIndex:UDShaderLightmapNone
                                                  mipRawImage:YES game:_shaderDialect fileSystem:_fileSystem];
        _registeredFonts = [NSMutableArray array];
_jaFonts = [NSMutableDictionary dictionary];
        _mutableWarnings = [NSMutableArray array];
    }
    return self;
}

- (NSSize)screenSize {
    return NSMakeSize(640, 480);
}

- (NSArray<NSString *> *)warnings {
    return [self.mutableWarnings copy];
}

#pragma mark - Shaders

/// FindShaderInShaderText: the text of the shader @a name, nil where no
/// shader file defines it.
- (nullable NSString *)shaderTextNamed:(NSString *)name {
    idDeclBase *decl = [self.declManager declByName:name type:DECL_SHADER forceParse:NO error:NULL];
    if (decl == nil || decl.textLength <= 0) return nil;
    NSMutableData *text = [NSMutableData data];
    [decl text:text];
    return [[NSString alloc] initWithBytes:text.bytes length:(NSUInteger)decl.textLength encoding:NSISOLatin1StringEncoding];
}

- (id)registerShaderNoMip:(NSString *)name {
    if (name.length == 0) {
        // R_FindShader: tr.defaultShader
        return nil;
    }
    // R_FindShader's lookup: the name without its extension, case ignored
    NSString *key = name.stringByDeletingPathExtension.lowercaseString;
    id known = self.shaders[key];
    if (known == nil) {
        UDShaderParser *shader = [[UDShaderParser alloc] initWithText:[self shaderTextNamed:name.stringByDeletingPathExtension]
                                                                 name:name lightmapIndex:UDShaderLightmap2D mipRawImage:NO
                                                                 game:self.shaderDialect fileSystem:self.fileSystem];
        known = shader;
        self.shaders[key] = known;
    }
    // RE_RegisterShaderNoMip: a default shader's handle is 0
    UDShaderParser *shader = known;
    return shader.defaulted ? nil : shader;
}

#pragma mark - Fonts

- (UDMenuFontInfo *)registerFont:(NSString *)fontName pointSize:(int)pointSize {
    if (fontName == nil) {
        [self.mutableWarnings addObject:@"RE_RegisterFont: called with empty name"];
        return nil;
    }
    if (pointSize <= 0) {
        pointSize = 12;
    }
    if (self.registeredFonts.count >= MAX_FONTS) {
        [self.mutableWarnings addObject:@"RE_RegisterFont: Too many fonts registered already."];
        return nil;
    }
    NSString *name = [NSString stringWithFormat:@"fonts/fontImage_%i.dat", pointSize];
    for (UDMenuFontInfo *font in self.registeredFonts) {
        if ([font.name caseInsensitiveCompare:name] == NSOrderedSame) return font;
    }

    void *buffer = NULL;
    int len = self.fileSystem != nil ? [self.fileSystem readFile:name buffer:&buffer timestamp:NULL error:NULL] : -1;
    UDMenuFontInfo *font = nil;
    if (len > 0 && buffer) {
        font = [[UDMenuFontInfo alloc] initWithData:[NSData dataWithBytes:buffer length:(NSUInteger)len] name:name];
        [self.fileSystem freeFile:buffer error:NULL];
    }
    if (font == nil) {
        // the .dat not there: FreeType would make one (ioq3's built without it)
        [self.mutableWarnings addObject:@"RE_RegisterFont: FreeType code not available"];
        return nil;
    }
    for (int i = 0; i < UD_GLYPHS_PER_FONT; i++) {
        [font setShader:[self registerShaderNoMip:[font shaderNameOfGlyph:i]] ofGlyph:i];
    }
    [self.registeredFonts addObject:font];
    return font;
}

- (UDMenuJAFont *)registerJAFont:(NSString *)fontName {
    NSString *key = fontName.lowercaseString;
    UDMenuJAFont *font = self.jaFonts[key];
    if (font) return font;
    NSData *data = nil;
    void *buffer = NULL;
    int len = self.fileSystem != nil ? [self.fileSystem readFile:[UDMenuJAFont fileNameOf:fontName] buffer:&buffer timestamp:NULL error:NULL] : -1;
    if (len > 0 && buffer) {
        data = [NSData dataWithBytes:buffer length:(NSUInteger)len];
        [self.fileSystem freeFile:buffer error:NULL];
    }
    font = [[UDMenuJAFont alloc] initWithData:data name:fontName];
    font.shader = [self registerShaderNoMip:font.shaderName];
    self.jaFonts[key] = font;
    return font;
}

#pragma mark - Drawing

- (void)beginFrameAt:(int)msec {
    self.frame = [[UDTriangleList alloc] init];
    self.shaderRenderer.size = 640;
    [self.shaderRenderer begin2DInto:self.frame time:msec * 0.001];
}

- (UDTriangleList *)endFrame {
    [self.shaderRenderer end2D];
    UDTriangleList *frame = self.frame ?: [[UDTriangleList alloc] init];
    self.frame = nil;
    return frame;
}

- (void)setColor:(const float *)rgba {
    [self.shaderRenderer setColor2D:rgba];
}

- (void)drawStretchPicX:(float)x y:(float)y w:(float)w h:(float)h
                     s1:(float)s1 t1:(float)t1 s2:(float)s2 t2:(float)t2 shader:(id)shader {
    if (self.frame == nil) return;
    // R_GetShaderByHandle: 0 is tr.defaultShader
    [self.shaderRenderer stretchPicX:x y:y w:w h:h s1:s1 t1:t1 s2:s2 t2:t2 shader:shader ?: self.defaultShader];
}

@end

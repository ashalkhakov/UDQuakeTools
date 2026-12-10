/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuFontInfo.m — fontInfo_t, read as RE_RegisterFont reads it.
 */

#import "UDMenuFontInfo.h"

// sizeof( fontInfo_t ): 256 glyphInfo_t (eleven 4-byte fields, a qhandle_t,
// a 32-byte shader name), the glyph scale, a 64-byte name
#define UD_GLYPH_INFO_SIZE  ( 12 * 4 + 32 )
#define UD_FONT_INFO_SIZE   ( UD_GLYPHS_PER_FONT * UD_GLYPH_INFO_SIZE + 4 + 64 )

@implementation UDMenuFontInfo {
    UDMenuGlyphInfo glyphs[UD_GLYPHS_PER_FONT];
    NSString *shaderNames[UD_GLYPHS_PER_FONT];
    id glyphShaders[UD_GLYPHS_PER_FONT];
}

- (instancetype)init {
    self = [super init];
    if (self) {
        memset(glyphs, 0, sizeof(glyphs));
        _name = @"";
    }
    return self;
}

/// readInt, readFloat: the file's little-endian 4 bytes at @a offset.
static uint32_t UDFontReadWord(const unsigned char *bytes, int offset) {
    return (uint32_t)bytes[offset] | (uint32_t)bytes[offset + 1] << 8 | (uint32_t)bytes[offset + 2] << 16 | (uint32_t)bytes[offset + 3] << 24;
}

static int UDFontReadInt(const unsigned char *bytes, int *offset) {
    int value = (int)UDFontReadWord(bytes, *offset);
    *offset += 4;
    return value;
}

static float UDFontReadFloat(const unsigned char *bytes, int *offset) {
    uint32_t word = UDFontReadWord(bytes, *offset);
    float value;
    memcpy(&value, &word, sizeof(value));
    *offset += 4;
    return value;
}

- (instancetype)initWithData:(NSData *)data name:(NSString *)name {
    if (data.length != UD_FONT_INFO_SIZE) return nil;
    self = [self init];
    if (self) {
        const unsigned char *fdFile = data.bytes;
        int fdOffset = 0;
        for (int i = 0; i < UD_GLYPHS_PER_FONT; i++) {
            glyphs[i].height      = UDFontReadInt(fdFile, &fdOffset);
            glyphs[i].top         = UDFontReadInt(fdFile, &fdOffset);
            glyphs[i].bottom      = UDFontReadInt(fdFile, &fdOffset);
            glyphs[i].pitch       = UDFontReadInt(fdFile, &fdOffset);
            glyphs[i].xSkip       = UDFontReadInt(fdFile, &fdOffset);
            glyphs[i].imageWidth  = UDFontReadInt(fdFile, &fdOffset);
            glyphs[i].imageHeight = UDFontReadInt(fdFile, &fdOffset);
            glyphs[i].s           = UDFontReadFloat(fdFile, &fdOffset);
            glyphs[i].t           = UDFontReadFloat(fdFile, &fdOffset);
            glyphs[i].s2          = UDFontReadFloat(fdFile, &fdOffset);
            glyphs[i].t2          = UDFontReadFloat(fdFile, &fdOffset);
            (void)UDFontReadInt(fdFile, &fdOffset);     // glyph: registered anew
            // Q_strncpyz( shaderName, …, 32 ): to its NUL, 31 at most
            char shaderName[32];
            memcpy(shaderName, fdFile + fdOffset, sizeof(shaderName) - 1);
            shaderName[sizeof(shaderName) - 1] = 0;
            shaderNames[i] = [[NSString alloc] initWithCString:shaderName encoding:NSISOLatin1StringEncoding] ?: @"";
            fdOffset += 32;
        }
        _glyphScale = UDFontReadFloat(fdFile, &fdOffset);
        // Q_strncpyz( font->name, name, sizeof( font->name ) )
        _name = [name copy];
    }
    return self;
}

- (const UDMenuGlyphInfo *)glyphAt:(int)index {
    return &glyphs[index & 255];
}

- (NSString *)shaderNameOfGlyph:(int)index {
    return shaderNames[index & 255] ?: @"";
}

- (id)shaderOfGlyph:(int)index {
    return glyphShaders[index & 255];
}

- (void)setShader:(id)shader ofGlyph:(int)index {
    glyphShaders[index & 255] = shader;
}

@end

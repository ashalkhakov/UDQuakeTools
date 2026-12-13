/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuJAFont.m — a .fontdat file read and its text measured.
 */

#import "UDMenuJAFont.h"
#include <math.h>
#include <string.h>

#define UD_JA_GLYPH_SIZE 28
#define UD_JA_HEADER_OFFSET 7168

static int16_t UDReadInt16(const uint8_t *p) {
    return (int16_t)(p[0] | (p[1] << 8));
}

static int32_t UDReadInt32(const uint8_t *p) {
    return (int32_t)((uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24));
}

static float UDReadFloat32(const uint8_t *p) {
    uint32_t bits = (uint32_t)UDReadInt32(p);
    float f;
    memcpy(&f, &bits, sizeof(f));
    return f;
}

@implementation UDMenuJAFont {
    UDMenuJAGlyph _glyphs[UD_JA_GLYPH_COUNT];
}

+ (NSString *)shaderNameOf:(NSString *)name {
    return [@"fonts" stringByAppendingPathComponent:name.lastPathComponent];
}

+ (NSString *)fileNameOf:(NSString *)name {
    return [[self shaderNameOf:name] stringByAppendingPathExtension:@"fontdat"];
}

- (instancetype)initWithData:(NSData *)data name:(NSString *)name {
    self = [super init];
    if (self) {
        _name = [name copy];
        _shaderName = [[[self class] shaderNameOf:name] copy];
        _isAlienAlphabet = [name.lastPathComponent caseInsensitiveCompare:@"aurabesh"] == NSOrderedSame;
        memset(_glyphs, 0, sizeof(_glyphs));
        if (data.length == UD_JA_FONTDAT_SIZE) {
            [self readGlyphs:data.bytes];
        }
    }
    return self;
}

/// The glyphs and the header, from the file's bytes.
- (void)readGlyphs:(const uint8_t *)bytes {
    for (int i = 0; i < UD_JA_GLYPH_COUNT; i++) {
        const uint8_t *p = bytes + i * UD_JA_GLYPH_SIZE;
        UDMenuJAGlyph *glyph = &_glyphs[i];
        glyph->width = UDReadInt16(p);
        glyph->height = UDReadInt16(p + 2);
        glyph->advance = UDReadInt16(p + 4);
        glyph->xOffset = UDReadInt16(p + 6);
        glyph->baseline = UDReadInt32(p + 8);
        glyph->s1 = UDReadFloat32(p + 12);
        glyph->t1 = UDReadFloat32(p + 16);
        glyph->s2 = UDReadFloat32(p + 20);
        glyph->t2 = UDReadFloat32(p + 24);
    }
    const uint8_t *header = bytes + UD_JA_HEADER_OFFSET;
    _pointSize = UDReadInt16(header);
    _height = UDReadInt16(header + 2);
    _ascender = UDReadInt16(header + 4);
    _descender = UDReadInt16(header + 6);
    if (_height == 0) {
        // older files give the point size alone
        _height = _pointSize;
        _ascender = _pointSize - (int)lroundf(_pointSize / 10.0f + 2.0f);
        _descender = _height - _ascender;
    }
}

- (const UDMenuJAGlyph *)glyphOf:(unsigned char)byte {
    return &_glyphs[byte];
}

- (int)advanceOf:(unsigned char)byte {
    int advance = _glyphs[byte].advance;
    return advance ? advance : _glyphs['.'].advance;
}

- (int)widthOf:(const char *)text scale:(float)scale {
    if (text == NULL) return 0;
    float widest = 0, line = 0;
    for (const unsigned char *s = (const unsigned char *)text; *s; s++) {
        if (*s == '\n') {
            if (line > widest) widest = line;
            line = 0;
        } else if (*s == '^' && s[1] >= '0' && s[1] <= '9') {
            s++;
        } else {
            line += [self advanceOf:*s] * scale;
        }
    }
    if (line > widest) widest = line;
    return (int)ceilf(widest);
}

- (int)heightAtScale:(float)scale {
    return (int)(_pointSize * scale);
}

@end

/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuJAFont.m — CFontInfo's constructor and measures (OpenJK's
 * rd-common/tr_font.cpp), the font variants (OpenJK's own) and Asian
 * languages left out.
 */

#import "UDMenuJAFont.h"

/// dfontdat_t's size: 256 glyphs of 28 bytes, 5 shorts, padded to 4.
#define UD_DFONTDAT_SIZE 7180

static int Round(float value) {
    return (int)floorf(value + 0.5f);
}

static short UDShort(const unsigned char *p) {
    return (short)(p[0] | (p[1] << 8));
}

static int UDLong(const unsigned char *p) {
    return (int)((unsigned)p[0] | ((unsigned)p[1] << 8) | ((unsigned)p[2] << 16) | ((unsigned)p[3] << 24));
}

static float UDFloat(const unsigned char *p) {
    union { int i; float f; } u;
    u.i = UDLong(p);
    return u.f;
}

/// COM_SkipPath
static NSString *UDSkipPath(NSString *path) {
    NSRange slash = [path rangeOfString:@"/" options:NSBackwardsSearch];
    return slash.location == NSNotFound ? path : [path substringFromIndex:NSMaxRange(slash)];
}

@implementation UDMenuJAFont {
    UDMenuJAGlyph _glyphs[UD_JA_GLYPH_COUNT];
}

- (instancetype)initWithData:(NSData *)data name:(NSString *)name {
    self = [super init];
    if (self) {
        _isFakeAlienLanguage = [name isEqualToString:@"aurabesh"];
        if (data.length == UD_DFONTDAT_SIZE) {
            const unsigned char *p = data.bytes;
            for (int i = 0; i < UD_JA_GLYPH_COUNT; i++, p += 28) {
                _glyphs[i].width = UDShort(p);
                _glyphs[i].height = UDShort(p + 2);
                _glyphs[i].horizAdvance = UDShort(p + 4);
                _glyphs[i].horizOffset = UDShort(p + 6);
                _glyphs[i].baseline = UDLong(p + 8);
                _glyphs[i].s = UDFloat(p + 12);
                _glyphs[i].t = UDFloat(p + 16);
                _glyphs[i].s2 = UDFloat(p + 20);
                _glyphs[i].t2 = UDFloat(p + 24);
            }
            _pointSize = UDShort(p);
            _height = UDShort(p + 2);
            _ascender = UDShort(p + 4);
            _descender = UDShort(p + 6);

            // cope with bad fontdat headers...
            if (_height == 0) {
                _height = _pointSize;
                _ascender = _pointSize - Round(((float)_pointSize / 10.0f) + 2);   // have to completely guess at the baseline... sigh.
                _descender = _height - _ascender;
            }
        }
        // FontDatPath's name, its extension stripped
        _fontName = [@"fonts/" stringByAppendingString:UDSkipPath(name)];
    }
    return self;
}

- (const UDMenuJAGlyph *)glyphOf:(unsigned int)letter {
    return &_glyphs[letter & 0xff];
}

- (int)horizAdvanceOf:(unsigned int)letter {
    const UDMenuJAGlyph *pGlyph = [self glyphOf:letter];
    return pGlyph->horizAdvance ? pGlyph->horizAdvance : _glyphs[(unsigned)'.'].horizAdvance;
}

/*
RE_Font_StrLenPixels (mbRoundCalcs is false: no font is an SBCS override)
*/
- (int)strLenPixels:(const char *)psText scale:(float)fScale {
    float maxLineWidth = 0.0f;
    float thisLineWidth = 0.0f;
    if (psText == NULL) return 0;
    while (*psText) {
        unsigned int uiLetter = (unsigned char)*psText++;

        if (uiLetter == '^') {
            if (*psText >= '0' && *psText <= '9') {
                psText++;
                continue;
            }
        }

        if (uiLetter == '\n') {
            thisLineWidth = 0.0f;
        } else {
            float iPixelAdvance = (float)[self horizAdvanceOf:uiLetter];
            thisLineWidth += iPixelAdvance * fScale;
            if (thisLineWidth > maxLineWidth) {
                maxLineWidth = thisLineWidth;
            }
        }
    }
    return (int)ceilf(maxLineWidth);
}

/*
RE_Font_HeightPixels
*/
- (int)heightPixelsAtScale:(float)fScale {
    float fValue = self.pointSize * fScale;
    return (int)fValue;
}

@end

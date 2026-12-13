/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIdTech3Images.m — ioq3's R_FindImageFile and R_LoadImage, R_LoadPCX
 * (renderercommon/tr_image_pcx.c), R_CreateBuiltinImages and Upload32's
 * resize (renderergl1/tr_image.c), ported; iortcw's where it differs, and
 * Jedi Academy's from docs/specs/jka/renderer.md (c.8). The other loaders
 * are the ones UDImageProgram.m ports (Doom 3's TGA, BMP, and JPG over
 * stb_image, which reads PNG here too).
 */

#import "UDIdTech3Images.h"
#import "idFileSystem.h"
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wconversion"
#pragma clang diagnostic ignored "-Wshorten-64-to-32"
#import "stb_image.h"
#pragma clang diagnostic pop

typedef unsigned char byte;

// UDImageProgram.m's loaders.
void UDImageLoadTGA( idFileSystem *fileSystem, NSString *name, byte **pic, int *width, int *height, BOOL flipsTopDown, NSString **problem );
void UDImageLoadJPG( idFileSystem *fileSystem, NSString *name, byte **pic, int *width, int *height, NSString **problem );
void UDImageLoadBMP( idFileSystem *fileSystem, NSString *name, byte **pic, int *width, int *height, NSString **problem );
byte *UDImageResample( const byte *in, int inwidth, int inheight, int outwidth, int outheight );

#define MAX_QPATH       64
#define DEFAULT_SIZE    16
#define DLIGHT_SIZE     16
#define FOG_S           256
#define FOG_T           32
#define FOG_TABLE_SIZE  256

// tr.identityLightByte: windowed, there are no overbright bits.
static const byte UDIdentityLightByte = 255;

#pragma mark - Loaders

typedef void (*UDImageLoaderFunc)( idFileSystem *fileSystem, NSString *name, UDGameType game, byte **pic, int *width, int *height, NSString **problem );

/// The TGA loader: ioq3's and iortcw's do not flip a picture whose header
/// says it is top-down (they warn); Jedi Academy's turns it the right way up.
static void UDLoadTGA( idFileSystem *fileSystem, NSString *name, UDGameType game, byte **pic, int *width, int *height, NSString **problem ) {
    UDImageLoadTGA( fileSystem, name, pic, width, height, game == UDGameTypeJediAcademy, problem );
}

static void UDLoadJPG( idFileSystem *fileSystem, NSString *name, UDGameType game, byte **pic, int *width, int *height, NSString **problem ) {
    UDImageLoadJPG( fileSystem, name, pic, width, height, problem );
}

static void UDLoadBMP( idFileSystem *fileSystem, NSString *name, UDGameType game, byte **pic, int *width, int *height, NSString **problem ) {
    UDImageLoadBMP( fileSystem, name, pic, width, height, problem );
}

/// R_LoadPNG's picture, decoded by stb_image.
static void UDLoadPNG( idFileSystem *fileSystem, NSString *name, UDGameType game, byte **pic, int *width, int *height, NSString **problem ) {
    *pic = NULL;
    byte *buffer = NULL;
    int len = [fileSystem readFile:name buffer:(void **)&buffer timestamp:NULL error:NULL];
    if ( !buffer || len < 0 ) {
        return;
    }
    int w = 0, h = 0, comp = 0;
    byte *decoded = stbi_load_from_memory( buffer, len, &w, &h, &comp, 4 );
    [fileSystem freeFile:buffer error:NULL];
    if ( decoded == NULL ) {
        if ( problem != NULL ) {
            *problem = [NSString stringWithFormat:@"stb_image was unable to load PNG %@ : %s", name, stbi_failure_reason()];
        }
        return;
    }
    *pic = (byte *)malloc( (size_t)w * (size_t)h * 4 );
    memcpy( *pic, decoded, (size_t)w * (size_t)h * 4 );
    *width = w;
    *height = h;
    stbi_image_free( decoded );
}

/*
==============
R_LoadPCX
==============
*/
static unsigned short UDLittleShort( const byte *p ) {
    return (unsigned short)( p[0] | ( p[1] << 8 ) );
}

static void UDLoadPCX( idFileSystem *fileSystem, NSString *filename, UDGameType game, byte **pic, int *width, int *height, NSString **problem ) {
    byte    *raw = NULL;
    byte    *end;
    byte    *data;
    int     len;
    unsigned char   dataByte = 0, runLength = 0;
    byte    *out, *pix;
    unsigned short w, h;
    byte    *pic8;
    byte    *palette;
    unsigned size = 0;

    if (width)
        *width = 0;
    if (height)
        *height = 0;
    *pic = NULL;

    //
    // load the file
    //
    len = [fileSystem readFile:filename buffer:(void **)&raw timestamp:NULL error:NULL];
    if (!raw || len < 0) {
        return;
    }

    // pcx_t: its header is 128 bytes, its data after it
    if ((unsigned)len < 128)
    {
        if ( problem ) *problem = [NSString stringWithFormat:@"PCX truncated: %@", filename];
        [fileSystem freeFile:raw error:NULL];
        return;
    }

    //
    // parse the PCX file
    //
    end = raw+len;

    w = UDLittleShort( raw + 8 )+1;         // xmax
    h = UDLittleShort( raw + 10 )+1;        // ymax
    size = w*h;

    if (raw[0] != 0x0a                      // manufacturer
        || raw[1] != 5                      // version
        || raw[2] != 1                      // encoding
        || raw[65] != 1                     // color_planes
        || raw[3] != 8                      // bits_per_pixel
        || w >= 1024
        || h >= 1024)
    {
        if ( problem ) *problem = [NSString stringWithFormat:@"Bad or unsupported pcx file %@ (%dx%d@%d)", filename, w, h, raw[3]];
        [fileSystem freeFile:raw error:NULL];
        return;
    }

    pix = pic8 = (byte *)malloc( size );

    data = raw + 128;
    // FIXME: should use bytes_per_line but original q3 didn't do that either
    while(pix < pic8+size)
    {
        if(runLength > 0) {
            *pix++ = dataByte;
            --runLength;
            continue;
        }

        if(data+1 > end)
            break;
        dataByte = *data++;

        if((dataByte & 0xC0) == 0xC0)
        {
            if(data+1 > end)
                break;
            runLength = dataByte & 0x3F;
            dataByte = *data++;
        }
        else
            runLength = 1;
    }

    // (ioq3 frees the file and the pixels here and reads on; it is the
    // missing palette's failure below that it comes to)
    if(pix < pic8+size)
    {
        if ( problem ) *problem = [NSString stringWithFormat:@"PCX file truncated: %@", filename];
        [fileSystem freeFile:raw error:NULL];
        free (pic8);
        return;
    }

    if (data-raw >= len - 769 || end[-769] != 0x0c)
    {
        if ( problem ) *problem = [NSString stringWithFormat:@"PCX missing palette: %@", filename];
        [fileSystem freeFile:raw error:NULL];
        free (pic8);
        return;
    }

    palette = end-768;

    pix = out = (byte *)malloc(4 * size );
    for (unsigned i = 0 ; i < size ; i++)
    {
        unsigned char p = pic8[i];
        pix[0] = palette[p*3];
        pix[1] = palette[p*3 + 1];
        pix[2] = palette[p*3 + 2];
        pix[3] = 255;
        pix += 4;
    }

    if (width)
        *width = w;
    if (height)
        *height = h;

    *pic = out;

    [fileSystem freeFile:raw error:NULL];
    free (pic8);
}

typedef struct {
    const char *ext;
    UDImageLoaderFunc ImageLoader;
} imageExtToLoaderMap_t;

// Note that the ordering indicates the order of preference used
// when there are multiple images of different formats available
// (ioq3's; its "pvr" loader is not here: none of these games' data has one)
static const imageExtToLoaderMap_t imageLoaders[] =
{
    { "tga",  UDLoadTGA },
    { "jpg",  UDLoadJPG },
    { "jpeg", UDLoadJPG },
    { "png",  UDLoadPNG },
    { "pcx",  UDLoadPCX },
    { "bmp",  UDLoadBMP },
};

// Jedi Academy's loaders, in its order (renderer.json's images.loaders,
// generated by Scripts/gen-renderer-tables.py), and its built-in names
#include "UDIdTech3ImageTables.inc"

static const imageExtToLoaderMap_t jkaImageLoaders[] =
{
    JKA_IMAGE_LOADERS
};

/// COM_GetExtension: the extension after the last dot of the last path
/// component, empty for none.
static NSString *UDGetExtension( NSString *name ) {
    NSRange dot = [name rangeOfString:@"." options:NSBackwardsSearch];
    NSRange slash = [name rangeOfString:@"/" options:NSBackwardsSearch];
    if ( dot.location == NSNotFound || ( slash.location != NSNotFound && slash.location > dot.location ) ) {
        return @"";
    }
    return [name substringFromIndex:dot.location + 1];
}

/// COM_StripExtension
static NSString *UDStripExtension( NSString *name ) {
    NSString *ext = UDGetExtension( name );
    return ext.length > 0 || [name hasSuffix:@"."] ? [name substringToIndex:name.length - ext.length - 1] : name;
}

/*
=================
R_LoadImage

Loads any of the supported image types into a canonical
32 bit format.
=================
*/
static void R_LoadImage( idFileSystem *fileSystem, NSString *name, UDGameType game, byte **pic, int *width, int *height, NSString **problem ) {
    BOOL jka = game == UDGameTypeJediAcademy;
    const imageExtToLoaderMap_t *loaders = jka ? jkaImageLoaders : imageLoaders;
    int numImageLoaders = jka ? (int)( sizeof( jkaImageLoaders ) / sizeof( jkaImageLoaders[0] ) )
                              : (int)( sizeof( imageLoaders ) / sizeof( imageLoaders[0] ) );
    int orgLoader = -1;
    int i;
    NSString *localName = name.length < MAX_QPATH ? name : [name substringToIndex:MAX_QPATH - 1];
    NSString *ext;

    *pic = NULL;
    *width = 0;
    *height = 0;

    ext = UDGetExtension( localName );

    if( ext.length > 0 )
    {
        // Look for the correct loader and use it
        for( i = 0; i < numImageLoaders; i++ )
        {
            if( [ext caseInsensitiveCompare:@(loaders[ i ].ext)] == NSOrderedSame )
            {
                // Load
                loaders[ i ].ImageLoader( fileSystem, localName, game, pic, width, height, problem );
                break;
            }
        }

        // A loader was found
        if( i < numImageLoaders )
        {
            if( *pic == NULL )
            {
                // Loader failed, most likely because the file isn't there;
                // try again without the extension
                orgLoader = i;
                localName = UDStripExtension( name );
            }
            else
            {
                // Something loaded
                return;
            }
        }
        else if ( jka )
        {
            // Jedi Academy: an extension no loader knows is dropped too
            localName = UDStripExtension( localName );
        }
    }

    // Try and find a suitable match using all
    // the image formats supported
    for( i = 0; i < numImageLoaders; i++ )
    {
        if (i == orgLoader)
            continue;

        NSString *altName = [NSString stringWithFormat:@"%@.%s", localName, loaders[ i ].ext];

        // Load
        loaders[ i ].ImageLoader( fileSystem, altName, game, pic, width, height, problem );

        if( *pic )
        {
            break;
        }
    }
}

#pragma mark - R_CreateBuiltinImages

static UDImage *UDImageWithBytes( const byte *data, int width, int height ) {
    return [[UDImage alloc] initWithWidth:width height:height pixels:[NSData dataWithBytes:data length:(NSUInteger)(width * height * 4)]];
}

static UDImage *R_CreateDefaultImage( void ) {
    int     x;
    byte    data[DEFAULT_SIZE][DEFAULT_SIZE][4];

    // the default image will be a box, to allow you to see the mapping coordinates
    memset( data, 32, sizeof( data ) );
    for ( x = 0 ; x < DEFAULT_SIZE ; x++ ) {
        data[0][x][0] =
        data[0][x][1] =
        data[0][x][2] =
        data[0][x][3] = 255;

        data[x][0][0] =
        data[x][0][1] =
        data[x][0][2] =
        data[x][0][3] = 255;

        data[DEFAULT_SIZE-1][x][0] =
        data[DEFAULT_SIZE-1][x][1] =
        data[DEFAULT_SIZE-1][x][2] =
        data[DEFAULT_SIZE-1][x][3] = 255;

        data[x][DEFAULT_SIZE-1][0] =
        data[x][DEFAULT_SIZE-1][1] =
        data[x][DEFAULT_SIZE-1][2] =
        data[x][DEFAULT_SIZE-1][3] = 255;
    }
    return UDImageWithBytes( (byte *)data, DEFAULT_SIZE, DEFAULT_SIZE );
}

static UDImage *R_CreateDlightImage( void ) {
    int     x,y;
    byte    data[DLIGHT_SIZE][DLIGHT_SIZE][4];
    int     b;

    // make a centered inverse-square falloff blob for dynamic lighting
    for (x=0 ; x<DLIGHT_SIZE ; x++) {
        for (y=0 ; y<DLIGHT_SIZE ; y++) {
            float   d;

            d = ( DLIGHT_SIZE/2 - 0.5f - x ) * ( DLIGHT_SIZE/2 - 0.5f - x ) +
                ( DLIGHT_SIZE/2 - 0.5f - y ) * ( DLIGHT_SIZE/2 - 0.5f - y );
            b = (int)( 4000 / d );
            if (b > 255) {
                b = 255;
            } else if ( b < 75 ) {
                b = 0;
            }
            data[y][x][0] =
            data[y][x][1] =
            data[y][x][2] = (byte)b;
            data[y][x][3] = 255;
        }
    }
    return UDImageWithBytes( (byte *)data, DLIGHT_SIZE, DLIGHT_SIZE );
}

/// R_InitFogTable's table, R_FogFactor's lookup.
static float R_FogFactor( float s, float t ) {
    static float fogTable[FOG_TABLE_SIZE];
    static BOOL initialized;
    if ( !initialized ) {
        for ( int i = 0 ; i < FOG_TABLE_SIZE ; i++ ) {
            fogTable[i] = (float)pow( (float)i/(FOG_TABLE_SIZE-1), 0.5 );
        }
        initialized = YES;
    }

    float   d;

    s -= 1.0/512;
    if ( s < 0 ) {
        return 0;
    }
    if ( t < 1.0/32 ) {
        return 0;
    }
    if ( t < 31.0/32 ) {
        s *= (t - 1.0f/32.0f) / (30.0f/32.0f);
    }

    // we need to leave a lot of clamp range
    s *= 8;

    if ( s > 1.0 ) {
        s = 1.0;
    }

    d = fogTable[ (int)(s * (FOG_TABLE_SIZE-1)) ];

    return d;
}

static UDImage *R_CreateFogImage( void ) {
    int     x,y;
    byte    *data;
    float   d;

    data = (byte *)malloc( FOG_S * FOG_T * 4 );

    // S is distance, T is depth
    for (x=0 ; x<FOG_S ; x++) {
        for (y=0 ; y<FOG_T ; y++) {
            d = R_FogFactor( ( x + 0.5f ) / FOG_S, ( y + 0.5f ) / FOG_T );

            data[(y*FOG_S+x)*4+0] =
            data[(y*FOG_S+x)*4+1] =
            data[(y*FOG_S+x)*4+2] = 255;
            data[(y*FOG_S+x)*4+3] = (byte)( 255*d );
        }
    }
    UDImage *image = UDImageWithBytes( data, FOG_S, FOG_T );
    free( data );
    return image;
}

/// A solid image: *white's 255, *identityLight's and *scratch's
/// tr.identityLightByte.
static UDImage *UDSolidImage( byte value, int size ) {
    NSMutableData *pixels = [NSMutableData dataWithLength:(NSUInteger)(size * size * 4)];
    byte *data = pixels.mutableBytes;
    for ( int i = 0; i < size * size; i++ ) {
        data[i * 4 + 0] = data[i * 4 + 1] = data[i * 4 + 2] = value;
        data[i * 4 + 3] = 255;
    }
    return [[UDImage alloc] initWithWidth:size height:size pixels:pixels];
}

#pragma mark - Upload32

/// Upload32's resize: to a power of two, rounded down where the next one
/// up is more than the side (r_roundImagesDown 1).
static void UDResampleToPowerOfTwo( byte **pic, int *width, int *height ) {
    int scaled_width, scaled_height;

    for (scaled_width = 1 ; scaled_width < *width ; scaled_width<<=1)
        ;
    for (scaled_height = 1 ; scaled_height < *height ; scaled_height<<=1)
        ;
    if ( scaled_width > *width )
        scaled_width >>= 1;
    if ( scaled_height > *height )
        scaled_height >>= 1;

    if ( scaled_width != *width || scaled_height != *height ) {
        byte *resampled = UDImageResample( *pic, *width, *height, scaled_width, scaled_height );
        free( *pic );
        *pic = resampled;
        *width = scaled_width;
        *height = scaled_height;
    }
}

@implementation UDImage (UDIdTech3)

+ (UDImage *)ud_idTech3BuiltinImageNamed:(NSString *)name game:(UDGameType)game {
    static NSMutableDictionary<NSString *, UDImage *> *builtins;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        builtins = [NSMutableDictionary dictionary];
        builtins[@"*default"] = R_CreateDefaultImage();
        builtins[@"*white"] = UDSolidImage( 255, 8 );
        builtins[@"*identityLight"] = UDSolidImage( UDIdentityLightByte, 8 );
        builtins[@"*scratch"] = UDSolidImage( UDIdentityLightByte, DEFAULT_SIZE );
        builtins[@"*dlight"] = R_CreateDlightImage();
        builtins[@"*fog"] = R_CreateFogImage();
    });
    if ( game == UDGameTypeJediAcademy ) {
        // the mapped name: lower case, to the first dot, backslashes as slashes,
        // 63 characters at most
        NSString *mapped = name.lowercaseString;
        NSRange dot = [mapped rangeOfString:@"."];
        if ( dot.location != NSNotFound ) mapped = [mapped substringToIndex:dot.location];
        mapped = [mapped stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
        if ( mapped.length > 63 ) mapped = [mapped substringToIndex:63];
        if ( [mapped isEqualToString:@"*screen"] || [mapped hasPrefix:JKA_SCRATCH_PREFIX] ) return builtins[@"*scratch"];
        if ( [mapped isEqualToString:@"*identitylight"] ) return builtins[@"*identityLight"];
        for ( size_t i = 0; i < sizeof( jkaBuiltinImageNames ) / sizeof( jkaBuiltinImageNames[0] ); i++ ) {
            if ( [mapped isEqualToString:jkaBuiltinImageNames[i]] ) return builtins[mapped];
        }
        return nil;
    }
    if ( game == UDGameTypeRTCW ) {
        for ( NSString *builtin in builtins ) {
            if ( [builtin caseInsensitiveCompare:name] == NSOrderedSame ) return builtins[builtin];
        }
        return nil;
    }
    return builtins[name];
}

+ (UDImage *)ud_idTech3ImageNamed:(NSString *)name game:(UDGameType)game fileSystem:(idFileSystem *)fileSystem problem:(NSString **)problem {
    UDImage *builtin = [self ud_idTech3BuiltinImageNamed:name game:game];
    if ( builtin != nil ) return builtin;
    if ( fileSystem == nil || name.length == 0 ) return nil;

    byte *pic = NULL;
    int width = 0, height = 0;
    NSString *loaderProblem = nil;
    R_LoadImage( fileSystem, name, game, &pic, &width, &height, &loaderProblem );
    if ( pic == NULL || width < 1 || height < 1 ) {
        free( pic );
        if ( problem ) *problem = loaderProblem;
        return nil;
    }
    if ( game == UDGameTypeJediAcademy ) {
        // Jedi Academy refuses a picture whose sides are not powers of two
        if ( ( width & ( width - 1 ) ) || ( height & ( height - 1 ) ) ) {
            free( pic );
            if ( problem ) {
                *problem = [NSString stringWithFormat:@"%@ is %d \u00d7 %d: Jedi Academy loads only pictures whose sides are powers of two",
                            name, width, height];
            }
            return nil;
        }
    } else {
        UDResampleToPowerOfTwo( &pic, &width, &height );
    }
    UDImage *image = UDImageWithBytes( pic, width, height );
    free( pic );
    return image;
}

@end

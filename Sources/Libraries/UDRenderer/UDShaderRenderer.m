/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDShaderRenderer.m — tr_shade.c's RB_BeginSurface, R_BindAnimatedImage,
 * ComputeColors, ComputeTexCoords and RB_IterateStagesGeneric, and
 * tr_shade_calc.c's deforms, waves and texture coordinate functions
 * (ioq3's renderergl1; iortcw's and OpenJK's where they differ), with
 * tr_init.c's function tables, tr_noise.c, tr_light.c's
 * R_SetupEntityLighting, tr_surface.c's RB_AddQuadStampExt and
 * tr_shadows.c's RB_ProjectionShadowDeform, ported. What GL does with a
 * stage (GL_State, the projection) is left to the triangle list's
 * renderer; a stage is a pass of its own (r_ext_multitexture 0: nothing
 * collapsed). One surface is drawn, so there is no depth to test.
 */

#import "UDShaderRenderer.h"
#import "UDShaderParser.h"
#import "UDSoftwareRenderer.h"
#import "UDIdTech3Images.h"
#import "idFileSystem.h"
#import "UDQMath.h"

#define FUNCTABLE_SIZE      1024
#define FUNCTABLE_SIZE2     10
#define FUNCTABLE_MASK      ( FUNCTABLE_SIZE - 1 )
#define NOISE_SIZE          256
#define NOISE_MASK          ( NOISE_SIZE - 1 )

// The square: GRID × GRID quads, its half side SQUARE_HALF; the view at
// VIEW_DISTANCE before it.
#define GRID                8
#define SQUARE_HALF         64.0f
#define VIEW_DISTANCE       80.0f
// SHADER_MAX_VERTEXES, SHADER_MAX_INDEXES: the square's fit, and a 2D
// batch's (RB_CHECKOVERFLOW ends it there)
#define MAX_VERTEXES        1000
#define MAX_INDEXES         ( 6 * MAX_VERTEXES )

typedef float vec3_t[3];
typedef unsigned char byte;

#define DotProduct( a, b )          ( ( a )[0] * ( b )[0] + ( a )[1] * ( b )[1] + ( a )[2] * ( b )[2] )
#define VectorSubtract( a, b, c )   ( ( c )[0] = ( a )[0] - ( b )[0], ( c )[1] = ( a )[1] - ( b )[1], ( c )[2] = ( a )[2] - ( b )[2] )
#define VectorAdd( a, b, c )        ( ( c )[0] = ( a )[0] + ( b )[0], ( c )[1] = ( a )[1] + ( b )[1], ( c )[2] = ( a )[2] + ( b )[2] )
#define VectorCopy( a, b )          ( ( b )[0] = ( a )[0], ( b )[1] = ( a )[1], ( b )[2] = ( a )[2] )
#define VectorScale( v, s, o )      ( ( o )[0] = ( v )[0] * ( s ), ( o )[1] = ( v )[1] * ( s ), ( o )[2] = ( v )[2] * ( s ) )
#define VectorMA( v, s, b, o )      ( ( o )[0] = ( v )[0] + ( b )[0] * ( s ), ( o )[1] = ( v )[1] + ( b )[1] * ( s ), ( o )[2] = ( v )[2] + ( b )[2] * ( s ) )
#define LERP( a, b, w )             ( ( a ) * ( 1.0f - ( w ) ) + ( b ) * ( w ) )

static float VectorLength( const vec3_t v ) {
    return sqrtf( DotProduct( v, v ) );
}

static float VectorNormalize( vec3_t v ) {
    float length = VectorLength( v );
    if ( length ) {
        float ilength = 1 / length;
        v[0] *= ilength;
        v[1] *= ilength;
        v[2] *= ilength;
    }
    return length;
}

/// VectorNormalizeFast: Q_rsqrt's, which is near enough 1 / sqrt.
static void VectorNormalizeFast( vec3_t v ) {
    float d = DotProduct( v, v );
    if ( d == 0 ) return;
    float ilength = 1.0f / sqrtf( d );
    v[0] *= ilength;
    v[1] *= ilength;
    v[2] *= ilength;
}

static void CrossProduct( const vec3_t v1, const vec3_t v2, vec3_t cross ) {
    cross[0] = v1[1] * v2[2] - v1[2] * v2[1];
    cross[1] = v1[2] * v2[0] - v1[0] * v2[2];
    cross[2] = v1[0] * v2[1] - v1[1] * v2[0];
}

#pragma mark - tr_init.c's tables, tr_noise.c

static float sinTable[FUNCTABLE_SIZE];
static float squareTable[FUNCTABLE_SIZE];
static float triangleTable[FUNCTABLE_SIZE];
static float sawToothTable[FUNCTABLE_SIZE];
static float inverseSawToothTable[FUNCTABLE_SIZE];

static float s_noise_table[NOISE_SIZE];
static int s_noise_perm[NOISE_SIZE];

static void UDInitTables( void ) {
    static dispatch_once_t once;
    dispatch_once( &once, ^{
        //
        // init function tables
        //
        for ( int i = 0; i < FUNCTABLE_SIZE; i++ )
        {
            sinTable[i]     = sinf( ( i * 360.0f / ( ( float ) ( FUNCTABLE_SIZE - 1 ) ) ) * (float)M_PI / 180.0f );
            squareTable[i]  = ( i < FUNCTABLE_SIZE/2 ) ? 1.0f : -1.0f;
            sawToothTable[i] = (float)i / FUNCTABLE_SIZE;
            inverseSawToothTable[i] = 1.0f - sawToothTable[i];

            if ( i < FUNCTABLE_SIZE / 2 )
            {
                if ( i < FUNCTABLE_SIZE / 4 )
                {
                    triangleTable[i] = ( float ) i / ( FUNCTABLE_SIZE / 4 );
                }
                else
                {
                    triangleTable[i] = 1.0f - triangleTable[i-FUNCTABLE_SIZE / 4];
                }
            }
            else
            {
                triangleTable[i] = -triangleTable[i-FUNCTABLE_SIZE/2];
            }
        }

        // R_NoiseInit: rand() as OpenJK seeds it (srand( 1001 )); ioq3's
        // does not seed it, so its table is whatever the C library's
        // sequence is at that point. (rand_r: the same sequence, without
        // touching the process's.)
        unsigned int seed = 1001;
        for ( int i = 0; i < NOISE_SIZE; i++ )
        {
            s_noise_table[i] = ( float ) ( ( ( rand_r( &seed ) / ( float ) RAND_MAX ) * 2.0 - 1.0 ) );
            s_noise_perm[i] = ( unsigned char ) ( rand_r( &seed ) / ( float ) RAND_MAX * 255 );
        }
    });
}

#define VAL( a ) s_noise_perm[ ( a ) & ( NOISE_MASK )]
#define INDEX( x, y, z, t ) VAL( x + VAL( y + VAL( z + VAL( t ) ) ) )

static float GetNoiseValue( int x, int y, int z, int t )
{
    int index = INDEX( ( int ) x, ( int ) y, ( int ) z, ( int ) t );

    return s_noise_table[index];
}

/// OpenJK's.
static float GetNoiseTime( int t )
{
    int index = VAL( t );

    return (1 + s_noise_table[index]);
}

static float R_NoiseGet4f( float x, float y, float z, double t )
{
    int i;
    int ix, iy, iz, it;
    float fx, fy, fz, ft;
    float front[4];
    float back[4];
    float fvalue, bvalue, value[2], finalvalue;

    ix = ( int ) floor( x );
    fx = x - ix;
    iy = ( int ) floor( y );
    fy = y - iy;
    iz = ( int ) floor( z );
    fz = z - iz;
    it = ( int ) floor( t );
    ft = (float)( t - it );

    for ( i = 0; i < 2; i++ )
    {
        front[0] = GetNoiseValue( ix, iy, iz, it + i );
        front[1] = GetNoiseValue( ix+1, iy, iz, it + i );
        front[2] = GetNoiseValue( ix, iy+1, iz, it + i );
        front[3] = GetNoiseValue( ix+1, iy+1, iz, it + i );

        back[0] = GetNoiseValue( ix, iy, iz + 1, it + i );
        back[1] = GetNoiseValue( ix+1, iy, iz + 1, it + i );
        back[2] = GetNoiseValue( ix, iy+1, iz + 1, it + i );
        back[3] = GetNoiseValue( ix+1, iy+1, iz + 1, it + i );

        fvalue = LERP( LERP( front[0], front[1], fx ), LERP( front[2], front[3], fx ), fy );
        bvalue = LERP( LERP( back[0], back[1], fx ), LERP( back[2], back[3], fx ), fy );

        value[i] = LERP( fvalue, bvalue, fz );
    }

    finalvalue = LERP( value[0], value[1], ft );

    return finalvalue;
}

#pragma mark - The surface (shaderCommands_t)

typedef struct {
    float   xyz[MAX_VERTEXES][4];
    float   normal[MAX_VERTEXES][4];
    float   texCoords[MAX_VERTEXES][2][2];
    byte    vertexColors[MAX_VERTEXES][4];
    int     indexes[MAX_INDEXES];
    int     numVertexes;
    int     numIndexes;
    double  shaderTime;
    // svars
    byte    colors[MAX_VERTEXES][4];
    float   texcoords[MAX_VERTEXES][2];
} UDTess;

/// What R_SetupEntityLighting leaves on the entity.
typedef struct {
    vec3_t  ambientLight;
    vec3_t  directedLight;
    vec3_t  lightDir;
    int     ambientLightInt;
} UDEntityLighting;

@interface UDShaderRenderer () {
    UDTess tess;
    UDEntityLighting ent;
    unsigned char _entityColor[4];
    // the view: backEnd.viewParms.or (the world's), and backEnd.or (the
    // entity's, the same: it is at the origin, its axis the world's)
    vec3_t viewOrigin;
    vec3_t viewAxis[3];
    double floatTime;
    __unsafe_unretained UDShaderParser *shader;
    BOOL failed;
    // 2D (backEnd.projection2D): the list drawn into, the surface's
    // shader (tess.shader), backEnd.color2D
    UDTriangleList *list2D;
    UDShaderParser *shader2D;
    byte color2D[4];
    // the 3D view and entity, kept while 2D's are drawn
    unsigned char saved3DEntityColor[4];
    vec3_t saved3DViewOrigin;
    vec3_t saved3DViewAxis[3];
    // a scene's view (RE_RenderScene's refdef) while it is drawn: the
    // picture's size and the tangents of half its fields of view; the
    // list drawn into, the entity whose surface is made
    BOOL inScene;
    UDRefDef sceneRefdef;
    float sceneTanX, sceneTanY;
    UDTriangleList *sceneList;
    const UDRefEntity *currentEntity;
    // the renderer's q_math.c holdrand (Q_flrand's)
    unsigned int rendererRandom;
}
@property (nonatomic, strong, nullable) idFileSystem *fileSystem;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *images;     // UDImage, or NSNull for none
@property (nonatomic, copy, readwrite, nullable) NSString *problem;
// the scene: its entities (UDRefEntity), its polys (UDScenePoly) and their
// vertices (UDPolyVert), the shaders they are drawn with (NSNull for
// tr.defaultShader), kept while it is
@property (nonatomic, strong) NSMutableData *sceneEntities;
@property (nonatomic, strong) NSMutableData *scenePolys;
@property (nonatomic, strong) NSMutableData *sceneVerts;
@property (nonatomic, strong) NSMutableArray *sceneShaders;
/// tr.sortedShaders' order within a sort: the order shaders came in.
@property (nonatomic, strong) NSMapTable *shaderOrder;
/// tr.defaultShader
@property (nonatomic, strong, nullable) UDShaderParser *defaultShader;
@end

@implementation UDShaderRenderer

- (instancetype)initWithGame:(UDGameType)game fileSystem:(idFileSystem *)fileSystem {
    self = [super init];
    if (self) {
        UDInitTables();
        _game = game;
        _fileSystem = fileSystem;
        _size = 256;
        _images = [NSMutableDictionary dictionary];
        rendererRandom = 0x89abcdef;
        _sceneEntities = [NSMutableData data];
        _scenePolys = [NSMutableData data];
        _sceneVerts = [NSMutableData data];
        _sceneShaders = [NSMutableArray array];
        _shaderOrder = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality
                                             valueOptions:NSPointerFunctionsStrongMemory];
        memset( _entityColor, 255, sizeof( _entityColor ) );
        // the view down −X, from VIEW_DISTANCE before the square
        viewOrigin[0] = VIEW_DISTANCE; viewOrigin[1] = 0; viewOrigin[2] = 0;
        viewAxis[0][0] = -1; viewAxis[0][1] = 0; viewAxis[0][2] = 0;    // forward
        viewAxis[1][0] = 0; viewAxis[1][1] = -1; viewAxis[1][2] = 0;    // left
        viewAxis[2][0] = 0; viewAxis[2][1] = 0; viewAxis[2][2] = 1;     // up
    }
    return self;
}

- (unsigned char *)entityColor {
    return _entityColor;
}

- (UDImage *)imageNamed:(NSString *)name {
    id known = self.images[name];
    if (known != nil) return known == [NSNull null] ? nil : known;
    UDImage *image = [UDImage ud_idTech3ImageNamed:name game:self.game fileSystem:self.fileSystem problem:NULL];
    self.images[name] = image ?: (id)[NSNull null];
    return image;
}

- (BOOL)isJKA {
    return self.game == UDGameTypeJediAcademy;
}

- (BOOL)isRTCW {
    return self.game == UDGameTypeRTCW;
}

#pragma mark - Waves

/// ri.Error( ERR_DROP, … ): the game stops drawing (and drops to its console).
- (void)dropWithError:(NSString *)message {
    if (!failed) self.problem = message;
    failed = YES;
}

- (const float *)tableForFunc:(int)func {
    switch ( func )
    {
    case UDShaderGenFuncSin:
        return sinTable;
    case UDShaderGenFuncTriangle:
        return triangleTable;
    case UDShaderGenFuncSquare:
        return squareTable;
    case UDShaderGenFuncSawtooth:
        return sawToothTable;
    case UDShaderGenFuncInverseSawtooth:
        return inverseSawToothTable;
    case UDShaderGenFuncNone:
    default:
        break;
    }

    [self dropWithError:[NSString stringWithFormat:@"TableForFunc called with invalid function '%d' in shader '%@'", func, shader.name]];
    return NULL;
}

/// WAVEVALUE: ioq3's index is an int64_t, OpenJK's Q_ftol's int.
- (float)waveValue:(const float *)table base:(float)base amplitude:(float)amplitude phase:(float)phase freq:(float)freq {
    double x = ( phase + tess.shaderTime * freq ) * FUNCTABLE_SIZE;
    int64_t index = self.isJKA ? (int64_t)(int)x : (int64_t)x;
    return base + table[ index & FUNCTABLE_MASK ] * amplitude;
}

/// EvalWaveForm (OpenJK's: noise and random too).
- (float)evalWaveForm:(const UDShaderWaveForm *)wf {
    if ( self.isJKA ) {
        if ( wf->func == UDShaderGenFuncNoise ) {
            return ( wf->base + R_NoiseGet4f( 0, 0, 0, ( floatTime + wf->phase ) * wf->frequency ) * wf->amplitude );
        } else if ( wf->func == UDShaderGenFuncRandom ) {
            if ( GetNoiseTime( (int)( floatTime * 1000 ) + (int)wf->phase ) <= wf->frequency ) {
                return (wf->base + wf->amplitude);
            } else {
                return wf->base;
            }
        }
    }
    const float *table = [self tableForFunc:wf->func];
    if ( table == NULL ) return 0;
    return [self waveValue:table base:wf->base amplitude:wf->amplitude phase:wf->phase freq:wf->frequency];
}

- (float)evalWaveFormClamped:(const UDShaderWaveForm *)wf {
    float glow = [self evalWaveForm:wf];

    if ( glow < 0 )
    {
        return 0;
    }

    if ( glow > 1 )
    {
        return 1;
    }

    return glow;
}

#pragma mark - Deformations

/*
========================
RB_CalcDeformVertexes

========================
*/
- (void)calcDeformVertexes:(const UDShaderDeform *)ds {
    int i;
    vec3_t  offset;
    float   scale;
    float   *xyz = ( float * ) tess.xyz;
    float   *normal = ( float * ) tess.normal;
    const float *table;

    if ( ds->deformationWave.frequency == 0 )
    {
        scale = [self evalWaveForm:&ds->deformationWave];

        for ( i = 0; i < tess.numVertexes; i++, xyz += 4, normal += 4 )
        {
            VectorScale( normal, scale, offset );

            xyz[0] += offset[0];
            xyz[1] += offset[1];
            xyz[2] += offset[2];
        }
    }
    else
    {
        table = [self tableForFunc:ds->deformationWave.func];
        if ( table == NULL ) return;

        for ( i = 0; i < tess.numVertexes; i++, xyz += 4, normal += 4 )
        {
            float off = ( xyz[0] + xyz[1] + xyz[2] ) * ds->deformationSpread;

            scale = [self waveValue:table base:ds->deformationWave.base
                          amplitude:ds->deformationWave.amplitude
                              phase:ds->deformationWave.phase + off
                               freq:ds->deformationWave.frequency];

            VectorScale( normal, scale, offset );

            xyz[0] += offset[0];
            xyz[1] += offset[1];
            xyz[2] += offset[2];
        }
    }
}

/*
=========================
RB_CalcDeformNormals

Wiggle the normals for wavy environment mapping
=========================
*/
- (void)calcDeformNormals:(const UDShaderDeform *)ds {
    int i;
    float   scale;
    float   *xyz = ( float * ) tess.xyz;
    float   *normal = ( float * ) tess.normal;

    for ( i = 0; i < tess.numVertexes; i++, xyz += 4, normal += 4 ) {
        scale = 0.98f;
        scale = R_NoiseGet4f( xyz[0] * scale, xyz[1] * scale, xyz[2] * scale,
            tess.shaderTime * ds->deformationWave.frequency );
        normal[ 0 ] += ds->deformationWave.amplitude * scale;

        scale = 0.98f;
        scale = R_NoiseGet4f( 100 + xyz[0] * scale, xyz[1] * scale, xyz[2] * scale,
            tess.shaderTime * ds->deformationWave.frequency );
        normal[ 1 ] += ds->deformationWave.amplitude * scale;

        scale = 0.98f;
        scale = R_NoiseGet4f( 200 + xyz[0] * scale, xyz[1] * scale, xyz[2] * scale,
            tess.shaderTime * ds->deformationWave.frequency );
        normal[ 2 ] += ds->deformationWave.amplitude * scale;

        VectorNormalizeFast( normal );
    }
}

/*
========================
RB_CalcBulgeVertexes

========================
*/
- (void)calcBulgeVertexes:(const UDShaderDeform *)ds {
    int i;
    float       *xyz = ( float * ) tess.xyz;
    float       *normal = ( float * ) tess.normal;
    double      now;

    // OpenJK's: no speed and no width is the height all over
    if ( self.isJKA && ds->bulgeSpeed == 0.0f && ds->bulgeWidth == 0.0f )
    {
        for ( i = 0; i < tess.numVertexes; i++, xyz += 4, normal += 4 )
        {
            xyz[0] += normal[0] * ds->bulgeHeight;
            xyz[1] += normal[1] * ds->bulgeHeight;
            xyz[2] += normal[2] * ds->bulgeHeight;
        }
        return;
    }

    // backEnd.refdef.time: the frame's milliseconds
    now = (int)( floatTime * 1000 ) * 0.001 * ds->bulgeSpeed;

    for ( i = 0; i < tess.numVertexes; i++, xyz += 4, normal += 4 ) {
        int64_t off;
        float scale;

        off = (int64_t)( (float)( FUNCTABLE_SIZE / (M_PI*2) ) * ( tess.texCoords[i][0][0] * ds->bulgeWidth + now ) );

        scale = sinTable[ off & FUNCTABLE_MASK ] * ds->bulgeHeight;

        xyz[0] += normal[0] * scale;
        xyz[1] += normal[1] * scale;
        xyz[2] += normal[2] * scale;
    }
}

/*
======================
RB_CalcMoveVertexes

A deformation that can move an entire surface along a wave path
======================
*/
- (void)calcMoveVertexes:(const UDShaderDeform *)ds {
    int         i;
    float       *xyz;
    const float *table;
    float       scale;
    vec3_t      offset;

    table = [self tableForFunc:ds->deformationWave.func];
    if ( table == NULL ) return;

    scale = [self waveValue:table base:ds->deformationWave.base
                  amplitude:ds->deformationWave.amplitude
                      phase:ds->deformationWave.phase
                       freq:ds->deformationWave.frequency];

    VectorScale( ds->moveVector, scale, offset );

    xyz = ( float * ) tess.xyz;
    for ( i = 0; i < tess.numVertexes; i++, xyz += 4 ) {
        VectorAdd( xyz, offset, xyz );
    }
}

/// RB_ProjectionShadowDeform: the entity's shadow plane is its origin's
/// height (e.shadowPlane 0: no ground under it).
- (void)projectionShadowDeform {
    float   *xyz;
    int     i;
    float   h;
    vec3_t  ground;
    vec3_t  light;
    float   groundDist;
    float   d;
    vec3_t  lightDir;

    xyz = ( float * ) tess.xyz;

    // backEnd.or.axis: the entity's, the world's
    ground[0] = 0;
    ground[1] = 0;
    ground[2] = 1;

    groundDist = 0;

    VectorCopy( ent.lightDir, lightDir );
    d = DotProduct( lightDir, ground );
    // don't let the shadows get too long or go negative
    if ( d < 0.5 ) {
        VectorMA( lightDir, (0.5f - d), ground, lightDir );
        d = DotProduct( lightDir, ground );
    }
    d = 1.0f / d;

    light[0] = lightDir[0] * d;
    light[1] = lightDir[1] * d;
    light[2] = lightDir[2] * d;

    for ( i = 0; i < tess.numVertexes; i++, xyz += 4 ) {
        h = DotProduct( xyz, ground ) + groundDist;

        xyz[0] -= light[0] * h;
        xyz[1] -= light[1] * h;
        xyz[2] -= light[2] * h;
    }
}

/// RB_AddQuadStampExt
- (void)addQuadStamp:(const vec3_t)origin left:(const vec3_t)left up:(const vec3_t)up color:(const byte *)color
                  s1:(float)s1 t1:(float)t1 s2:(float)s2 t2:(float)t2 {
    vec3_t      normal;
    int         ndx;

    if ( tess.numVertexes + 4 > MAX_VERTEXES || tess.numIndexes + 6 > MAX_INDEXES ) return;

    ndx = tess.numVertexes;

    // triangle indexes for a simple quad
    tess.indexes[ tess.numIndexes ] = ndx;
    tess.indexes[ tess.numIndexes + 1 ] = ndx + 1;
    tess.indexes[ tess.numIndexes + 2 ] = ndx + 3;

    tess.indexes[ tess.numIndexes + 3 ] = ndx + 3;
    tess.indexes[ tess.numIndexes + 4 ] = ndx + 1;
    tess.indexes[ tess.numIndexes + 5 ] = ndx + 2;

    tess.xyz[ndx][0] = origin[0] + left[0] + up[0];
    tess.xyz[ndx][1] = origin[1] + left[1] + up[1];
    tess.xyz[ndx][2] = origin[2] + left[2] + up[2];

    tess.xyz[ndx+1][0] = origin[0] - left[0] + up[0];
    tess.xyz[ndx+1][1] = origin[1] - left[1] + up[1];
    tess.xyz[ndx+1][2] = origin[2] - left[2] + up[2];

    tess.xyz[ndx+2][0] = origin[0] - left[0] - up[0];
    tess.xyz[ndx+2][1] = origin[1] - left[1] - up[1];
    tess.xyz[ndx+2][2] = origin[2] - left[2] - up[2];

    tess.xyz[ndx+3][0] = origin[0] + left[0] - up[0];
    tess.xyz[ndx+3][1] = origin[1] + left[1] - up[1];
    tess.xyz[ndx+3][2] = origin[2] + left[2] - up[2];

    // constant normal all the way around
    normal[0] = -viewAxis[0][0];
    normal[1] = -viewAxis[0][1];
    normal[2] = -viewAxis[0][2];

    for ( int k = 0; k < 4; k++ ) {
        tess.normal[ndx+k][0] = normal[0];
        tess.normal[ndx+k][1] = normal[1];
        tess.normal[ndx+k][2] = normal[2];
    }

    // standard square texture coordinates
    tess.texCoords[ndx][0][0] = tess.texCoords[ndx][1][0] = s1;
    tess.texCoords[ndx][0][1] = tess.texCoords[ndx][1][1] = t1;

    tess.texCoords[ndx+1][0][0] = tess.texCoords[ndx+1][1][0] = s2;
    tess.texCoords[ndx+1][0][1] = tess.texCoords[ndx+1][1][1] = t1;

    tess.texCoords[ndx+2][0][0] = tess.texCoords[ndx+2][1][0] = s2;
    tess.texCoords[ndx+2][0][1] = tess.texCoords[ndx+2][1][1] = t2;

    tess.texCoords[ndx+3][0][0] = tess.texCoords[ndx+3][1][0] = s1;
    tess.texCoords[ndx+3][0][1] = tess.texCoords[ndx+3][1][1] = t2;

    // constant color all the way around
    for ( int k = 0; k < 4; k++ ) {
        memcpy( tess.vertexColors[ndx+k], color, 4 );
    }

    tess.numVertexes += 4;
    tess.numIndexes += 6;
}

/*
=====================
AutospriteDeform

Assuming all the triangles for this shader are independent
quads, rebuild them as forward facing sprites
=====================
*/
- (void)autospriteDeform {
    int     i;
    int     oldVerts;
    vec3_t  mid, delta;
    float   radius;
    vec3_t  left, up;
    vec3_t  leftDir, upDir;
    float   oldXyz[MAX_VERTEXES][4];
    byte    oldColors[MAX_VERTEXES][4];

    memcpy( oldXyz, tess.xyz, sizeof( oldXyz ) );
    memcpy( oldColors, tess.vertexColors, sizeof( oldColors ) );

    oldVerts = tess.numVertexes;
    tess.numVertexes = 0;
    tess.numIndexes = 0;

    // the entity's axis is the world's: GlobalVectorToLocal leaves them
    VectorCopy( viewAxis[1], leftDir );
    VectorCopy( viewAxis[2], upDir );

    for ( i = 0 ; i < oldVerts ; i+=4 ) {
        // find the midpoint
        const float *xyz = oldXyz[i];

        mid[0] = 0.25f * (xyz[0] + xyz[4] + xyz[8] + xyz[12]);
        mid[1] = 0.25f * (xyz[1] + xyz[5] + xyz[9] + xyz[13]);
        mid[2] = 0.25f * (xyz[2] + xyz[6] + xyz[10] + xyz[14]);

        VectorSubtract( xyz, mid, delta );
        radius = VectorLength( delta ) * 0.707f;       // / sqrt(2)

        VectorScale( leftDir, radius, left );
        VectorScale( upDir, radius, up );

        // RB_AddQuadStamp: the whole texture over each
        [self addQuadStamp:mid left:left up:up color:oldColors[i] s1:0 t1:0 s2:1 t2:1];
    }
}

/*
=====================
Autosprite2Deform

Autosprite2 will pivot a rectangular quad along the center of its long axis
=====================
*/
static const int edgeVerts[6][2] = {
    { 0, 1 },
    { 0, 2 },
    { 0, 3 },
    { 1, 2 },
    { 1, 3 },
    { 2, 3 }
};

- (void)autosprite2Deform {
    int     i, j, k;
    int     indexes;
    float   *xyz;
    vec3_t  forward;

    VectorCopy( viewAxis[0], forward );

    // this is a lot of work for two triangles...
    // we could precalculate a lot of it is an issue, but it would mess up
    // the shader abstraction
    for ( i = 0, indexes = 0 ; i < tess.numVertexes ; i+=4, indexes+=6 ) {
        float   lengths[2];
        int     nums[2];
        vec3_t  mid[2];
        vec3_t  major, minor;
        float   *v1, *v2;

        // find the midpoint
        xyz = tess.xyz[i];

        // identify the two shortest edges
        nums[0] = nums[1] = 0;
        lengths[0] = lengths[1] = 999999;

        for ( j = 0 ; j < 6 ; j++ ) {
            float   l;
            vec3_t  temp;

            v1 = xyz + 4 * edgeVerts[j][0];
            v2 = xyz + 4 * edgeVerts[j][1];

            VectorSubtract( v1, v2, temp );

            l = DotProduct( temp, temp );
            if ( l < lengths[0] ) {
                nums[1] = nums[0];
                lengths[1] = lengths[0];
                nums[0] = j;
                lengths[0] = l;
            } else if ( l < lengths[1] ) {
                nums[1] = j;
                lengths[1] = l;
            }
        }

        for ( j = 0 ; j < 2 ; j++ ) {
            v1 = xyz + 4 * edgeVerts[nums[j]][0];
            v2 = xyz + 4 * edgeVerts[nums[j]][1];

            mid[j][0] = 0.5f * (v1[0] + v2[0]);
            mid[j][1] = 0.5f * (v1[1] + v2[1]);
            mid[j][2] = 0.5f * (v1[2] + v2[2]);
        }

        // find the vector of the major axis
        VectorSubtract( mid[1], mid[0], major );

        // cross this with the view direction to get minor axis
        CrossProduct( major, forward, minor );
        VectorNormalize( minor );

        // re-project the points
        for ( j = 0 ; j < 2 ; j++ ) {
            float   l;

            v1 = xyz + 4 * edgeVerts[nums[j]][0];
            v2 = xyz + 4 * edgeVerts[nums[j]][1];

            l = 0.5f * sqrtf( lengths[j] );

            // we need to see which direction this edge
            // is used to determine direction of projection
            for ( k = 0 ; k < 5 ; k++ ) {
                if ( tess.indexes[ indexes + k ] == i + edgeVerts[nums[j]][0]
                    && tess.indexes[ indexes + k + 1 ] == i + edgeVerts[nums[j]][1] ) {
                    break;
                }
            }

            if ( k == 5 ) {
                VectorMA( mid[j], l, minor, v1 );
                VectorMA( mid[j], -l, minor, v2 );
            } else {
                VectorMA( mid[j], -l, minor, v1 );
                VectorMA( mid[j], l, minor, v2 );
            }
        }
    }
}

/*
=====================
RB_DeformTessGeometry

=====================
*/
- (void)deformTessGeometry {
    int     i;
    const UDShaderDeform *ds;

    for ( i = 0 ; i < shader.numDeforms ; i++ ) {
        ds = &shader.deforms[ i ];

        switch ( ds->deformation ) {
        case UDShaderDeformNone:
            break;
        case UDShaderDeformNormals:
            [self calcDeformNormals:ds];
            break;
        case UDShaderDeformWave:
            [self calcDeformVertexes:ds];
            break;
        case UDShaderDeformBulge:
            [self calcBulgeVertexes:ds];
            break;
        case UDShaderDeformMove:
            [self calcMoveVertexes:ds];
            break;
        case UDShaderDeformProjectionShadow:
            [self projectionShadowDeform];
            break;
        case UDShaderDeformAutosprite:
            [self autospriteDeform];
            break;
        case UDShaderDeformAutosprite2:
            [self autosprite2Deform];
            break;
        default:
            // DEFORM_TEXT0 … 7: DeformText( backEnd.refdef.text[n] ), the
            // surface made a quad a character; the refdef has no text, so
            // none
            if ( ds->deformation >= UDShaderDeformText0 && ds->deformation <= UDShaderDeformText0 + 7 ) {
                tess.numIndexes = 0;
                tess.numVertexes = 0;
            }
            break;
        }
    }
}

#pragma mark - Colors

/// R_SetupEntityLighting, RDF_NOWORLDMODEL: no light grid, no dynamic lights.
- (void)setupEntityLighting {
    const float identityLight = 1;
    vec3_t sunDirection;
    if ( shader.hasSun ) {
        VectorCopy( shader.sunDirection, sunDirection );
    } else {
        // RE_LoadWorldMap's
        sunDirection[0] = 0.45f;
        sunDirection[1] = 0.3f;
        sunDirection[2] = 0.9f;
        VectorNormalize( sunDirection );
    }
    ent.ambientLight[0] = ent.ambientLight[1] = ent.ambientLight[2] = identityLight * 150;
    ent.directedLight[0] = ent.directedLight[1] = ent.directedLight[2] = identityLight * 150;
    VectorCopy( sunDirection, ent.lightDir );

    // bonus items and view weapons have a fixed minimum add
    // give everything a minimum light add
    ent.ambientLight[0] += identityLight * 32;
    ent.ambientLight[1] += identityLight * 32;
    ent.ambientLight[2] += identityLight * 32;

    //
    // modify the light by dynamic lights
    //
    float d = VectorLength( ent.directedLight );
    vec3_t lightDir;
    VectorScale( ent.lightDir, d, lightDir );

    // clamp ambient
    for ( int i = 0 ; i < 3 ; i++ ) {
        if ( ent.ambientLight[i] > 255 ) {
            ent.ambientLight[i] = 255;
        }
    }

    // save out the byte packet version
    byte *ambient = (byte *)&ent.ambientLightInt;
    ambient[0] = (byte)(int)ent.ambientLight[0];
    ambient[1] = (byte)(int)ent.ambientLight[1];
    ambient[2] = (byte)(int)ent.ambientLight[2];
    ambient[3] = 0xff;

    // transform the direction to local space (the entity's axis is the world's)
    VectorNormalize( lightDir );
    VectorCopy( lightDir, ent.lightDir );
}

/// RB_CalcDiffuseColor
- (void)calcDiffuseColor:(byte *)colors {
    int             i, j;
    float           *normal;
    float           incoming;

    normal = tess.normal[0];

    for (i = 0 ; i < tess.numVertexes ; i++, normal += 4) {
        incoming = DotProduct (normal, ent.lightDir);
        if ( incoming <= 0 ) {
            memcpy( &colors[i*4], &ent.ambientLightInt, 4 );
            continue;
        }
        j = (int)( ent.ambientLight[0] + incoming * ent.directedLight[0] );
        if ( j > 255 ) {
            j = 255;
        }
        colors[i*4+0] = (byte)j;

        j = (int)( ent.ambientLight[1] + incoming * ent.directedLight[1] );
        if ( j > 255 ) {
            j = 255;
        }
        colors[i*4+1] = (byte)j;

        j = (int)( ent.ambientLight[2] + incoming * ent.directedLight[2] );
        if ( j > 255 ) {
            j = 255;
        }
        colors[i*4+2] = (byte)j;

        colors[i*4+3] = 255;
    }
}

/// RB_CalcDiffuseEntityColor (OpenJK's)
- (void)calcDiffuseEntityColor:(byte *)colors {
    int             i;
    float           *normal;
    float           incoming;
    byte            ambientLightInt[4];
    float           j,r,g,b;

    r = _entityColor[0]/255.0f;
    g = _entityColor[1]/255.0f;
    b = _entityColor[2]/255.0f;

    ambientLightInt[0] = (byte)(int)( r*ent.ambientLight[0] );
    ambientLightInt[1] = (byte)(int)( g*ent.ambientLight[1] );
    ambientLightInt[2] = (byte)(int)( b*ent.ambientLight[2] );
    ambientLightInt[3] = _entityColor[3];

    normal = tess.normal[0];

    for ( i = 0 ; i < tess.numVertexes ; i++, normal += 4)
    {
        incoming = DotProduct (normal, ent.lightDir);
        if ( incoming <= 0 ) {
            memcpy( &colors[i*4], ambientLightInt, 4 );
            continue;
        }
        j = ( ent.ambientLight[0] + incoming * ent.directedLight[0] );
        if ( j > 255 ) {
            j = 255;
        }
        colors[i*4+0] = (byte)(int)(j*r);

        j = ( ent.ambientLight[1] + incoming * ent.directedLight[1] );
        if ( j > 255 ) {
            j = 255;
        }
        colors[i*4+1] = (byte)(int)(j*g);

        j = ( ent.ambientLight[2] + incoming * ent.directedLight[2] );
        if ( j > 255 ) {
            j = 255;
        }
        colors[i*4+2] = (byte)(int)(j*b);

        colors[i*4+3] = _entityColor[3];
    }
}

/// RB_CalcWaveColor
- (void)calcWaveColor:(const UDShaderWaveForm *)wf colors:(byte *)dstColors {
    int i;
    int v;
    float glow;
    const float identityLight = 1;

    if ( wf->func == UDShaderGenFuncNoise ) {
        glow = wf->base + R_NoiseGet4f( 0, 0, 0, ( tess.shaderTime + wf->phase ) * wf->frequency ) * wf->amplitude;
    } else {
        glow = [self evalWaveForm:wf] * identityLight;
    }

    if ( glow < 0 ) {
        glow = 0;
    }
    else if ( glow > 1 ) {
        glow = 1;
    }

    v = (int)( 255 * glow );
    for ( i = 0; i < tess.numVertexes; i++ ) {
        dstColors[i*4+0] = dstColors[i*4+1] = dstColors[i*4+2] = (byte)v;
        dstColors[i*4+3] = 255;
    }
}

/// RB_CalcWaveAlpha
- (void)calcWaveAlpha:(const UDShaderWaveForm *)wf colors:(byte *)dstColors {
    int i;
    int v;
    float glow;

    glow = [self evalWaveFormClamped:wf];

    v = (int)( 255 * glow );

    for ( i = 0; i < tess.numVertexes; i++, dstColors += 4 )
    {
        dstColors[3] = (byte)v;
    }
}

/*
** RB_CalcSpecularAlpha
**
** Calculates specular coefficient and places it in the alpha channel
*/
- (void)calcSpecularAlpha:(byte *)alphas {
    static const vec3_t lightOrigin = { -960, 1980, 96 };      // FIXME: track dynamically
    int         i;
    float       *v, *normal;
    vec3_t      viewer,  reflected;
    float       l, d;
    int         b;
    vec3_t      lightDir;

    v = tess.xyz[0];
    normal = tess.normal[0];

    alphas += 3;

    for (i = 0 ; i < tess.numVertexes ; i++, v += 4, normal += 4, alphas += 4) {
        float ilength;

        VectorSubtract( lightOrigin, v, lightDir );
        VectorNormalizeFast( lightDir );

        // calculate the specular color
        d = DotProduct (normal, lightDir);

        // we don't optimize for the d < 0 case since this tends to
        // cause visual artifacts such as faceted "snapping"
        reflected[0] = normal[0]*2*d - lightDir[0];
        reflected[1] = normal[1]*2*d - lightDir[1];
        reflected[2] = normal[2]*2*d - lightDir[2];

        VectorSubtract (viewOrigin, v, viewer);
        ilength = 1.0f / sqrtf( DotProduct( viewer, viewer ) );
        l = DotProduct (reflected, viewer);
        l *= ilength;

        if (l < 0) {
            b = 0;
        } else {
            l = l*l;
            l = l*l;
            b = (int)( l * 255 );
            if (b > 255) {
                b = 255;
            }
        }

        *alphas = (byte)b;
    }
}

/*
===============
ComputeColors
===============
*/
- (void)computeColors:(UDShaderStageInfo *)pStage {
    int     i;
    const float identityLight = 1;
    const byte identityLightByte = 255;
    UDShaderColorGen rgbGen = pStage.rgbGen;
    UDShaderAlphaGen alphaGen = pStage.alphaGen;
    const unsigned char *constantColor = pStage.constantColor;
    UDShaderWaveForm rgbWave = pStage.rgbWave, alphaWave = pStage.alphaWave;

    //
    // rgbGen
    //
    switch ( rgbGen )
    {
        case UDShaderColorGenIdentity:
            memset( tess.colors, 0xff, tess.numVertexes * 4 );
            break;
        default:
        case UDShaderColorGenIdentityLighting:
            memset( tess.colors, identityLightByte, tess.numVertexes * 4 );
            break;
        case UDShaderColorGenLightingDiffuse:
            [self calcDiffuseColor:( byte * ) tess.colors];
            break;
        case UDShaderColorGenLightingDiffuseEntity:
            [self calcDiffuseEntityColor:( byte * ) tess.colors];
            if ( alphaGen == UDShaderAlphaGenIdentity && _entityColor[3] == 0xff )
            {
                alphaGen = UDShaderAlphaGenSkip;    //already got it in this set since it does all 4 components
            }
            break;
        case UDShaderColorGenExactVertex:
            memcpy( tess.colors, tess.vertexColors, tess.numVertexes * sizeof( tess.vertexColors[0] ) );
            break;
        case UDShaderColorGenConst:
            for ( i = 0; i < tess.numVertexes; i++ ) {
                memcpy( tess.colors[i], constantColor, 4 );
            }
            break;
        case UDShaderColorGenVertex:
            // tr.identityLight == 1
            memcpy( tess.colors, tess.vertexColors, tess.numVertexes * sizeof( tess.vertexColors[0] ) );
            break;
        case UDShaderColorGenOneMinusVertex:
            for ( i = 0; i < tess.numVertexes; i++ )
            {
                tess.colors[i][0] = 255 - tess.vertexColors[i][0];
                tess.colors[i][1] = 255 - tess.vertexColors[i][1];
                tess.colors[i][2] = 255 - tess.vertexColors[i][2];
            }
            break;
        case UDShaderColorGenFog:
            // tr.world->fogs + tess.fogNum: there is no world, nor fog
            break;
        case UDShaderColorGenWaveform:
            [self calcWaveColor:&rgbWave colors:( byte * ) tess.colors];
            break;
        case UDShaderColorGenEntity:
            // RB_CalcColorFromEntity
            for ( i = 0; i < tess.numVertexes; i++ ) {
                memcpy( tess.colors[i], _entityColor, 4 );
            }
            if ( self.isJKA && alphaGen == UDShaderAlphaGenIdentity && _entityColor[3] == 0xff )
            {
                alphaGen = UDShaderAlphaGenSkip;    //already got it in this set since it does all 4 components
            }
            break;
        case UDShaderColorGenOneMinusEntity:
            // RB_CalcColorFromOneMinusEntity
            for ( i = 0; i < tess.numVertexes; i++ ) {
                tess.colors[i][0] = 255 - _entityColor[0];
                tess.colors[i][1] = 255 - _entityColor[1];
                tess.colors[i][2] = 255 - _entityColor[2];
                tess.colors[i][3] = 255 - _entityColor[3];  // this trashes alpha, but the AGEN block fixes it
            }
            break;
        case UDShaderColorGenLightmapStyle:
            // styleColors[pStage->lightmapStyle]: white until the game sets the style
            memset( tess.colors, 0xff, tess.numVertexes * 4 );
            break;
    }

    //
    // alphaGen
    //
    switch ( alphaGen )
    {
    case UDShaderAlphaGenSkip:
        break;
    case UDShaderAlphaGenIdentity:
        if ( rgbGen != UDShaderColorGenIdentity ) {
            if ( ( rgbGen == UDShaderColorGenVertex && identityLight != 1 ) ||
                 rgbGen != UDShaderColorGenVertex ) {
                for ( i = 0; i < tess.numVertexes; i++ ) {
                    tess.colors[i][3] = 0xff;
                }
            }
        }
        break;
    case UDShaderAlphaGenConst:
        if ( rgbGen != UDShaderColorGenConst ) {
            for ( i = 0; i < tess.numVertexes; i++ ) {
                tess.colors[i][3] = constantColor[3];
            }
        }
        break;
    case UDShaderAlphaGenWaveform:
        [self calcWaveAlpha:&alphaWave colors:( byte * ) tess.colors];
        break;
    case UDShaderAlphaGenLightingSpecular:
        [self calcSpecularAlpha:( byte * ) tess.colors];
        break;
    case UDShaderAlphaGenEntity:
        // RB_CalcAlphaFromEntity
        for ( i = 0; i < tess.numVertexes; i++ ) {
            tess.colors[i][3] = _entityColor[3];
        }
        break;
    case UDShaderAlphaGenOneMinusEntity:
        // RB_CalcAlphaFromOneMinusEntity
        for ( i = 0; i < tess.numVertexes; i++ ) {
            tess.colors[i][3] = 0xff - _entityColor[3];
        }
        break;
    case UDShaderAlphaGenVertex:
        if ( rgbGen != UDShaderColorGenVertex ) {
            for ( i = 0; i < tess.numVertexes; i++ ) {
                tess.colors[i][3] = tess.vertexColors[i][3];
            }
        }
        break;
    case UDShaderAlphaGenOneMinusVertex:
        for ( i = 0; i < tess.numVertexes; i++ )
        {
            tess.colors[i][3] = 255 - tess.vertexColors[i][3];
        }
        break;
    case UDShaderAlphaGenPortal:
        {
            unsigned char alpha;

            for ( i = 0; i < tess.numVertexes; i++ )
            {
                float len;
                vec3_t v;

                VectorSubtract( tess.xyz[i], viewOrigin, v );
                len = VectorLength( v );

                len /= shader.portalRange;

                if ( len < 0 )
                {
                    alpha = 0;
                }
                else if ( len > 1 )
                {
                    alpha = 0xff;
                }
                else
                {
                    alpha = (unsigned char)( len * 0xff );
                }

                tess.colors[i][3] = alpha;
            }
        }
        break;
    case UDShaderAlphaGenNormalZFade:
        // Ridah: the entity's fireRiseDir (none set: 0 0 1), its axis the
        // world's; its shaderTime 0 (no zombie effect for bounds of 0)
        {
            float alpha, range, lowest, highest, dot;
            vec3_t worldUp = { 0, 0, 1 };
            BOOL zombieEffect = NO;
            const float *zFadeBounds = pStage.zFadeBounds;

            lowest = zFadeBounds[0];
            if ( lowest == -1000 ) {    // use entity alpha
                lowest = 0;
                zombieEffect = YES;
            }
            highest = zFadeBounds[1];
            if ( highest == -1000 ) {   // use entity alpha
                highest = 0;
                zombieEffect = YES;
            }
            range = highest - lowest;
            for ( i = 0; i < tess.numVertexes; i++ ) {
                dot = DotProduct( tess.normal[i], worldUp );

                // special handling for Zombie fade effect
                if ( zombieEffect ) {
                    alpha = (float)_entityColor[3] * ( dot + 1.0f ) / 2.0f;
                    alpha += ( 2.0f * (float)_entityColor[3] ) * ( 1.0f - ( dot + 1.0f ) / 2.0f );
                    if ( alpha > 255.0f ) {
                        alpha = 255.0f;
                    } else if ( alpha < 0.0f ) {
                        alpha = 0.0f;
                    }
                    tess.colors[i][3] = (byte)( alpha );
                    continue;
                }

                if ( dot < highest ) {
                    if ( dot > lowest ) {
                        if ( dot < lowest + range / 2 ) {
                            alpha = ( (float)constantColor[3] * ( ( dot - lowest ) / ( range / 2 ) ) );
                        } else {
                            alpha = ( (float)constantColor[3] * ( 1.0f - ( ( dot - lowest - range / 2 ) / ( range / 2 ) ) ) );
                        }
                        if ( alpha > 255.0f ) {
                            alpha = 255.0f;
                        } else if ( alpha < 0.0f ) {
                            alpha = 0.0f;
                        }

                        // finally, scale according to the entity's alpha
                        alpha *= (float)_entityColor[3] / 255.0f;

                        tess.colors[i][3] = (byte)( alpha );
                    } else {
                        tess.colors[i][3] = 0;
                    }
                } else {
                    tess.colors[i][3] = 0;
                }
            }
        }
        break;
    case UDShaderAlphaGenBlend:
        // tess.vertexAlphas: only RMG terrain's surfaces set them
        if ( rgbGen != UDShaderColorGenVertex )
        {
            for ( i = 0; i < tess.numVertexes; i++ )
            {
                tess.colors[i][3] = 0;
            }
        }
        break;
    default:
        // (OpenJK's alphaGen dot and oneMinusDot: nothing)
        break;
    }

    // fog adjustment for colors to fade out as fog increases: no fog
}

#pragma mark - Texture coordinates

/// RB_CalcTransformTexCoords
static void RB_CalcTransformTexCoords( const float matrix[2][2], const float translate[2], float *st, int numVertexes ) {
    int i;

    for ( i = 0; i < numVertexes; i++, st += 2 )
    {
        float s = st[0];
        float t = st[1];

        st[0] = s * matrix[0][0] + t * matrix[1][0] + translate[0];
        st[1] = s * matrix[0][1] + t * matrix[1][1] + translate[1];
    }
}

/// RB_CalcStretchTexCoords
- (void)calcStretchTexCoords:(const UDShaderWaveForm *)wf st:(float *)st {
    float p;
    float matrix[2][2], translate[2];

    p = 1.0f / [self evalWaveForm:wf];

    matrix[0][0] = p;
    matrix[1][0] = 0;
    translate[0] = 0.5f - 0.5f * p;

    matrix[0][1] = 0;
    matrix[1][1] = p;
    translate[1] = 0.5f - 0.5f * p;

    RB_CalcTransformTexCoords( matrix, translate, st, tess.numVertexes );
}

/// RB_CalcEnvironmentTexCoords
- (void)calcEnvironmentTexCoords:(float *)st {
    int         i;
    float       *v, *normal;
    vec3_t      viewer, reflected;
    float       d;

    v = tess.xyz[0];
    normal = tess.normal[0];

    for (i = 0 ; i < tess.numVertexes ; i++, v += 4, normal += 4, st += 2 )
    {
        VectorSubtract (viewOrigin, v, viewer);
        VectorNormalizeFast (viewer);

        d = DotProduct (normal, viewer);

        reflected[0] = normal[0]*2*d - viewer[0];
        reflected[1] = normal[1]*2*d - viewer[1];
        reflected[2] = normal[2]*2*d - viewer[2];

        st[0] = 0.5f + reflected[1] * 0.5f;
        st[1] = 0.5f - reflected[2] * 0.5f;
    }
}

/// RB_CalcFireRiseEnvTexCoords (RTCW's): the entity's fireRiseDir 0 0 1
- (void)calcFireRiseEnvTexCoords:(float *)st {
    int         i;
    float       *v, *normal;
    vec3_t      viewer = { 0, 0, -1 }, reflected;
    float       d;

    v = tess.xyz[0];
    normal = tess.normal[0];

    for ( i = 0 ; i < tess.numVertexes ; i++, v += 4, normal += 4, st += 2 )
    {
        VectorNormalizeFast( viewer );

        d = DotProduct( normal, viewer );

        reflected[0] = normal[0] * 2 * d - viewer[0];
        reflected[1] = normal[1] * 2 * d - viewer[1];
        reflected[2] = normal[2] * 2 * d - viewer[2];

        st[0] = 0.5f + reflected[1] * 0.5f;
        st[1] = 0.5f - reflected[2] * 0.5f;
    }
}

/// RB_CalcTurbulentTexCoords
- (void)calcTurbulentTexCoords:(const UDShaderWaveForm *)wf st:(float *)st {
    int i;
    double now;

    now = ( wf->phase + tess.shaderTime * wf->frequency );
    if ( self.isJKA ) now = (float)now;

    for ( i = 0; i < tess.numVertexes; i++, st += 2 )
    {
        float s = st[0];
        float t = st[1];
        double a = ( ( tess.xyz[i][0] + tess.xyz[i][2] ) * 1.0/128 * 0.125 + now ) * FUNCTABLE_SIZE;
        double b = ( tess.xyz[i][1] * 1.0/128 * 0.125 + now ) * FUNCTABLE_SIZE;
        int64_t ia = self.isJKA ? (int64_t)(int)a : (int64_t)a;
        int64_t ib = self.isJKA ? (int64_t)(int)b : (int64_t)b;

        st[0] = s + sinTable[ ia & ( FUNCTABLE_MASK ) ] * wf->amplitude;
        st[1] = t + sinTable[ ib & ( FUNCTABLE_MASK ) ] * wf->amplitude;
    }
}

/// RB_CalcScaleTexCoords
- (void)calcScaleTexCoords:(const float *)scale st:(float *)st {
    int i;

    for ( i = 0; i < tess.numVertexes; i++, st += 2 )
    {
        st[0] *= scale[0];
        st[1] *= scale[1];
    }
}

/// RB_CalcScrollTexCoords
- (void)calcScrollTexCoords:(const float *)scrollSpeed st:(float *)st {
    int i;
    double timeScale = tess.shaderTime;
    double adjustedScrollS, adjustedScrollT;

    adjustedScrollS = scrollSpeed[0] * timeScale;
    adjustedScrollT = scrollSpeed[1] * timeScale;

    // clamp so coordinates don't continuously get larger, causing problems
    // with hardware limits
    adjustedScrollS = adjustedScrollS - floor( adjustedScrollS );
    adjustedScrollT = adjustedScrollT - floor( adjustedScrollT );

    for ( i = 0; i < tess.numVertexes; i++, st += 2 )
    {
        st[0] += adjustedScrollS;
        st[1] += adjustedScrollT;
    }
}

/// RB_CalcRotateTexCoords
- (void)calcRotateTexCoords:(float)degsPerSecond st:(float *)st {
    double timeScale = tess.shaderTime;
    double degs;
    int64_t index;
    float sinValue, cosValue;
    float matrix[2][2], translate[2];

    degs = -degsPerSecond * timeScale;
    index = self.isJKA ? (int64_t)(int)( (float)degs * ( FUNCTABLE_SIZE / 360.0f ) ) : (int64_t)( degs * ( FUNCTABLE_SIZE / 360.0f ) );

    sinValue = sinTable[ index & FUNCTABLE_MASK ];
    cosValue = sinTable[ ( index + FUNCTABLE_SIZE / 4 ) & FUNCTABLE_MASK ];

    matrix[0][0] = cosValue;
    matrix[1][0] = -sinValue;
    translate[0] = 0.5f - 0.5f * cosValue + 0.5f * sinValue;

    matrix[0][1] = sinValue;
    matrix[1][1] = cosValue;
    translate[1] = 0.5f - 0.5f * sinValue - 0.5f * cosValue;

    RB_CalcTransformTexCoords( matrix, translate, st, tess.numVertexes );
}

/// RB_CalcSwapTexCoords (RTCW's)
- (void)calcSwapTexCoords:(float *)st {
    int i;

    for ( i = 0; i < tess.numVertexes; i++, st += 2 )
    {
        float s = st[0];
        float t = st[1];

        st[0] = t;
        st[1] = 1.0f - s;    // err, flaming effect needs this
    }
}

/*
===============
ComputeTexCoords
===============
*/
- (void)computeTexCoords:(UDShaderStageInfo *)pStage {
    int     i;
    int     tm;
    float   *st = ( float * ) tess.texcoords;
    const float *tcGenVectors = pStage.tcGenVectors;

    //
    // generate the texture coordinates
    //
    switch ( pStage.tcGen )
    {
    case UDShaderTexCoordGenIdentity:
        memset( tess.texcoords, 0, sizeof( float ) * 2 * tess.numVertexes );
        break;
    case UDShaderTexCoordGenTexture:
        for ( i = 0 ; i < tess.numVertexes ; i++ ) {
            tess.texcoords[i][0] = tess.texCoords[i][0][0];
            tess.texcoords[i][1] = tess.texCoords[i][0][1];
        }
        break;
    case UDShaderTexCoordGenLightmap:
    case UDShaderTexCoordGenLightmap1:
    case UDShaderTexCoordGenLightmap2:
    case UDShaderTexCoordGenLightmap3:
        // a sprite's lightmap coordinates are its texture's
        for ( i = 0 ; i < tess.numVertexes ; i++ ) {
            tess.texcoords[i][0] = tess.texCoords[i][1][0];
            tess.texcoords[i][1] = tess.texCoords[i][1][1];
        }
        break;
    case UDShaderTexCoordGenVector:
        for ( i = 0 ; i < tess.numVertexes ; i++ ) {
            tess.texcoords[i][0] = DotProduct( tess.xyz[i], &tcGenVectors[0] );
            tess.texcoords[i][1] = DotProduct( tess.xyz[i], &tcGenVectors[3] );
        }
        break;
    case UDShaderTexCoordGenFog:
        // RB_CalcFogTexCoords: tr.world->fogs + tess.fogNum, and there is none
        memset( tess.texcoords, 0, sizeof( float ) * 2 * tess.numVertexes );
        break;
    case UDShaderTexCoordGenEnvironmentMapped:
        [self calcEnvironmentTexCoords:st];
        break;
    case UDShaderTexCoordGenFireRiseEnvMapped:
        [self calcFireRiseEnvTexCoords:st];
        break;
    case UDShaderTexCoordGenBad:
        return;
    }

    //
    // alter texture coordinates
    //
    const UDShaderTexMod *texMods = pStage.texMods;
    for ( tm = 0; tm < pStage.numTexMods ; tm++ ) {
        const UDShaderTexMod *texMod = &texMods[tm];
        switch ( texMod->type )
        {
        case UDShaderTexModNone:
            tm = UD_SHADER_MAX_TEXMODS;        // break out of for loop
            break;

        case UDShaderTexModSwap:
            [self calcSwapTexCoords:st];
            break;

        case UDShaderTexModTurbulent:
            [self calcTurbulentTexCoords:&texMod->wave st:st];
            break;

        case UDShaderTexModEntityTranslate:
            {
                // the entity's shaderTexCoord: none
                static const float none[2] = { 0, 0 };
                [self calcScrollTexCoords:none st:st];
            }
            break;

        case UDShaderTexModScroll:
            [self calcScrollTexCoords:texMod->scroll st:st];
            break;

        case UDShaderTexModScale:
            [self calcScaleTexCoords:texMod->scale st:st];
            break;

        case UDShaderTexModStretch:
            [self calcStretchTexCoords:&texMod->wave st:st];
            break;

        case UDShaderTexModTransform:
            RB_CalcTransformTexCoords( texMod->matrix, texMod->translate, st, tess.numVertexes );
            break;

        case UDShaderTexModRotate:
            [self calcRotateTexCoords:texMod->rotateSpeed st:st];
            break;

        default:
            [self dropWithError:[NSString stringWithFormat:@"ERROR: unknown texmod '%d' in shader '%@'", texMod->type, shader.name]];
            break;
        }
    }
}

#pragma mark - Images

/// R_BindAnimatedImage: the image the stage draws at the shader's time.
- (nullable UDImage *)animatedImageOf:(UDShaderStageInfo *)stage {
    NSArray<NSString *> *names = stage.imageNames;
    if ( names.count == 0 ) return nil;
    // a video's frames are uploaded into its scratch image: none here
    if ( stage.isVideoMap || names.count <= 1 ) {
        return [self imageNamed:names[0]];
    }

    // it is necessary to do this messy calc to make sure animations line up
    // exactly with waveforms of the same frequency
    double x = tess.shaderTime * stage.imageAnimationSpeed * FUNCTABLE_SIZE;
    int64_t index = self.isJKA ? (int64_t)(int)x : (int64_t)x;
    index >>= FUNCTABLE_SIZE2;

    if ( index < 0 ) {
        index = 0;  // may happen with shader time offsets
    }

    int64_t count = (int64_t)names.count;
    if ( self.isJKA && stage.oneShotAnimMap ) {
        if ( index >= count ) {
            // stick on last frame
            index = count - 1;
        }
    } else {
        index %= count;
    }

    return [self imageNamed:names[(NSUInteger)index]];
}

#pragma mark - The stages

/// GL_State's blend for idTech 3's stateBits, as Doom 3's drawStateBits
/// name it (UDTriangleCommand's): no blend bits, no blend.
static int UDDrawStateBits( UDShaderStateBits stateBits ) {
    unsigned src = stateBits & UDShaderGLSSrcBlendBits, dst = stateBits & UDShaderGLSDstBlendBits;
    if ( src == 0 && dst == 0 ) return 0;                       // GLS_SRCBLEND_ONE | GLS_DSTBLEND_ZERO
    int bits = 0;
    switch ( src ) {
        case UDShaderGLSSrcBlendZero: bits |= 0x1; break;       // Doom 3's GLS_SRCBLEND_ZERO
        case UDShaderGLSSrcBlendOne:  bits |= 0x0; break;       // … GLS_SRCBLEND_ONE
        default: bits |= (int)src; break;                       // the others are numbered alike
    }
    switch ( dst ) {
        case UDShaderGLSDstBlendZero: bits |= 0x00; break;      // Doom 3's GLS_DSTBLEND_ZERO
        default: bits |= (int)dst; break;
    }
    return bits;
}

/// … and its alpha test.
static int UDAlphaTestOf( UDShaderStateBits stateBits ) {
    switch ( stateBits & UDShaderGLSAtestBits ) {
        case UDShaderGLSAtestGT0:   return UDAlphaTestGreater0;
        case UDShaderGLSAtestLT80:  return UDAlphaTestLess128;
        case UDShaderGLSAtestGE80:  return UDAlphaTestGreaterEqual128;
        case UDShaderGLSAtestGEC0:  return UDAlphaTestGreaterEqual192;
        default:                    return UDAlphaTestNone;
    }
}

/// The square, RB_AddQuadStampExt's quads.
- (void)beginSurface {
    tess.numVertexes = 0;
    tess.numIndexes = 0;
    static const byte white[4] = { 255, 255, 255, 255 };
    const float cell = 2 * SQUARE_HALF / GRID;
    for ( int row = 0; row < GRID; row++ ) {
        for ( int column = 0; column < GRID; column++ ) {
            // the cell's center (s grows to the view's right, +Y; t down);
            // left and up as the view's, half a cell long
            vec3_t origin = { 0, -SQUARE_HALF + ( column + 0.5f ) * cell, SQUARE_HALF - ( row + 0.5f ) * cell };
            vec3_t left, up;
            VectorScale( viewAxis[1], cell / 2, left );
            VectorScale( viewAxis[2], cell / 2, up );
            [self addQuadStamp:origin left:left up:up color:white
                            s1:(float)column / GRID t1:(float)row / GRID s2:(float)( column + 1 ) / GRID t2:(float)( row + 1 ) / GRID];
        }
    }
}

/// A vertex projected into the picture: its depth before the view, its
/// place, its s t and color over the depth.
- (BOOL)project:(int)index into:(UDScreenVert *)out {
    if ( list2D ) {
        // qglOrtho( 0, width, height, 0, 0, 1 ): the vertex where it is
        out->x = tess.xyz[index][0];
        out->y = tess.xyz[index][1];
        out->invW = 1;
        out->s = tess.texcoords[index][0];
        out->t = tess.texcoords[index][1];
        out->r = tess.colors[index][0] / 255.0f;
        out->g = tess.colors[index][1] / 255.0f;
        out->b = tess.colors[index][2] / 255.0f;
        out->a = tess.colors[index][3] / 255.0f;
        return YES;
    }
    vec3_t d;
    VectorSubtract( tess.xyz[index], viewOrigin, d );
    float depth = DotProduct( d, viewAxis[0] );
    if ( depth < 1 ) return NO;                     // behind the near plane
    float right = -DotProduct( d, viewAxis[1] ), up = DotProduct( d, viewAxis[2] );
    float invW = 1.0f / depth;
    if ( inScene ) {
        // the refdef's frustum over its picture
        float halfW = sceneRefdef.width / 2.0f, halfH = sceneRefdef.height / 2.0f;
        out->x = halfW + right * invW / sceneTanX * halfW;
        out->y = halfH - up * invW / sceneTanY * halfH;
    } else {
        float half = self.size / 2.0f;              // fov 90: tan 45 is 1
        out->x = half + right * invW * half;
        out->y = half - up * invW * half;
    }
    out->invW = invW;
    out->s = tess.texcoords[index][0] * invW;
    out->t = tess.texcoords[index][1] * invW;
    out->r = tess.colors[index][0] / 255.0f * invW;
    out->g = tess.colors[index][1] / 255.0f * invW;
    out->b = tess.colors[index][2] / 255.0f * invW;
    out->a = tess.colors[index][3] / 255.0f * invW;
    return YES;
}

/// R_DrawElements: the stage's triangles.
- (void)drawElementsWithImage:(UDImage *)image clamps:(BOOL)clamps stateBits:(UDShaderStateBits)stateBits into:(UDTriangleList *)list {
    for ( int i = 0; i + 2 < tess.numIndexes; i += 3 ) {
        UDTriangleCommand command;
        memset( &command, 0, sizeof( command ) );
        BOOL visible = YES;
        for ( int k = 0; k < 3; k++ ) {
            visible = visible && [self project:tess.indexes[i + k] into:&command.v[k]];
        }
        if ( !visible ) continue;
        command.texels = image.pixels.bytes;
        command.texWidth = image.width;
        command.texHeight = image.height;
        command.repeat = clamps ? 1 : 0;
        command.constant[0] = command.constant[1] = command.constant[2] = command.constant[3] = 1;
        command.drawStateBits = UDDrawStateBits( stateBits );
        command.alphaTest = UDAlphaTestOf( stateBits );
        [list addTriangle:&command image:image];
    }
}

- (UDTriangleList *)trianglesOfShader:(UDShaderParser *)aShader time:(double)time {
    UDTriangleList *list = [[UDTriangleList alloc] init];
    shader = aShader;
    failed = NO;
    self.problem = nil;
    floatTime = time;

    // RB_BeginSurface
    tess.shaderTime = floatTime;
    if ( shader.clampTime && tess.shaderTime >= shader.clampTime ) {
        tess.shaderTime = shader.clampTime;
    }
    [self setupEntityLighting];
    [self beginSurface];
    [self endSurfaceInto:list];
    shader = nil;
    if ( failed ) return [[UDTriangleList alloc] init];
    return list;
}

/// RB_EndSurface: the surface drawn with its shader into @a list.
- (void)endSurfaceInto:(UDTriangleList *)list {
    if ( shader.defaulted ) {
        // tr.defaultShader (CreateInternalShaders): *default, identity
        // lighting, no blend, no deforms
        UDImage *image = [self imageNamed:@"*default"];
        for ( int i = 0; i < tess.numVertexes; i++ ) {
            memset( tess.colors[i], 255, 4 );
            tess.texcoords[i][0] = tess.texCoords[i][0][0];
            tess.texcoords[i][1] = tess.texCoords[i][0][1];
        }
        [self drawElementsWithImage:image clamps:NO stateBits:UDShaderGLSDepthMaskTrue into:list];
        return;
    }

    // RB_StageIteratorGeneric
    [self deformTessGeometry];

    // RB_IterateStagesGeneric
    for ( UDShaderStageInfo *pStage in shader.stages ) {
        if ( failed ) break;
        if ( !pStage.active ) {
            break;
        }
        if ( self.isJKA && pStage.surfaceSprite != NULL && pStage.surfaceSprite->surfaceSpriteType ) {
            // We check for surfacesprites AFTER drawing everything else
            continue;
        }

        [self computeColors:pStage];
        [self computeTexCoords:pStage];

        UDImage *image = [self animatedImageOf:pStage];
        if ( image == nil || failed ) continue;
        [self drawElementsWithImage:image clamps:( pStage.imageFlags & UDShaderImageFlagClampToEdge ) != 0
                          stateBits:pStage.stateBits into:list];
    }
}

#pragma mark - A scene (tr_scene.cpp, tr_main.cpp, tr_backend.cpp, tr_surface.cpp)

/// A poly of the scene (srfPoly_t): its shader's index in sceneShaders, its
/// vertices' in sceneVerts.
typedef struct {
    int shader;
    int firstVert;
    int numVerts;
} UDScenePoly;

/// A drawSurf_t: what R_DecomposeSort reads off its sort key, and the
/// surface (an entity's, or a poly's).
typedef struct {
    float sort;                 // shader->sort
    int shaderOrder;            // its place among shaders of that sort
    int entityNum;              // REFENTITYNUM_WORLD (INT_MAX) for a poly
    int index;                  // the order it was added in
    int shader;                 // sceneShaders' index
    int poly;                   // scenePolys' index, or -1 for the entity's
} UDSceneDrawSurf;

/// R_SortDrawSurfs: the sort key's order (shader, entity), then the order
/// added (the radix sort keeps it).
static int UDCompareDrawSurfs( const void *a, const void *b ) {
    const UDSceneDrawSurf *x = a, *y = b;
    if ( x->sort != y->sort ) return x->sort < y->sort ? -1 : 1;
    if ( x->shaderOrder != y->shaderOrder ) return x->shaderOrder < y->shaderOrder ? -1 : 1;
    if ( x->entityNum != y->entityNum ) return x->entityNum < y->entityNum ? -1 : 1;
    if ( x->index != y->index ) return x->index < y->index ? -1 : 1;
    return 0;
}

- (void)clearScene {
    self.sceneEntities.length = 0;
    self.scenePolys.length = 0;
    self.sceneVerts.length = 0;
    [self.sceneShaders removeAllObjects];
}

/// The shader's index in the scene's (kept while it is), and its place in
/// tr.sortedShaders (R_FindShader's SortNewShader: after those of its sort).
- (int)sceneShaderIndexOf:(nullable UDShaderParser *)aShader {
    UDShaderParser *drawn = aShader;
    if ( drawn == nil ) {
        if ( self.defaultShader == nil ) {
            self.defaultShader = [[UDShaderParser alloc] initWithText:nil name:@"" lightmapIndex:UDShaderLightmapNone
                                                          mipRawImage:YES game:self.game fileSystem:self.fileSystem];
        }
        drawn = self.defaultShader;
    }
    if ( [self.shaderOrder objectForKey:drawn] == nil ) {
        [self.shaderOrder setObject:@(self.shaderOrder.count) forKey:drawn];
    }
    [self.sceneShaders addObject:drawn];
    return (int)self.sceneShaders.count - 1;
}

/// An entity of the scene and its shader's index.
typedef struct {
    UDRefEntity e;
    int shader;
} UDSceneEntity;

- (void)addRefEntityToScene:(const UDRefEntity *)entity {
    UDSceneEntity added;
    added.e = *entity;
    added.shader = [self sceneShaderIndexOf:entity->customShader];
    added.e.customShader = nil;
    [self.sceneEntities appendBytes:&added length:sizeof( added )];
}

- (void)addPolyToScene:(UDShaderParser *)aShader verts:(const UDPolyVert *)verts count:(int)count {
    if ( count < 3 ) return;
    UDScenePoly poly;
    poly.shader = [self sceneShaderIndexOf:aShader];
    poly.firstVert = (int)( self.sceneVerts.length / sizeof( UDPolyVert ) );
    poly.numVerts = count;
    [self.sceneVerts appendBytes:verts length:sizeof( UDPolyVert ) * (NSUInteger)count];
    [self.scenePolys appendBytes:&poly length:sizeof( poly )];
}

/// RB_BeginSurface( shader, 0 ) in the scene.
- (void)beginSceneSurface:(UDShaderParser *)aShader {
    shader = aShader;
    tess.numVertexes = 0;
    tess.numIndexes = 0;
    tess.shaderTime = floatTime;
    if ( shader.clampTime && tess.shaderTime >= shader.clampTime ) {
        tess.shaderTime = shader.clampTime;
    }
}

/// RB_EndSurface in the scene: the surface drawn, if it has anything.
- (void)endSceneSurface {
    if ( tess.numIndexes && shader != nil && !failed ) {
        [self setupEntityLighting];
        [self endSurfaceInto:sceneList];
    }
    tess.numVertexes = 0;
    tess.numIndexes = 0;
}

/// RB_CHECKOVERFLOW: the surface drawn and begun again when @a verts and
/// @a indexes more would not fit.
- (void)checkOverflowVerts:(int)verts indexes:(int)indexes {
    if ( tess.numVertexes + verts < MAX_VERTEXES && tess.numIndexes + indexes < MAX_INDEXES ) return;
    UDShaderParser *current = shader;
    [self endSceneSurface];
    [self beginSceneSurface:current];
}

/// The vertex color of the current entity, for the generated surfaces.
- (void)setVertexColorOf:(int)index {
    memcpy( tess.vertexColors[index], currentEntity->shaderRGBA, 4 );
    memset( tess.normal[index], 0, sizeof( tess.normal[0] ) );
}

/// RB_SurfaceSprite
- (void)surfaceSprite {
    vec3_t left, up;
    float radius;

    // calculate the xyz locations for the four corners
    radius = currentEntity->radius;
    if ( currentEntity->rotation == 0 ) {
        VectorScale( viewAxis[1], radius, left );
        VectorScale( viewAxis[2], radius, up );
    } else {
        float s, c;
        float ang;

        ang = UDQ_PI * currentEntity->rotation / 180;
        s = sinf( ang );
        c = cosf( ang );

        VectorScale( viewAxis[1], c * radius, left );
        VectorMA( left, -s * radius, viewAxis[2], left );

        VectorScale( viewAxis[2], c * radius, up );
        VectorMA( up, s * radius, viewAxis[1], up );
    }

    [self checkOverflowVerts:4 indexes:6];
    [self addQuadStamp:currentEntity->origin left:left up:up color:currentEntity->shaderRGBA s1:0 t1:0 s2:1 t2:1];
}

/// RB_SurfaceOrientedQuad
- (void)surfaceOrientedQuad {
    vec3_t left, up;
    float radius;

    // calculate the xyz locations for the four corners
    radius = currentEntity->radius;
    VectorCopy( currentEntity->axis[1], left );
    VectorCopy( currentEntity->axis[2], up );

    if ( currentEntity->rotation == 0 ) {
        VectorScale( left, radius, left );
        VectorScale( up, radius, up );
    } else {
        vec3_t tempLeft, tempUp;
        float s, c;
        float ang;

        ang = UDQ_PI * currentEntity->rotation / 180;
        s = sinf( ang );
        c = cosf( ang );

        // Use a temp so we don't trash the values we'll need later
        VectorScale( left, c * radius, tempLeft );
        VectorMA( tempLeft, -s * radius, up, tempLeft );

        VectorScale( up, c * radius, tempUp );
        VectorMA( tempUp, s * radius, left, up ); // no need to use the temp anymore, so copy into the dest vector ( up )

        // This was copied for safekeeping, we're done, so we can move it back to left
        VectorCopy( tempLeft, left );
    }

    [self checkOverflowVerts:4 indexes:6];
    [self addQuadStamp:currentEntity->origin left:left up:up color:currentEntity->shaderRGBA s1:0 t1:0 s2:1 t2:1];
}

/// A vertex of a generated line: its place, its s and t, the entity's color.
- (void)addLineVertex:(const vec3_t)origin scale:(float)scale along:(const vec3_t)up s:(float)s t:(float)t {
    int n = tess.numVertexes;
    VectorMA( origin, scale, up, tess.xyz[n] );
    tess.texCoords[n][0][0] = tess.texCoords[n][1][0] = s;
    tess.texCoords[n][0][1] = tess.texCoords[n][1][1] = t;
    [self setVertexColorOf:n];
    tess.numVertexes++;
}

/// The two triangles of a generated line's four vertices from @a vbase.
- (void)addLineIndexes:(int)vbase {
    tess.indexes[tess.numIndexes++] = vbase;
    tess.indexes[tess.numIndexes++] = vbase + 1;
    tess.indexes[tess.numIndexes++] = vbase + 2;

    tess.indexes[tess.numIndexes++] = vbase + 2;
    tess.indexes[tess.numIndexes++] = vbase + 1;
    tess.indexes[tess.numIndexes++] = vbase + 3;
}

/// DoLine
- (void)doLine:(const vec3_t)start end:(const vec3_t)end up:(const vec3_t)up spanWidth:(float)spanWidth {
    float spanWidth2;
    int vbase;

    [self checkOverflowVerts:4 indexes:6];

    vbase = tess.numVertexes;

    spanWidth2 = -spanWidth;

    [self addLineVertex:start scale:spanWidth along:up s:0 t:0];
    [self addLineVertex:start scale:spanWidth2 along:up s:1 t:0];
    [self addLineVertex:end scale:spanWidth along:up s:0 t:1];
    [self addLineVertex:end scale:spanWidth2 along:up s:1 t:1];
    [self addLineIndexes:vbase];
}

/// DoLine2
- (void)doLine2:(const vec3_t)start end:(const vec3_t)end up:(const vec3_t)up spanWidth:(float)spanWidth spanWidth2:(float)spanWidth2 {
    int vbase;

    [self checkOverflowVerts:4 indexes:6];

    vbase = tess.numVertexes;

    [self addLineVertex:start scale:spanWidth along:up s:0 t:0];
    [self addLineVertex:start scale:-spanWidth along:up s:1 t:0];
    [self addLineVertex:end scale:spanWidth2 along:up s:0 t:1];
    [self addLineVertex:end scale:-spanWidth2 along:up s:1 t:1];
    [self addLineIndexes:vbase];
}

/// RB_SurfaceLine
- (void)surfaceLine {
    vec3_t right;
    vec3_t start, end;
    vec3_t v1, v2;

    VectorCopy( currentEntity->oldorigin, end );
    VectorCopy( currentEntity->origin, start );

    // compute side vector
    VectorSubtract( start, viewOrigin, v1 );
    VectorSubtract( end, viewOrigin, v2 );
    CrossProduct( v1, v2, right );
    VectorNormalize( right );

    [self doLine:start end:end up:right spanWidth:currentEntity->radius];
}

#define NUM_CYLINDER_SEGMENTS 32

/// RB_SurfaceCylinder: e->origin holds the bottom point, e->oldorigin the
/// top, e->radius its radius (e->rotation the other end's).
- (void)surfaceCylinder {
    vec3_t lower_points[NUM_CYLINDER_SEGMENTS], upper_points[NUM_CYLINDER_SEGMENTS];
    vec3_t vr, vu, midpoint, v1;
    float detail, length;
    int i;
    int segments;
    int nextSegment;
    const UDRefEntity *e = currentEntity;

    //Work out the detail level of this cylinder
    VectorAdd( e->origin, e->oldorigin, midpoint );
    VectorScale( midpoint, 0.5f, midpoint );      // Average start and end

    VectorSubtract( midpoint, viewOrigin, midpoint );
    length = VectorNormalize( midpoint );

    // this doesn't need to be perfect....just a rough compensation for zoom level is enough
    length *= ( sceneRefdef.fovX / 90.0f );

    detail = 1 - ( (float)length / 1024 );
    segments = (int)( NUM_CYLINDER_SEGMENTS * detail );

    // 3 is the absolute minimum, but the pop between 3-8 is too noticeable
    if ( segments < 8 ) {
        segments = 8;
    }

    if ( segments > NUM_CYLINDER_SEGMENTS ) {
        segments = NUM_CYLINDER_SEGMENTS;
    }

    //Get the direction vector
    UDQMakeNormalVectors( e->axis[0], vr, vu );

    VectorScale( vu, e->radius, v1 );     // size1
    VectorScale( vu, e->rotation, vu );   // size2

    // Calculate the step around the cylinder
    detail = 360.0f / (float)segments;

    for ( i = 0; i < segments; i++ ) {
        //Upper ring
        UDQRotatePointAroundVector( upper_points[i], e->axis[0], vu, detail * i );
        VectorAdd( upper_points[i], e->origin, upper_points[i] );

        //Lower ring
        UDQRotatePointAroundVector( lower_points[i], e->axis[0], v1, detail * i );
        VectorAdd( lower_points[i], e->oldorigin, lower_points[i] );
    }

    // Calculate the texture coords so the texture can wrap around the whole cylinder
    detail = 1.0f / (float)segments;

    for ( i = 0; i < segments; i++ ) {
        if ( i + 1 < segments )
            nextSegment = i + 1;
        else
            nextSegment = 0;

        // DoCylinderPart
        [self checkOverflowVerts:4 indexes:6];
        int vbase = tess.numVertexes;
        const float *points[4] = { upper_points[i], lower_points[i], lower_points[nextSegment], upper_points[nextSegment] };
        const float st[4][2] = { { detail * i, 1.0f }, { detail * i, 0.0f }, { detail * ( i + 1 ), 0.0f }, { detail * ( i + 1 ), 1.0f } };
        for ( int k = 0; k < 4; k++ ) {
            int n = tess.numVertexes;
            VectorCopy( points[k], tess.xyz[n] );
            tess.texCoords[n][0][0] = tess.texCoords[n][1][0] = st[k][0];
            tess.texCoords[n][0][1] = tess.texCoords[n][1][1] = st[k][1];
            [self setVertexColorOf:n];
            tess.numVertexes++;
        }
        tess.indexes[tess.numIndexes++] = vbase;
        tess.indexes[tess.numIndexes++] = vbase + 1;
        tess.indexes[tess.numIndexes++] = vbase + 2;

        tess.indexes[tess.numIndexes++] = vbase + 2;
        tess.indexes[tess.numIndexes++] = vbase + 3;
        tess.indexes[tess.numIndexes++] = vbase;
    }
}

#define LIGHTNING_RECURSION_LEVEL 1 // was 2

/// The lightning's state while a bolt is made: CreateShape's shape, the
/// forks left (multiplayer's f_count is never set: it forks no more), the
/// entity's seed (Q_crandom( &e->frame )).
typedef struct {
    vec3_t sh1, sh2;
    float f_count;
    int seed;
} UDLightning;

/// CreateShape: up front, a random "shape", applied to each segment.
static void UDCreateShape( UDLightning *l, unsigned int *holdrand ) {
    float r[6];
    for ( int k = 0; k < 6; k++ ) {
        // Q_flrand( -1.0f, 1.0f )
        *holdrand = ( *holdrand * 214013u ) + 2531011u;
        r[k] = ( ( (float)( *holdrand >> 17 ) * 2.0f ) / 32768.0f ) - 1.0f;
    }
    UDQVectorSet( l->sh1, 0.66f + r[0] * 0.1f,    // fwd
                 0.07f + r[1] * 0.025f,
                 0.07f + r[2] * 0.025f );

    // it seems to look best to have a point on one side of the ideal line, then the other point on the other side.
    UDQVectorSet( l->sh2, 0.33f + r[3] * 0.1f,    // fwd
                 -l->sh1[1] + r[4] * 0.02f,      // forcing point to be on the opposite side of the line -- right
                 -l->sh1[2] + r[5] * 0.02f );    // up
}

/// ApplyShape
- (void)applyShape:(UDLightning *)l start:(const vec3_t)start end:(const vec3_t)end right:(const vec3_t)right
           sradius:(float)sradius eradius:(float)eradius count:(int)count random:(unsigned int *)holdrand {
    vec3_t point1, point2, fwd;
    vec3_t rt, up;
    float perc, dis;

    if ( count < 1 ) {
        // done recursing
        [self doLine2:start end:end up:right spanWidth:sradius spanWidth2:eradius];
        return;
    }

    UDCreateShape( l, holdrand );

    VectorSubtract( end, start, fwd );
    dis = VectorNormalize( fwd ) * 0.7f;
    UDQMakeNormalVectors( fwd, rt, up );

    perc = l->sh1[0];

    VectorScale( start, perc, point1 );
    VectorMA( point1, 1.0f - perc, end, point1 );
    VectorMA( point1, dis * l->sh1[1], rt, point1 );
    VectorMA( point1, dis * l->sh1[2], up, point1 );

    // do a quick and dirty interpolation of the radius at that point
    float rads1, rads2;

    rads1 = sradius * 0.666f + eradius * 0.333f;
    rads2 = sradius * 0.333f + eradius * 0.666f;

    // recursion
    [self applyShape:l start:start end:point1 right:right sradius:sradius eradius:rads1 count:count - 1 random:holdrand];

    perc = l->sh2[0];

    VectorScale( start, perc, point2 );
    VectorMA( point2, 1.0f - perc, end, point2 );
    VectorMA( point2, dis * l->sh2[1], rt, point2 );
    VectorMA( point2, dis * l->sh2[2], up, point2 );

    // recursion
    [self applyShape:l start:point2 end:point1 right:right sradius:rads1 eradius:rads2 count:count - 1 random:holdrand];
    [self applyShape:l start:point2 end:end right:right sradius:rads2 eradius:eradius count:count - 1 random:holdrand];
}

/// DoBoltSeg
- (void)doBoltSeg:(UDLightning *)l start:(const vec3_t)start end:(const vec3_t)end right:(const vec3_t)right
           radius:(float)radius random:(unsigned int *)holdrand {
    const UDRefEntity *e = currentEntity;
    vec3_t fwd, old;
    vec3_t cur, off = { 10, 10, 10 };
    vec3_t rt, up;
    vec3_t temp;
    int i;
    float dis, oldPerc = 0.0f, perc, oldRadius, newRadius;

    VectorSubtract( end, start, fwd );
    dis = VectorNormalize( fwd );

    UDQMakeNormalVectors( fwd, rt, up );

    VectorCopy( start, old );

    oldRadius = newRadius = radius;

    for ( i = 20; i <= dis; i += 20 ) {
        // because of our large step size, we may not actually draw to the end.  In this case, fudge our percent so that we are basically complete
        if ( i + 20 > dis ) {
            perc = 1.0f;
        } else {
            // percentage of the amount of line completed
            perc = (float)i / dis;
        }

        // create our level of deviation for this point
        VectorScale( fwd, UDQCRandom( &l->seed ) * 3.0f, temp );                // move less in fwd direction, chaos also does not affect this
        VectorMA( temp, UDQCRandom( &l->seed ) * 7.0f * e->axis[0][0], rt, temp );  // move more in direction perpendicular to line, angles is really the chaos
        VectorMA( temp, UDQCRandom( &l->seed ) * 7.0f * e->axis[0][0], up, temp );  // move more in direction perpendicular to line

        // track our total level of offset from the ideal line
        VectorAdd( off, temp, off );

        // Move from start to end, always adding our current level of offset from the ideal line
        //  Even though we are adding a random offset.....by nature, we always move from exactly start....to end
        VectorAdd( start, off, cur );
        VectorScale( cur, 1.0f - perc, cur );
        VectorMA( cur, perc, end, cur );

        if ( e->renderfx & UDRenderFxTapered ) {
            // This does pretty close to perfect tapering since apply shape interpolates the old and new as it goes along.
            //  by using one minus the square, the radius stays fairly constant, then drops off quickly at the very point of the bolt
            oldRadius = radius * ( 1.0f-oldPerc*oldPerc );
            newRadius = radius * ( 1.0f-perc*perc );
        }

        // Apply the random shape to our line seg to give it some micro-detail-jaggy-coolness.
        [self applyShape:l start:cur end:old right:right sradius:newRadius eradius:oldRadius count:LIGHTNING_RECURSION_LEVEL random:holdrand];

        // randomly split off to create little tendrils, but don't do it too close to the end and especially if we are not even of the forked variety
        if ( ( e->renderfx & UDRenderFxForked ) && l->f_count > 0 && UDQRandom( &l->seed ) > 0.94f && radius * ( 1.0f - perc ) > 0.2f ) {
            vec3_t newDest;

            l->f_count--;

            // Pick a point somewhere between the current point and the final endpoint
            VectorAdd( cur, e->oldorigin, newDest );
            VectorScale( newDest, 0.5f, newDest );

            // And then add some crazy offset
            for ( int t = 0; t < 3; t++ ) {
                newDest[t] += UDQCRandom( &l->seed ) * 80;
            }

            // we could branch off using OLD and NEWDEST, but that would allow multiple forks...whereas, we just want simpler brancing
            [self doBoltSeg:l start:cur end:newDest right:right radius:newRadius random:holdrand];
        }

        // Current point along the line becomes our new old attach point
        VectorCopy( cur, old );
        oldPerc = perc;
    }
}

/// RB_SurfaceElectricity. CreateShape's Q_flrand is the renderer's own
/// sequence (its q_math.c's holdrand), going on from frame to frame: the
/// bolt's path is the entity's seed's, its jaggies new at each frame.
- (void)surfaceElectricity {
    UDRefEntity *e = (UDRefEntity *)currentEntity;
    vec3_t right, fwd;
    vec3_t start, end;
    vec3_t v1, v2;
    float radius, perc = 1.0f, dis;

    radius = e->radius;

    VectorCopy( e->origin, start );

    VectorSubtract( e->oldorigin, start, fwd );
    dis = VectorNormalize( fwd );

    // see if we should grow from start to end
    if ( e->renderfx & UDRenderFxGrow ) {
        perc = 1.0f - ( e->axis[0][2]/*endTime*/ - sceneRefdef.time ) / e->axis[0][1]/*duration*/;

        if ( perc > 1.0f ) {
            perc = 1.0f;
        } else if ( perc < 0.0f ) {
            perc = 0.0f;
        }
    }

    VectorMA( start, perc * dis, fwd, e->oldorigin );
    VectorCopy( e->oldorigin, end );

    // compute side vector
    VectorSubtract( start, viewOrigin, v1 );
    VectorSubtract( end, viewOrigin, v2 );
    CrossProduct( v1, v2, right );
    VectorNormalize( right );

    UDLightning l;
    memset( &l, 0, sizeof( l ) );
    l.seed = e->frame;
    [self doBoltSeg:&l start:start end:end right:right radius:radius random:&rendererRandom];
}

/// RB_SurfacePolychain
- (void)surfacePolychain:(const UDScenePoly *)p {
    int i;
    int numv;
    const UDPolyVert *verts = (const UDPolyVert *)self.sceneVerts.bytes + p->firstVert;

    [self checkOverflowVerts:p->numVerts indexes:3 * ( p->numVerts - 2 )];

    // fan triangles into the tess array
    numv = tess.numVertexes;
    for ( i = 0; i < p->numVerts; i++ ) {
        VectorCopy( verts[i].xyz, tess.xyz[numv] );
        tess.texCoords[numv][0][0] = tess.texCoords[numv][1][0] = verts[i].st[0];
        tess.texCoords[numv][0][1] = tess.texCoords[numv][1][1] = verts[i].st[1];
        memcpy( tess.vertexColors[numv], verts[i].modulate, 4 );
        memset( tess.normal[numv], 0, sizeof( tess.normal[0] ) );
        numv++;
    }

    // generate fan indexes into the tess array
    for ( i = 0; i < p->numVerts-2; i++ ) {
        tess.indexes[tess.numIndexes + 0] = tess.numVertexes;
        tess.indexes[tess.numIndexes + 1] = tess.numVertexes + i + 1;
        tess.indexes[tess.numIndexes + 2] = tess.numVertexes + i + 2;
        tess.numIndexes += 3;
    }

    tess.numVertexes = numv;
}

/// RB_SurfaceEntity: the current entity's surface.
- (void)surfaceEntity {
    switch ( currentEntity->reType ) {
        case UDRefEntitySprite:
            [self surfaceSprite];
            break;
        case UDRefEntityOrientedQuad:
            [self surfaceOrientedQuad];
            break;
        case UDRefEntityLine:
            [self surfaceLine];
            break;
        case UDRefEntityCylinder:
            [self surfaceCylinder];
            break;
        case UDRefEntityElectricity:
            [self surfaceElectricity];
            break;
        default:
            // RT_MODEL, RT_BEAM, RT_SABER_GLOW, RT_ORIENTEDLINE, ...: not drawn here
            break;
    }
}

- (void)renderScene:(const UDRefDef *)refdef into:(UDTriangleList *)list {
    // RE_RenderScene: the view (R_SetupFrustum's), the world's orientation
    sceneRefdef = *refdef;
    sceneTanX = tanf( refdef->fovX * UDQ_PI / 360.0f );
    sceneTanY = tanf( refdef->fovY * UDQ_PI / 360.0f );
    if ( sceneTanX <= 0 ) sceneTanX = 1;
    if ( sceneTanY <= 0 ) sceneTanY = 1;
    vec3_t savedOrigin, savedAxis[3];
    unsigned char savedColor[4];
    memcpy( savedOrigin, viewOrigin, sizeof( viewOrigin ) );
    memcpy( savedAxis, viewAxis, sizeof( viewAxis ) );
    memcpy( savedColor, _entityColor, 4 );
    memcpy( viewOrigin, refdef->vieworg, sizeof( viewOrigin ) );
    memcpy( viewAxis, refdef->viewaxis, sizeof( viewAxis ) );
    inScene = YES;
    sceneList = list;
    failed = NO;
    self.problem = nil;

    // R_AddEntitySurfaces, R_AddPolygonSurfaces: the draw surfaces
    NSUInteger numEntities = self.sceneEntities.length / sizeof( UDSceneEntity );
    NSUInteger numPolys = self.scenePolys.length / sizeof( UDScenePoly );
    UDSceneEntity *entities = self.sceneEntities.mutableBytes;
    const UDScenePoly *polys = self.scenePolys.bytes;
    NSUInteger count = numEntities + numPolys;
    UDSceneDrawSurf *surfs = count ? calloc( count, sizeof( UDSceneDrawSurf ) ) : NULL;
    int n = 0;
    for ( NSUInteger i = 0; i < numEntities; i++ ) {
        switch ( entities[i].e.reType ) {
            case UDRefEntitySprite:
            case UDRefEntityOrientedQuad:
            case UDRefEntityElectricity:
            case UDRefEntityLine:
            case UDRefEntityCylinder:
                break;
            default:
                continue;
        }
        UDShaderParser *s = self.sceneShaders[(NSUInteger)entities[i].shader];
        surfs[n].sort = s.sort;
        surfs[n].shaderOrder = [[self.shaderOrder objectForKey:s] intValue];
        surfs[n].entityNum = (int)i;
        surfs[n].index = n;
        surfs[n].shader = entities[i].shader;
        surfs[n].poly = -1;
        n++;
    }
    for ( NSUInteger i = 0; i < numPolys; i++ ) {
        UDShaderParser *s = self.sceneShaders[(NSUInteger)polys[i].shader];
        surfs[n].sort = s.sort;
        surfs[n].shaderOrder = [[self.shaderOrder objectForKey:s] intValue];
        surfs[n].entityNum = INT_MAX;         // REFENTITYNUM_WORLD
        surfs[n].index = n;
        surfs[n].shader = polys[i].shader;
        surfs[n].poly = (int)i;
        n++;
    }
    if ( n > 1 ) qsort( surfs, (size_t)n, sizeof( UDSceneDrawSurf ), UDCompareDrawSurfs );

    // RB_RenderDrawSurfList
    double originalTime = refdef->time * 0.001;
    __unsafe_unretained UDShaderParser *oldShader = nil;
    int oldEntityNum = -1;
    for ( int i = 0; i < n && !failed; i++ ) {
        UDShaderParser *s = self.sceneShaders[(NSUInteger)surfs[i].shader];
        int entityNum = surfs[i].entityNum;
        if ( s != oldShader || ( entityNum != oldEntityNum && !s.entityMergable ) ) {
            if ( oldShader != nil ) {
                [self endSceneSurface];
            }
            floatTime = ( entityNum != INT_MAX ) ? originalTime - entities[entityNum].e.shaderTime : originalTime;
            [self beginSceneSurface:s];
            oldShader = s;
        }
        if ( entityNum != oldEntityNum ) {
            if ( entityNum != INT_MAX ) {
                currentEntity = &entities[entityNum].e;
                memcpy( _entityColor, currentEntity->shaderRGBA, 4 );
                floatTime = originalTime - currentEntity->shaderTime;
            } else {
                currentEntity = NULL;
                memset( _entityColor, 255, 4 );
                floatTime = originalTime;
            }
            // we have to reset the shaderTime as well otherwise image animations start
            // from the wrong frame
            tess.shaderTime = floatTime;
            if ( shader.clampTime && tess.shaderTime >= shader.clampTime ) {
                tess.shaderTime = shader.clampTime;
            }
            oldEntityNum = entityNum;
        }
        // add the triangles for this surface
        if ( surfs[i].poly >= 0 ) {
            [self surfacePolychain:&polys[surfs[i].poly]];
        } else {
            [self surfaceEntity];
        }
    }
    floatTime = originalTime;
    // draw the contents of the last shader batch
    if ( oldShader != nil ) {
        [self endSceneSurface];
    }
    free( surfs );

    shader = nil;
    currentEntity = NULL;
    sceneList = nil;
    inScene = NO;
    memcpy( viewOrigin, savedOrigin, sizeof( viewOrigin ) );
    memcpy( viewAxis, savedAxis, sizeof( viewAxis ) );
    memcpy( _entityColor, savedColor, 4 );
}

#pragma mark - 2D (RB_SetGL2D, RB_StretchPic)

- (void)begin2DInto:(UDTriangleList *)list time:(double)time {
    list2D = list;
    shader2D = nil;
    failed = NO;
    self.problem = nil;
    tess.numVertexes = 0;
    tess.numIndexes = 0;
    memset( color2D, 255, sizeof( color2D ) );
    // set time for 2D shaders
    floatTime = time;
    // backEnd.entity2D: nothing set on it; backEnd.or the identity
    memset( &ent, 0, sizeof( ent ) );
    memcpy( saved3DEntityColor, _entityColor, 4 );
    memcpy( saved3DViewOrigin, viewOrigin, sizeof( viewOrigin ) );
    memcpy( saved3DViewAxis, viewAxis, sizeof( viewAxis ) );
    memset( _entityColor, 0, 4 );
    memset( viewOrigin, 0, sizeof( viewOrigin ) );
    memset( viewAxis, 0, sizeof( viewAxis ) );
    viewAxis[0][0] = viewAxis[1][1] = viewAxis[2][2] = 1;
}

- (void)setColor2D:(const float *)rgba {
    static const float white[4] = { 1.0f, 1.0f, 1.0f, 1.0f };
    if ( !rgba ) {
        rgba = white;
    }
    // RB_SetColor
    color2D[0] = (byte)( rgba[0] * 255 );
    color2D[1] = (byte)( rgba[1] * 255 );
    color2D[2] = (byte)( rgba[2] * 255 );
    color2D[3] = (byte)( rgba[3] * 255 );
}

/// RB_EndSurface of the 2D surface, if it has any.
- (void)end2DSurface {
    if ( tess.numIndexes && shader2D && !failed ) {
        shader = shader2D;
        [self endSurfaceInto:list2D];
        shader = nil;
    }
    tess.numVertexes = 0;
    tess.numIndexes = 0;
}

/// RB_BeginSurface( shader, 0 ) in 2D.
- (void)begin2DSurface:(UDShaderParser *)aShader {
    shader2D = aShader;
    tess.numVertexes = 0;
    tess.numIndexes = 0;
    tess.shaderTime = floatTime;
    if ( aShader.clampTime && tess.shaderTime >= aShader.clampTime ) {
        tess.shaderTime = aShader.clampTime;
    }
}

- (void)stretchPicX:(float)x y:(float)y w:(float)w h:(float)h
                 s1:(float)s1 t1:(float)t1 s2:(float)s2 t2:(float)t2 shader:(UDShaderParser *)aShader {
    if ( !list2D || !aShader ) return;
    int numVerts, numIndexes;

    if ( aShader != shader2D ) {
        if ( tess.numIndexes ) {
            [self end2DSurface];
        }
        [self begin2DSurface:aShader];
    }

    // RB_CHECKOVERFLOW( 4, 6 )
    if ( tess.numVertexes + 4 >= MAX_VERTEXES || tess.numIndexes + 6 >= MAX_INDEXES ) {
        [self end2DSurface];
        [self begin2DSurface:aShader];
    }
    numVerts = tess.numVertexes;
    numIndexes = tess.numIndexes;

    tess.numVertexes += 4;
    tess.numIndexes += 6;

    tess.indexes[ numIndexes ] = numVerts + 3;
    tess.indexes[ numIndexes + 1 ] = numVerts + 0;
    tess.indexes[ numIndexes + 2 ] = numVerts + 2;
    tess.indexes[ numIndexes + 3 ] = numVerts + 2;
    tess.indexes[ numIndexes + 4 ] = numVerts + 0;
    tess.indexes[ numIndexes + 5 ] = numVerts + 1;

    for ( int i = 0; i < 4; i++ ) {
        memcpy( tess.vertexColors[ numVerts + i ], color2D, 4 );
        memset( tess.normal[ numVerts + i ], 0, sizeof( tess.normal[0] ) );
    }

    tess.xyz[ numVerts ][0] = x;
    tess.xyz[ numVerts ][1] = y;
    tess.xyz[ numVerts ][2] = 0;

    tess.texCoords[ numVerts ][0][0] = s1;
    tess.texCoords[ numVerts ][0][1] = t1;

    tess.xyz[ numVerts + 1 ][0] = x + w;
    tess.xyz[ numVerts + 1 ][1] = y;
    tess.xyz[ numVerts + 1 ][2] = 0;

    tess.texCoords[ numVerts + 1 ][0][0] = s2;
    tess.texCoords[ numVerts + 1 ][0][1] = t1;

    tess.xyz[ numVerts + 2 ][0] = x + w;
    tess.xyz[ numVerts + 2 ][1] = y + h;
    tess.xyz[ numVerts + 2 ][2] = 0;

    tess.texCoords[ numVerts + 2 ][0][0] = s2;
    tess.texCoords[ numVerts + 2 ][0][1] = t2;

    tess.xyz[ numVerts + 3 ][0] = x;
    tess.xyz[ numVerts + 3 ][1] = y + h;
    tess.xyz[ numVerts + 3 ][2] = 0;

    tess.texCoords[ numVerts + 3 ][0][0] = s1;
    tess.texCoords[ numVerts + 3 ][0][1] = t2;
}

- (void)end2D {
    [self end2DSurface];
    shader2D = nil;
    list2D = nil;
    memcpy( _entityColor, saved3DEntityColor, 4 );
    memcpy( viewOrigin, saved3DViewOrigin, sizeof( viewOrigin ) );
    memcpy( viewAxis, saved3DViewAxis, sizeof( viewAxis ) );
}

- (NSArray<NSString *> *)notesOnShader:(UDShaderParser *)aShader {
    NSMutableArray<NSString *> *notes = [NSMutableArray array];
    if ( aShader.defaulted ) {
        [notes addObject:@"The game gives up on the shader and draws its default one (see Issues)."];
        return notes;
    }
    if ( aShader.isSky ) {
        [notes addObject:@"A sky: its stages are drawn on the square, not on the sky's clouds; its box is not drawn."];
    }
    BOOL video = NO, sprites = NO, glow = NO;
    for ( UDShaderStageInfo *stage in aShader.stages ) {
        if ( !stage.active ) break;
        video = video || stage.isVideoMap;
        sprites = sprites || ( stage.surfaceSprite != NULL && stage.surfaceSprite->surfaceSpriteType );
        glow = glow || stage.glow;
    }
    if ( video ) {
        [notes addObject:@"A cinematic is not played: its stage draws the image it has before its first frame."];
    }
    for ( int i = 0; i < aShader.numDeforms; i++ ) {
        if ( aShader.deforms[i].deformation == UDShaderDeformProjectionShadow ) {
            [notes addObject:@"A projection shadow is flattened on the entity's own height: there is no ground."];
            break;
        }
        if ( aShader.deforms[i].deformation >= UDShaderDeformText0 && aShader.deforms[i].deformation <= UDShaderDeformText0 + 7 ) {
            [notes addObject:@"deformVertexes text draws the game's text, and there is none here."];
            break;
        }
    }
    if ( self.isJKA && sprites ) {
        [notes addObject:@"Surface sprites are not drawn."];
    }
    if ( self.isJKA && glow ) {
        [notes addObject:@"The glow's blur is not drawn: a glowing stage is drawn as it is."];
    }
    return notes;
}

@end

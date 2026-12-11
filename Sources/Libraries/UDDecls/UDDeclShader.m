/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclShader.m — idTech 3's shaders (Quake 3, RTCW, Jedi Academy), kept as
 * their tokens.
 */

#import "idFileSystem.h"
#import "idDeclManager.h"
#import "UDDeclShader.h"
#import "UDDeclCodec.h"
#import "UDDeclIncrementalStore.h"
#import "UDDeclTextChecker.h"
#import "UDEngineSettings.h"
#import "UDShaderParser.h"

#pragma mark - Keys

static UDDeclKey *UDKey(UDDeclKeyKind kind, NSArray<NSString *> *keywords) {
    return [UDDeclKey keyWithKind:kind keywords:keywords];
}

// ParseShader's keywords, its three games'.
static NSDictionary<NSString *, UDDeclKey *> *UDShaderKeys(void) {
    static NSDictionary *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *table = [NSMutableDictionary dictionary];
        NSDictionary<NSString *, NSString *> *values = @{
            @"qerEditorImage": @"qer_editorimage", @"qerTrans": @"qer_trans", @"sort": @"sort", @"cull": @"cull",
            @"skyParms": @"skyParms", @"fogParms": @"fogParms", @"deformVertexes": @"deformVertexes",
            @"tessSize": @"tessSize", @"clampTime": @"clampTime", @"light": @"light", @"q3mapSun": @"q3map_sun",
            @"q3mapSurfaceLight": @"q3map_surfacelight", @"q3mapLightImage": @"q3map_lightimage",
            @"q3mapLightSubdivide": @"q3map_lightsubdivide", @"q3mapBacksplash": @"q3map_backsplash",
            @"q3mapFlare": @"q3map_flare",
            // RTCW's
            @"sunShader": @"sunshader", @"skyFogVars": @"skyfogvars", @"waterFogVars": @"waterfogvars",
            @"fogVars": @"fogvars", @"lightGridMulAmb": @"lightgridmulamb", @"lightGridMulDir": @"lightgridmuldir",
            // Jedi Academy's
            @"material": @"material", @"sun": @"sun", @"surfaceLight": @"surfacelight", @"lightColor": @"lightColor"};
        for (NSString *key in values) table[key] = UDKey(UDDeclKeyValue, @[values[key]]);
        NSDictionary<NSString *, NSString *> *flags = @{
            @"noMipMaps": @"nomipmaps", @"noPicMip": @"nopicmip", @"polygonOffset": @"polygonOffset",
            @"portal": @"portal", @"entityMergable": @"entityMergable", @"q3mapGlobalTexture": @"q3map_globaltexture",
            // RTCW's
            @"picmip2": @"picmip2", @"noFog": @"nofog", @"allowCompress": @"allowcompress", @"noCompress": @"nocompress",
            // Jedi Academy's
            @"noTC": @"noTC", @"noGLFog": @"noglfog"};
        for (NSString *key in flags) table[key] = UDKey(UDDeclKeyFlag, @[flags[key]]);
        // ParseSurfaceParm's, each game's
        for (NSNumber *game in @[@(UDGameTypeQuake3), @(UDGameTypeRTCW), @(UDGameTypeJediAcademy)]) {
            for (NSString *name in [UDShaderParser surfaceParmNamesForGame:game.integerValue]) {
                table[[UDDeclShader ud_surfaceParmKeyForName:name]] = UDKey(UDDeclKeyParameterFlag, @[@"surfaceparm", name]);
            }
        }
        keys = table;
    });
    return keys;
}

// ParseStage's keywords, its three games'.
static NSDictionary<NSString *, UDDeclKey *> *UDStageKeys(void) {
    static NSDictionary *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *table = [NSMutableDictionary dictionary];
        NSDictionary<NSString *, NSString *> *values = @{
            @"map": @"map", @"clampMap": @"clampmap", @"animMap": @"animMap", @"clampAnimMap": @"clampanimMap",
            @"oneshotAnimMap": @"oneshotanimMap", @"videoMap": @"videoMap", @"alphaFunc": @"alphaFunc",
            @"depthFunc": @"depthFunc", @"blendFunc": @"blendFunc", @"rgbGen": @"rgbGen", @"alphaGen": @"alphaGen",
            @"tcGen": @"tcGen", @"tcMod": @"tcMod", @"surfaceSprites": @"surfaceSprites",
            // RTCW's
            @"map16": @"map16", @"map32": @"map32", @"mapComp": @"mapcomp", @"mapNoComp": @"mapnocomp",
            @"animMapComp": @"animmapcomp", @"animMapNoComp": @"animmapnocomp", @"fog": @"fog",
            // Jedi Academy's
            @"ssFademax": @"ssFademax", @"ssFadescale": @"ssFadescale", @"ssVariance": @"ssVariance",
            @"ssWind": @"ssWind", @"ssWindidle": @"ssWindidle", @"ssVertskew": @"ssVertskew",
            @"ssFXDuration": @"ssFXDuration", @"ssFXGrow": @"ssFXGrow", @"ssFXAlphaRange": @"ssFXAlphaRange"};
        for (NSString *key in values) table[key] = UDKey(UDDeclKeyValue, @[values[key]]);
        for (NSString *keyword in @[@"detail", @"glow", @"ssHangdown", @"ssAnyangle", @"ssFaceup", @"ssFXWeather"]) {
            table[keyword] = UDKey(UDDeclKeyFlag, @[keyword]);
        }
        table[@"depthWrite"] = UDKey(UDDeclKeyFlag, @[@"depthwrite"]);
        keys = table;
    });
    return keys;
}

#pragma mark - UDShaderStage

@implementation UDShaderStage

- (UDDeclShader *)shader {
    return (UDDeclShader *)self.decl;
}

/// ParseStage's simple blends, each by the two factors it stands for.
static NSDictionary<NSString *, NSArray<NSString *> *> *UDBlendCombinations(void) {
    return @{@"add": @[@"GL_ONE", @"GL_ONE"], @"filter": @[@"GL_DST_COLOR", @"GL_ZERO"],
             @"blend": @[@"GL_SRC_ALPHA", @"GL_ONE_MINUS_SRC_ALPHA"]};
}

/// Its blendFunc's words; nil for none.
- (NSArray<NSString *> *)ud_blendWords {
    NSString *blend = [self valueForKey:@"blendFunc"];
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in [blend componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]) {
        if (word.length > 0) [words addObject:word];
    }
    return words.count > 0 ? words : nil;
}

/// The factors it draws with: without a blendFunc, GL_ONE GL_ZERO (no blend).
- (NSArray<NSString *> *)ud_blendFactors {
    NSArray<NSString *> *words = [self ud_blendWords];
    if (words == nil) return @[@"GL_ONE", @"GL_ZERO"];
    NSArray<NSString *> *combination = UDBlendCombinations()[words[0].lowercaseString];
    if (combination != nil) return combination;
    return words.count > 1 ? @[words[0], words[1]] : @[words[0], @"GL_ZERO"];
}

- (NSString *)ud_blendMode {
    NSArray<NSString *> *words = [self ud_blendWords];
    if (words == nil) return @"none";
    NSString *simple = words[0].lowercaseString;
    return UDBlendCombinations()[simple] != nil ? simple : @"custom";
}

/// Custom writes out the factors it draws with now, so it looks the same
/// until one is changed.
- (void)ud_setBlendMode:(NSString *)mode {
    if ([mode isEqualToString:@"none"]) {
        [self setValue:nil forKey:@"blendFunc"];
        return;
    }
    if (![mode isEqualToString:@"custom"]) {
        [self setValue:mode forKey:@"blendFunc"];
        return;
    }
    if ([[self ud_blendMode] isEqualToString:@"custom"]) return;
    [self setValue:[[self ud_blendFactors] componentsJoinedByString:@" "] forKey:@"blendFunc"];
}

- (void)ud_setBlendFactor:(NSString *)factor atIndex:(NSUInteger)index {
    NSMutableArray<NSString *> *factors = [[self ud_blendFactors] mutableCopy];
    factors[index] = factor;
    [self setValue:[factors componentsJoinedByString:@" "] forKey:@"blendFunc"];
}

- (id)valueForKey:(NSString *)key {
    if ([key isEqualToString:@"blendMode"]) return [self ud_blendMode];
    if ([key isEqualToString:@"blendSource"]) return [self ud_blendFactors][0];
    if ([key isEqualToString:@"blendDestination"]) return [self ud_blendFactors][1];
    return [super valueForKey:key];
}

- (void)setValue:(id)value forKey:(NSString *)key {
    if ([key isEqualToString:@"blendMode"]) {
        if (value == nil || value == [NSNull null]) [self setValue:nil forKey:@"blendFunc"];
        else if ([value isKindOfClass:[NSString class]]) [self ud_setBlendMode:value];
        return;
    }
    if ([key isEqualToString:@"blendSource"] || [key isEqualToString:@"blendDestination"]) {
        if ([value isKindOfClass:[NSString class]]) [self ud_setBlendFactor:value atIndex:[key isEqualToString:@"blendSource"] ? 0 : 1];
        return;
    }
    [super setValue:value forKey:key];
}

@end

#pragma mark - UDDeclShader

@implementation UDDeclShader

@dynamic stages;

+ (NSString *)ud_surfaceParmKeyForName:(NSString *)name {
    if (name.length == 0) return @"surfaceparm";
    return [NSString stringWithFormat:@"surfaceparm%@%@", [name substringToIndex:1].uppercaseString, [name substringFromIndex:1]];
}

- (NSArray<NSString *> *)ud_surfaceParmNames {
    return [UDShaderParser surfaceParmNamesForGame:[self ud_game]];
}

- (NSString *)ud_dialectName {
    return [UDGame gameWithType:[self ud_game]].identifier;
}

+ (NSDictionary<NSString *, UDDeclKey *> *)ud_declKeys {
    return UDShaderKeys();
}

+ (NSDictionary<NSString *, UDDeclKey *> *)ud_stageKeys {
    return UDStageKeys();
}

+ (int)ud_lexerFlagsForGame:(UDGameType)game {
    return [idDeclManager shaderLexerFlagsForGame:game];
}

+ (Class)ud_stageClass {
    return [UDShaderStage class];
}

/// The parse the structure is: without a file system, every image there,
/// so a stage whose image is missing is still the stage it says (a Test
/// says it is missing).
- (NSArray<UDDeclTextNode *> *)ud_bodyOfText:(NSString *)text {
    return [[UDShaderParser alloc] initWithText:text name:self.name ?: @"" game:[self ud_game] fileSystem:nil].body;
}

#pragma mark - The codec

// CreateInternalShaders' <default>: one stage of the default image.
+ (NSString *)ud_defaultDefinition {
    return
        @"{\n"
        @"\t"    @"{\n"
        @"\t\t"        @"map\t*default\n"
        @"\t"    @"}\n"
        @"}";
}

// Its body's tokens, from its open brace: the decl manager keeps the name
// as the file has it.
+ (NSDictionary<NSString *, id> *)ud_parseValuesFromText:(NSData *)data
                                                    name:(NSString *)name
                                                fileName:(NSString *)fileName
                                                 lineNum:(int)lineNum
                                              fileSystem:(idFileSystem *)fileSystem
                                                   error:(NSError **)error {
    return [self ud_tokensValuesFromText:data name:name fileName:fileName lineNum:lineNum fileSystem:fileSystem error:error];
}

+ (NSData *)ud_textByUnparsingName:(NSString *)name
                            values:(NSDictionary<NSString *, id> *)values
                             error:(NSError **)error {
    return [self ud_textOfTokensValues:values defaultDefinition:[self ud_defaultDefinition]];
}

/// Its game's parse of @a text, with the file system's images and videos.
+ (NSArray<UDDeclTextProblem *> *)ud_problemsParsingText:(NSString *)text name:(NSString *)name fileSystem:(idFileSystem *)fileSystem {
    UDGameType game = fileSystem != nil ? fileSystem.settings.profile.shaderDialect : UDGameTypeUnknown;
    return [[UDShaderParser alloc] initWithText:text name:name game:game fileSystem:fileSystem].problems;
}

+ (NSArray<UDDeclTextProblem *> *)ud_problemsParsingText:(NSString *)text name:(NSString *)name declManager:(idDeclManager *)declManager {
    return [self ud_problemsParsingText:text name:name fileSystem:declManager.fileSystem];
}

@end

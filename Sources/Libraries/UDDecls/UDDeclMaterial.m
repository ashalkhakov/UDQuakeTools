/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclMaterial.m — materials (idMaterial), kept as their tokens.
 */

#import "idFileSystem.h"
#import "idDeclManager.h"
#import "UDDeclMaterial.h"
#import "UDDeclCodec.h"
#import "UDDeclIncrementalStore.h"
#import "UDDeclTextChecker.h"
#import "UDMaterialParser.h"

static NSString *const UDMaterialKeywordLeading = @"\n\t";
static NSString *const UDStageKeywordLeading = @"\n\t\t";

#pragma mark - Keys

static UDDeclKey *UDKey(UDDeclKeyKind kind, NSArray<NSString *> *keywords) {
    return [UDDeclKey keyWithKind:kind keywords:keywords];
}

// ParseMaterial's keywords.
static NSDictionary<NSString *, UDDeclKey *> *UDMaterialKeys(void) {
    static NSDictionary *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *table = [NSMutableDictionary dictionary];
        table[@"materialDescription"] = UDKey(UDDeclKeyQuotedValue, @[@"description"]);
        table[@"qerEditorImage"] = UDKey(UDDeclKeyValue, @[@"qer_editorimage"]);
        for (NSString *keyword in @[@"sort", @"deform", @"decalInfo", @"renderbump", @"guisurf", @"spectrum", @"lightFalloffImage"]) {
            table[keyword] = UDKey(UDDeclKeyValue, @[keyword]);
        }
        table[@"surfaceType"] = UDKey(UDDeclKeyOneOf, @[@"metal", @"stone", @"flesh", @"wood", @"cardboard", @"liquid",
                                                             @"glass", @"plastic", @"ricochet", @"surftype10", @"surftype11",
                                                             @"surftype12", @"surftype13", @"surftype14", @"surftype15"]);
        table[@"clampMode"] = UDKey(UDDeclKeyOneOf, @[@"clamp", @"zeroclamp", @"alphazeroclamp"]);
        NSDictionary<NSString *, NSString *> *flags = @{
            @"noShadows": @"noShadows", @"noSelfShadow": @"noSelfShadow", @"forceShadows": @"forceShadows",
            @"twoSided": @"twoSided", @"backSided": @"backSided", @"translucent": @"translucent",
            @"forceOpaque": @"forceOpaque", @"forceOverlays": @"forceOverlays", @"noOverlays": @"noOverlays",
            @"noFog": @"noFog", @"noPortalFog": @"noPortalFog", @"fogLight": @"fogLight", @"blendLight": @"blendLight",
            @"ambientLight": @"ambientLight", @"mirror": @"mirror", @"unsmoothedTangents": @"unsmoothedTangents",
            @"suppressInSubview": @"suppressInSubview", @"portalSky": @"portalSky", @"polygonOffset": @"polygonOffset",
            @"decalMacro": @"DECAL_MACRO",
            // CheckSurfaceParm's infoParms, but the surface types
            @"solid": @"solid", @"water": @"water", @"playerclip": @"playerclip", @"monsterclip": @"monsterclip",
            @"moveableclip": @"moveableclip", @"ikclip": @"ikclip", @"blood": @"blood", @"trigger": @"trigger",
            @"aassolid": @"aassolid", @"aasobstacle": @"aasobstacle", @"flashlightTrigger": @"flashlight_trigger",
            @"nonsolid": @"nonsolid", @"nullNormal": @"nullNormal", @"areaportal": @"areaportal",
            @"qerNoCarve": @"qer_nocarve", @"discrete": @"discrete", @"noFragment": @"noFragment", @"slick": @"slick",
            @"collision": @"collision", @"noimpact": @"noimpact", @"nodamage": @"nodamage", @"ladder": @"ladder",
            @"nosteps": @"nosteps"};
        for (NSString *key in flags) table[key] = UDKey(UDDeclKeyFlag, @[flags[key]]);
        keys = table;
    });
    return keys;
}

// ParseStage's keywords.
static NSDictionary<NSString *, UDDeclKey *> *UDStageKeys(void) {
    static NSDictionary *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *table = [NSMutableDictionary dictionary];
        table[@"name"] = UDKey(UDDeclKeyQuotedValue, @[@"name"]);
        table[@"condition"] = UDKey(UDDeclKeyValue, @[@"if"]);
        for (NSString *keyword in @[@"blend", @"map", @"cubeMap", @"cameraCubeMap", @"videomap", @"soundmap",
                                    @"remoteRenderMap", @"mirrorRenderMap", @"xrayRenderMap", @"texGen", @"scroll",
                                    @"translate", @"scale", @"centerScale", @"shear", @"rotate", @"color", @"red",
                                    @"green", @"blue", @"alpha", @"rgb", @"rgba", @"alphaTest", @"program",
                                    @"vertexProgram", @"fragmentProgram", @"megaTexture"]) {
            table[keyword] = UDKey(UDDeclKeyValue, @[keyword]);
        }
        table[@"filter"] = UDKey(UDDeclKeyOneOf, @[@"nearest", @"linear"]);
        table[@"clampMode"] = UDKey(UDDeclKeyOneOf, @[@"clamp", @"noclamp", @"zeroclamp", @"alphazeroclamp"]);
        for (NSString *keyword in @[@"ignoreAlphaTest", @"vertexColor", @"inverseVertexColor", @"colored", @"maskRed",
                                    @"maskGreen", @"maskBlue", @"maskAlpha", @"maskColor", @"maskDepth", @"ignoreDepth",
                                    @"uncompressed", @"highquality", @"forceHighQuality", @"nopicmip", @"screen",
                                    @"screen2", @"glassWarp", @"privatePolygonOffset"]) {
            table[keyword] = UDKey(UDDeclKeyFlag, @[keyword]);
        }
        keys = table;
    });
    return keys;
}

#pragma mark - UDMaterialStage

@implementation UDMaterialStage

- (UDDeclMaterial *)material {
    return (UDDeclMaterial *)self.decl;
}

/// ParseBlend's combinations, each by the two factors it stands for.
static NSDictionary<NSString *, NSArray<NSString *> *> *UDBlendCombinations(void) {
    return @{@"blend": @[@"gl_src_alpha", @"gl_one_minus_src_alpha"], @"add": @[@"gl_one", @"gl_one"],
             @"filter": @[@"gl_dst_color", @"gl_zero"], @"modulate": @[@"gl_dst_color", @"gl_zero"],
             @"none": @[@"gl_zero", @"gl_one"]};
}

/// ParseBlend's lighting stages, which have no factors.
static BOOL UDBlendIsLighting(NSString *blend) {
    return [@[@"bumpmap", @"diffusemap", @"specularmap"] containsObject:blend];
}

/// The stage's blend, in lowercase as ParseBlend compares it; nil for none.
- (NSString *)ud_blend {
    NSString *blend = [[self valueForKey:@"blend"] lowercaseString];
    return blend.length > 0 ? blend : nil;
}

/// The factors the stage draws with: without a blend, the engine's default;
/// nil for a lighting stage. A custom blend missing its second has one.
- (NSArray<NSString *> *)ud_blendFactors {
    NSString *blend = [self ud_blend];
    if (blend == nil) return @[@"gl_one", @"gl_zero"];
    if (UDBlendIsLighting(blend)) return nil;
    NSArray<NSString *> *combination = UDBlendCombinations()[blend];
    if (combination != nil) return combination;
    NSMutableArray<NSString *> *factors = [NSMutableArray array];
    for (NSString *factor in [blend componentsSeparatedByString:@","]) {
        [factors addObject:[factor stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]];
    }
    return factors;
}

- (NSString *)ud_blendMode {
    NSString *blend = [self ud_blend];
    if (blend == nil || UDBlendIsLighting(blend) || UDBlendCombinations()[blend] != nil) return blend;
    return @"custom";
}

/// Custom writes out the factors the stage draws with now, so it looks the
/// same until one is changed.
- (void)ud_setBlendMode:(NSString *)mode {
    if (![mode isEqualToString:@"custom"]) {
        [self setValue:mode forKey:@"blend"];
        return;
    }
    if ([[self ud_blendMode] isEqualToString:@"custom"]) return;
    NSArray<NSString *> *factors = [self ud_blendFactors] ?: @[@"gl_one", @"gl_zero"];
    [self setValue:[factors componentsJoinedByString:@", "] forKey:@"blend"];
}

- (void)ud_setBlendFactor:(NSString *)factor atIndex:(NSUInteger)index {
    NSMutableArray<NSString *> *factors = [([self ud_blendFactors] ?: @[@"gl_one", @"gl_zero"]) mutableCopy];
    if (factors.count < 2) [factors addObject:@"gl_zero"];
    factors[index] = factor;
    [self setValue:[factors componentsJoinedByString:@", "] forKey:@"blend"];
}

- (id)valueForKey:(NSString *)key {
    if ([key isEqualToString:@"blendMode"]) return [self ud_blendMode];
    if ([key isEqualToString:@"blendUsesFactors"]) return @([self ud_blendFactors] != nil);
    if ([key isEqualToString:@"blendSource"] || [key isEqualToString:@"blendDestination"]) {
        NSArray<NSString *> *factors = [self ud_blendFactors];
        NSUInteger index = [key isEqualToString:@"blendSource"] ? 0 : 1;
        return index < factors.count ? factors[index] : nil;
    }
    return [super valueForKey:key];
}

- (void)setValue:(id)value forKey:(NSString *)key {
    if ([key isEqualToString:@"blendMode"]) {
        if ([value isKindOfClass:[NSString class]]) [self ud_setBlendMode:value];
        return;
    }
    if ([key isEqualToString:@"blendSource"] || [key isEqualToString:@"blendDestination"]) {
        if ([value isKindOfClass:[NSString class]]) [self ud_setBlendFactor:value atIndex:[key isEqualToString:@"blendSource"] ? 0 : 1];
        return;
    }
    [super setValue:value forKey:key];
}

@end

#pragma mark - UDDeclMaterial

@implementation UDDeclMaterial

@dynamic stages;

+ (NSDictionary<NSString *, UDDeclKey *> *)ud_declKeys {
    return UDMaterialKeys();
}

+ (NSDictionary<NSString *, UDDeclKey *> *)ud_stageKeys {
    return UDStageKeys();
}

+ (NSArray<NSString *> *)ud_materialValueKeys {
    return UDMaterialKeys().allKeys;
}

+ (NSSet<NSString *> *)ud_shortcutKeywords {
    return [NSSet setWithObjects:@"diffusemap", @"specularmap", @"bumpmap", nil];
}

+ (NSString *)ud_keywordLeading {
    return UDMaterialKeywordLeading;
}

+ (NSString *)ud_stageKeywordLeading {
    return UDStageKeywordLeading;
}

+ (Class)ud_stageClass {
    return [UDMaterialStage class];
}

- (NSArray<UDDeclTextNode *> *)ud_bodyOfText:(NSString *)text {
    return [[UDMaterialParser alloc] initWithText:text name:self.name ?: @"" declManager:[self ud_store].declManager].body;
}

#pragma mark - Stages

- (id)ud_valueOfStage:(NSUInteger)index forKey:(NSString *)key {
    NSString *value = nil;
    NSString *shortcut = [self ud_shortcutOfStage:index value:&value];
    if (shortcut != nil) {
        // ParseMaterial's: "blend <its keyword>", "map <its image>".
        if ([key isEqualToString:@"blend"]) return shortcut.lowercaseString;
        if ([key isEqualToString:@"map"]) return value;
        return UDStageKeys()[key].kind == UDDeclKeyFlag ? @NO : nil;
    }
    return [super ud_valueOfStage:index forKey:key];
}

- (void)ud_setValue:(id)value ofStage:(NSUInteger)index forKey:(NSString *)key {
    NSString *image = nil;
    NSString *shortcut = [self ud_shortcutOfStage:index value:&image];
    if (shortcut == nil) {
        [super ud_setValue:value ofStage:index forKey:key];
        return;
    }
    if ([key isEqualToString:@"map"] && [[value description] length] > 0) {
        // Still a shortcut: its image's tokens.
        [self ud_setShortcutValue:[value description] ofStage:index];
        return;
    }
    if ([key isEqualToString:@"blend"] && [[value description] caseInsensitiveCompare:shortcut] == NSOrderedSame) {
        return;
    }
    // No longer one: the stage it stands for, as a stage, then the edit.
    NSString *text = [NSString stringWithFormat:@"{%@blend\t%@%@map\t%@%@}", UDStageKeywordLeading,
                      shortcut.lowercaseString, UDStageKeywordLeading, image ?: @"", UDMaterialKeywordLeading];
    [self ud_replaceStage:index withText:text];
    [self ud_setValue:value ofStage:index forKey:key];
}

#pragma mark - The codec

// idMaterial::DefaultDefinition
+ (NSString *)ud_defaultDefinition {
    return
        @"{\n"
        @"\t"    @"{\n"
        @"\t\t"        @"blend\tblend\n"
        @"\t\t"        @"map\t\t_default\n"
        @"\t"    @"}\n"
        @"}";
}

// Its body's tokens, from its open brace: the decl manager keeps the header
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

+ (NSArray<UDDeclTextProblem *> *)ud_problemsParsingText:(NSString *)text name:(NSString *)name declManager:(idDeclManager *)declManager {
    return [[UDMaterialParser alloc] initWithText:text name:name declManager:declManager].problems;
}

+ (NSArray<UDDeclTextProblem *> *)ud_problemsParsingText:(NSString *)text name:(NSString *)name fileSystem:(idFileSystem *)fileSystem {
    return [self ud_problemsParsingText:text name:name declManager:nil];
}

- (NSUInteger)ud_addStage {
    NSUInteger count = self.stages.count;
    [self ud_insertStageText:[NSString stringWithFormat:@"{\n\t\tname\t\"Stage %lu\"\n\t}", (unsigned long)count + 1] atIndex:count];
    return count;
}

- (NSUInteger)ud_addLightingStage:(UDMaterialLightingStage)lighting {
    NSString *text = lighting == UDMaterialLightingBump ? @"bumpmap\t_flat"
                   : lighting == UDMaterialLightingDiffuse ? @"diffusemap\t_white"
                   : lighting == UDMaterialLightingSpecular ? @"specularmap\t_black" : nil;
    if (text == nil) return NSNotFound;
    NSUInteger count = self.stages.count;
    [self ud_insertStageText:text atIndex:count];
    return count;
}

+ (NSArray<NSString *> *)ud_expressionKeys {
    return @[@"scroll", @"translate", @"scale", @"centerScale", @"shear", @"rotate", @"color", @"red", @"green",
             @"blue", @"alpha", @"rgb", @"rgba", @"alphaTest", @"condition"];
}

+ (NSString *)ud_expressionKeywordOfKey:(NSString *)key {
    if (![[self ud_expressionKeys] containsObject:key]) return nil;
    // each written with its own name, but condition ("if")
    return [key isEqualToString:@"condition"] ? @"if" : key;
}

+ (NSString *)ud_problemWithExpression:(NSString *)text ofKey:(NSString *)key declManager:(idDeclManager *)declManager {
    NSString *keyword = [self ud_expressionKeywordOfKey:key];
    if (keyword == nil || [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0) return nil;
    NSString *material = [NSString stringWithFormat:@"{\n\t{\n\t\tblend add\n\t\tmap _white\n\t\t%@ %@\n\t}\n}\n", keyword, text];
    UDMaterialParser *parser = [[UDMaterialParser alloc] initWithText:material name:@"_expression" declManager:declManager];
    return parser.problems.firstObject.message;
}

@end

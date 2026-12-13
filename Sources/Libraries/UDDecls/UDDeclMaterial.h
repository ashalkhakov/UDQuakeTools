/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclMaterial.h — materials (idMaterial), kept as their tokens.
 */

#import "UDDeclKeywordDecl.h"

@class idDeclManager, UDSourceTokens, UDDeclMaterial;

NS_ASSUME_NONNULL_BEGIN

// A material is kept as its tokens (UDDeclKeywordDecl), cut where
// idMaterial::Parse cuts them (UDMaterialParser, ported).

/// A lighting stage's kind (a material's shortcut keyword).
typedef NS_ENUM(NSInteger, UDMaterialLightingStage) {
    UDMaterialLightingBump = 1,         ///< bumpmap
    UDMaterialLightingDiffuse = 2,      ///< diffusemap
    UDMaterialLightingSpecular = 3,     ///< specularmap
};

/// One of a material's stages, as the parse finds them in the text (a
/// "diffusemap", "specularmap" or "bumpmap" keyword of the material is one,
/// as ParseMaterial makes one).
///
/// Its values, by KVC: name, blend, map, cubeMap, cameraCubeMap, videomap,
/// soundmap, remoteRenderMap, mirrorRenderMap, xrayRenderMap, texGen,
/// scroll, translate, scale, centerScale, shear, rotate, color, red, green,
/// blue, alpha, rgb, rgba, alphaTest, condition ("if"), program,
/// vertexProgram, fragmentProgram, megaTexture; one of: filter (nearest,
/// linear), clampMode (clamp, noclamp, zeroclamp, alphazeroclamp); its
/// flags: ignoreAlphaTest, vertexColor, inverseVertexColor, colored,
/// maskRed, maskGreen, maskBlue, maskAlpha, maskColor, maskDepth,
/// ignoreDepth, uncompressed, highquality, forceHighQuality, nopicmip,
/// screen, screen2, glassWarp, privatePolygonOffset. Setting one is an edit
/// of its material's tokens.
///
/// Its blend, taken apart: blendMode (a keyword of ParseBlend's, or custom for
/// two factors), blendSource and blendDestination (the factors it draws with,
/// nil for a lighting stage; setting one writes the two out), blendUsesFactors.
@interface UDMaterialStage : UDDeclKeywordStage
@property (nonatomic, weak, readonly, nullable) UDDeclMaterial *material;
@end

/// A material. Its values, by KVC: materialDescription ("description"),
/// qerEditorImage, sort, deform, decalInfo, renderbump, guisurf, spectrum,
/// lightFalloffImage; one of: surfaceType (metal … surftype15), clampMode
/// (clamp, zeroclamp, alphazeroclamp); its flags: noShadows, noSelfShadow,
/// forceShadows, twoSided, backSided, translucent, forceOpaque,
/// forceOverlays, noOverlays, noFog, noPortalFog, fogLight, blendLight,
/// ambientLight, mirror, unsmoothedTangents, suppressInSubview, portalSky,
/// polygonOffset, decalMacro, and CheckSurfaceParm's (solid, water,
/// playerclip, monsterclip, moveableclip, ikclip, blood, trigger, aassolid,
/// aasobstacle, flashlightTrigger, nonsolid, nullNormal, areaportal,
/// qerNoCarve, discrete, noFragment, slick, collision, noimpact, nodamage,
/// ladder, nosteps). Setting one is an edit of its tokens.
@interface UDDeclMaterial : UDDeclKeywordDecl
/// Its stages, in the text's order.
@property (nonatomic, readonly) NSArray<UDMaterialStage *> *stages;

/// The keys a material's and a stage's values are under.
+ (NSArray<NSString *> *)ud_materialValueKeys;

/// A new stage (StageView::OnAddStage's: a stage named "Stage <count + 1>")
/// after the last; where it went.
- (NSUInteger)ud_addStage;
/// A lighting stage (StageView's OnAddBumpmapStage, OnAddDiffuseStage,
/// OnAddSpecualarStage) after the last, with the image the engine gives
/// one it has to make (AddImplicitStages' _flat and _white; _black,
/// globalImages' no-specular one), not the editor's no map, which the parse
/// reads past; where it went, NSNotFound for no such lighting.
- (NSUInteger)ud_addLightingStage:(UDMaterialLightingStage)lighting;

/// A stage's keys whose values are expressions, in ParseStage's order:
/// scroll … alphaTest, then condition.
+ (NSArray<NSString *> *)ud_expressionKeys;
/// The keyword a stage's expression value @a key is written with (its
/// registers' keywords, ParseStage's: scroll … alphaTest, "if" for
/// condition); nil for a key that is no expression.
+ (nullable NSString *)ud_expressionKeywordOfKey:(NSString *)key;
/// What idMaterial::Parse says of @a text as @a key's expression, in a
/// stage of its own (its first warning or error); nil where it reads.
+ (nullable NSString *)ud_problemWithExpression:(NSString *)text ofKey:(NSString *)key
                                    declManager:(nullable idDeclManager *)declManager;
@end

NS_ASSUME_NONNULL_END

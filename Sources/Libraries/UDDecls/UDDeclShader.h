/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclShader.h — idTech 3's shaders (Quake 3, RTCW, Jedi Academy), kept as
 * their tokens.
 */

#import "UDDeclKeywordDecl.h"

@class UDDeclShader;

NS_ASSUME_NONNULL_BEGIN

// A shader is kept as its tokens (UDDeclKeywordDecl), cut where its game's
// ParseShader cuts them (UDShaderParser, ported), read as its game reads
// them (Jedi Academy's '#' comments). One entity for the three games: a
// key of another game's is never there.

/// One of a shader's stages, as the parse finds them in the text.
///
/// Its values, by KVC: map, clampMap, animMap, clampAnimMap,
/// oneshotAnimMap, videoMap, alphaFunc, depthFunc, blendFunc, rgbGen,
/// alphaGen, tcGen, tcMod (the first: each of a stage's is its own),
/// surfaceSprites; RTCW's map16, map32, mapComp, mapNoComp, animMapComp,
/// animMapNoComp, fog; Jedi Academy's ssFademax, ssFadescale, ssVariance,
/// ssWind, ssWindidle, ssVertskew, ssFXDuration, ssFXGrow, ssFXAlphaRange;
/// its flags: detail, depthWrite, glow, ssHangdown, ssAnyangle, ssFaceup,
/// ssFXWeather. Setting one is an edit of its shader's tokens.
///
/// Its blendFunc, taken apart: blendMode (add, filter, blend, custom for
/// two factors; none without one, and setting none takes it out),
/// blendSource and blendDestination (the factors it draws with; setting
/// one writes the two out).
@interface UDShaderStage : UDDeclKeywordStage
@property (nonatomic, weak, readonly, nullable) UDDeclShader *shader;
@end

/// A shader. Its values, by KVC: qerEditorImage, qerTrans, sort, cull,
/// skyParms, fogParms, deformVertexes (the first), tessSize, clampTime,
/// light, q3mapSun, q3mapSurfaceLight, q3mapLightImage,
/// q3mapLightSubdivide, q3mapBacksplash, q3mapFlare; RTCW's sunShader,
/// skyFogVars, waterFogVars, fogVars, lightGridMulAmb, lightGridMulDir;
/// Jedi Academy's material, sun, surfaceLight, lightColor; its flags:
/// noMipMaps, noPicMip, polygonOffset, portal, entityMergable,
/// q3mapGlobalTexture, RTCW's picmip2, noFog, allowCompress, noCompress,
/// Jedi Academy's noTC, noGLFog; and a surfaceparm's, of each game's
/// (+ud_surfaceParmKeyForName:). Setting one is an edit of its tokens.
@interface UDDeclShader : UDDeclKeywordDecl
/// Its stages, in the text's order.
@property (nonatomic, readonly) NSArray<UDShaderStage *> *stages;

/// The key surfaceparm @a name is there or not under ("nodraw" →
/// "surfaceparmNodraw").
+ (NSString *)ud_surfaceParmKeyForName:(NSString *)name;
/// The surfaceparms its game knows, in its table's order.
- (NSArray<NSString *> *)ud_surfaceParmNames;
/// The name of the dialect it is read in (its profile's shader format,
/// "quake3", "rtcw", "jka"): whose keywords it may have, what an editor
/// shows the rows of.
- (NSString *)ud_dialectName;
@end

NS_ASSUME_NONNULL_END

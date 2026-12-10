/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDSkin.h — a model's .skin file, as Quake 3's renderer reads it (ioq3's
 * RE_RegisterSkin, CommaParse): each surface's name (lower-cased) and the
 * shader drawn on it, "surface,shader" a line; a tag's line ("tag_…")
 * skipped; up to MAX_SKIN_SURFACES of them. A skin of none is the default
 * skin.
 *
 * Not in the engine: the tokens as the file has them, and the edits that
 * change a name's token, or add or take out a surface's line, and nothing
 * else (UDConfigText), each made to the skin as it makes it.
 */

#import <Foundation/Foundation.h>
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

/// MAX_SKIN_SURFACES (tr_local.h).
#define UD_MAX_SKIN_SURFACES 256

/// A surface as the file has it (or a tag's line, skipped).
@interface UDSkinSurface : NSObject
/// Its surface's name as written.
@property (nonatomic, readonly) UDConfigToken *surface;
/// The shader's name; nil where the file ends before it (or for a tag).
@property (nonatomic, readonly, nullable) UDConfigToken *shader;
/// Whether it is a tag's line ("tag_" in its name), which the engine skips.
@property (nonatomic, readonly) BOOL isTag;
/// Whether the engine skips it, past MAX_SKIN_SURFACES.
@property (nonatomic, readonly) BOOL isIgnored;
/// skinSurface_t's name: its surface's, lower-cased (MAX_QPATH at most).
@property (nonatomic, readonly) NSString *name;
@end

/// Which of a surface's names an edit writes.
typedef NS_ENUM(NSInteger, UDSkinField) { UDSkinFieldSurface, UDSkinFieldShader };

@interface UDSkin : NSObject

/// RE_RegisterSkin: @a text (the .skin file named @a name) read.
+ (instancetype)skinOfText:(NSData *)text name:(NSString *)name;

@property (nonatomic, readonly, copy) NSString *name;
/// Its lines, in order: the surfaces and the tags.
@property (nonatomic, readonly) NSArray<UDSkinSurface *> *surfaces;
/// skin->numSurfaces: the surfaces the engine takes.
@property (nonatomic, readonly) int numSurfaces;
/// Whether the engine draws the default skin instead (it has no surface).
@property (nonatomic, readonly) BOOL usesDefaultSkin;
/// What the engine printed reading it.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

/// The edit that makes the surface at @a index's @a field @a value, made
/// to the skin; nil, nothing changed and why in @a problem, where it has
/// no such name or @a value is not one word without a comma.
- (nullable UDTextEdit *)setField:(UDSkinField)field ofSurface:(NSUInteger)index to:(NSString *)value
                           inText:(NSData *)text problem:(NSString *_Nullable *_Nullable)problem;
/// The edit that adds the line "surface,shader" after the last one (as it
/// is indented), made to the skin; nil, and why, where a name is not one
/// word without a comma.
- (nullable UDTextEdit *)addSurface:(NSString *)surface shader:(NSString *)shader inText:(NSData *)text
                            problem:(NSString *_Nullable *_Nullable)problem;
/// The edit that takes the surface at @a index's line out (its names alone
/// where something else is on it), made to the skin.
- (nullable UDTextEdit *)removeSurface:(NSUInteger)index inText:(NSData *)text;
/// The edit that puts back @a lines at @a location (what removeSurface:
/// took out), read as the surface it was, at @a index; made to the skin.
- (nullable UDTextEdit *)insertSurfaceText:(NSString *)lines at:(NSUInteger)location index:(NSUInteger)index
                                    inText:(NSData *)text;

@end

NS_ASSUME_NONNULL_END

/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclReferences.h — what a decl names (materials, sounds, models, other
 * decls, a mesh's joints) and what the engine does where it finds none:
 * each decl answers its own references' problems, as the engine's loaders
 * look them up (idSoundShader's samples, idDeclSkin's materials, idAF's
 * bodies and constraints, idDeclParticle's stages, idDeclFX's actions,
 * idDeclPDA's children).
 *
 * Not in the engine: the engine reports a missing reference when it loads
 * it; an editor asks the decl as it is written.
 */

#import "UDDeclManagedObjects.h"
#import "UDMaterialParser.h"

@class idDeclManager, idFileSystem;

NS_ASSUME_NONNULL_BEGIN

/// The game a decl's references are looked up in: its decls and files,
/// and what a modelDef's mesh has (the renderer's, a higher layer's: the
/// editor adopts this with its workspace).
@protocol UDDeclWorld <NSObject>
@property (nonatomic, readonly, nullable) idDeclManager *declManager;
@property (nonatomic, readonly, nullable) idFileSystem *fileSystem;
/// The joints of the mesh of the modelDef @a name, nil where it has none
/// (or a defaulted one).
- (nullable NSArray<NSString *> *)jointNamesOfModelDef:(NSString *)name;
/// The mesh the modelDef @a name names, nil for none.
- (nullable NSString *)meshOfModelDef:(NSString *)name;
@end

/// A reference a decl makes that the engine does not find, and what it
/// does then.
@interface UDDeclReferenceProblem : NSObject
- (instancetype)initWithMessage:(NSString *)message isError:(BOOL)isError near:(nullable NSString *)near
                           list:(nullable NSString *)list row:(NSUInteger)row object:(nullable id)object;
@property (nonatomic, readonly, copy) NSString *message;
/// NO: a warning (the engine goes on with a default).
@property (nonatomic, readonly) BOOL isError;
/// The text it is near in the decl's text (its line's), nil for the
/// decl's first.
@property (nonatomic, readonly, copy, nullable) NSString *near;
/// Where it is in the decl: the key of its list (samples, bodies,
/// actions …) or value (altSound, settings), nil for the decl as a whole.
@property (nonatomic, readonly, copy, nullable) NSString *list;
/// Its row in the list, NSNotFound for none.
@property (nonatomic, readonly) NSUInteger row;
/// The object it is of, where a list has no order (a PDA's child).
@property (nonatomic, readonly, nullable) id object;
@end

@interface UDDeclBase (UDReferences)
/// The problems of the references it makes, in @a world: none for a decl
/// that makes none (or is not checked).
- (NSArray<UDDeclReferenceProblem *> *)ud_referenceProblemsIn:(id<UDDeclWorld>)world;
@end

@interface UDFXAction (UDReferences)
/// What the engine does not find of what it uses (its material, model,
/// entityDef, sound, or the earlier action it uses, of @a earlier), nil
/// where it finds it.
- (nullable NSString *)ud_referenceProblemIn:(id<UDDeclWorld>)world after:(NSArray<UDFXAction *> *)earlier;
@end

@interface UDDeclMaterial (UDReferences)
/// Whether the engine finds a material @a name in @a world (FindMaterial):
/// its own ("_default", "_white" …), a decl, or an image of its name (the
/// engine makes a material of it).
+ (BOOL)ud_existsNamed:(NSString *)name in:(id<UDDeclWorld>)world;
@end

@interface UDMaterialParser (UDReferences)
/// idImage::ActuallyLoadImage's "Couldn't load image", for each of its
/// stages' images (2D: not a cube map's) that @a world's file system has
/// not, at the stage's place in the text (list "stages", its row).
- (NSArray<UDDeclReferenceProblem *> *)ud_imageProblemsIn:(id<UDDeclWorld>)world;
@end

NS_ASSUME_NONNULL_END

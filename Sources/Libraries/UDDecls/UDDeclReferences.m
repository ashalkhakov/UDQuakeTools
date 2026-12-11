/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclReferences.m — each decl's references, looked up as the engine's
 * loaders look them up.
 */

#import "UDDeclReferences.h"
#import "idDeclManager.h"
#import "idFileSystem.h"
#import "UDImageProgram.h"

@implementation UDDeclReferenceProblem

- (instancetype)initWithMessage:(NSString *)message isError:(BOOL)isError near:(NSString *)near
                           list:(NSString *)list row:(NSUInteger)row object:(id)object {
    self = [super init];
    if (self) {
        _message = [message copy];
        _isError = isError;
        _near = [near copy];
        _list = [list copy];
        _row = row;
        _object = object;
    }
    return self;
}

- (NSString *)description {
    return self.message;
}

@end

/// A warning near @a near, at @a row of @a list.
static UDDeclReferenceProblem *UDWarning(NSString *message, NSString *near, NSString *list, NSUInteger row) {
    return [[UDDeclReferenceProblem alloc] initWithMessage:message isError:NO near:near list:list row:row object:nil];
}

static UDDeclReferenceProblem *UDError(NSString *message, NSString *near, NSString *list, NSUInteger row) {
    return [[UDDeclReferenceProblem alloc] initWithMessage:message isError:YES near:near list:list row:row object:nil];
}

static BOOL UDHasDecl(id<UDDeclWorld> world, declType_t type, NSString *name) {
    return [world.declManager findDeclWithoutParsing:type name:name makeDefault:NO] != nil;
}

static BOOL UDHasFile(id<UDDeclWorld> world, NSString *path) {
    return [world.fileSystem readFile:path buffer:NULL timestamp:NULL error:NULL] >= 0;
}

/// Whether @a names has @a name, as the engine finds one by Icmp.
static BOOL UDHasName(NSArray<NSString *> *names, NSString *name) {
    for (NSString *other in names) {
        if ([other caseInsensitiveCompare:name] == NSOrderedSame) return YES;
    }
    return NO;
}

/// What the engine makes of a material it does not find.
static NSString *UDNoMaterial(NSString *material) {
    return [NSString stringWithFormat:@"Material “%@” is neither a decl nor an image: the engine makes it a default material", material];
}

@implementation UDDeclBase (UDReferences)

- (NSArray<UDDeclReferenceProblem *> *)ud_referenceProblemsIn:(id<UDDeclWorld>)world {
    return @[];
}

@end

@implementation UDDeclMaterial (UDReferences)

+ (BOOL)ud_existsNamed:(NSString *)name in:(id<UDDeclWorld>)world {
    if ([name hasPrefix:@"_"]) return YES;
    if (UDHasDecl(world, DECL_MATERIAL, name)) return YES;
    NSString *base = name.pathExtension.length > 0 ? name.stringByDeletingPathExtension : name;
    for (NSString *extension in @[@"tga", @"png", @"jpg", @"dds"]) {
        if (UDHasFile(world, [base stringByAppendingPathExtension:extension])) return YES;
    }
    return NO;
}

@end

#pragma mark - Sound shaders

@implementation UDDeclSound (UDReferences)

/// idSoundSample::GetNewTimeStamp: the sample, or the .ogg of its name.
static BOOL UDSampleExists(id<UDDeclWorld> world, NSString *path) {
    if (path.pathExtension.length > 0 && UDHasFile(world, path)) return YES;
    return UDHasFile(world, [path.stringByDeletingPathExtension stringByAppendingPathExtension:@"ogg"]);
}

static void UDCheckSamples(id<UDDeclWorld> world, NSArray<UDSoundSample *> *samples, NSString *list,
                           NSMutableArray<UDDeclReferenceProblem *> *problems) {
    for (NSUInteger row = 0; row < samples.count; row++) {
        NSString *path = samples[row].path ?: @"";
        if (UDSampleExists(world, path)) continue;
        // idSoundSample::Load's MakeDefault.
        [problems addObject:UDWarning([NSString stringWithFormat:@"Couldn't load sound '%@' using default", path], path, list, row)];
    }
}

- (NSArray<UDDeclReferenceProblem *> *)ud_referenceProblemsIn:(id<UDDeclWorld>)world {
    NSMutableArray<UDDeclReferenceProblem *> *problems = [NSMutableArray array];
    UDCheckSamples(world, self.samples ?: @[], @"samples", problems);
    UDCheckSamples(world, self.leadins ?: @[], @"leadins", problems);
    // SOUND_MAX_LIST_WAVS: ParseShader keeps no more.
    if (self.samples.count > 32) {
        [problems addObject:UDWarning([NSString stringWithFormat:@"%lu samples: the engine plays the first 32", (unsigned long)self.samples.count],
                                      nil, nil, NSNotFound)];
    }
    // FindSound makes a shader of a name no decl defines: its .wav.
    NSString *alt = self.altSound;
    if (alt.length > 0 && !UDHasDecl(world, DECL_SOUND, alt)) {
        [problems addObject:UDWarning([NSString stringWithFormat:@"No sound shader '%@': the engine makes one of %@.wav", alt, alt],
                                      alt, @"altSound", NSNotFound)];
    }
    return problems;
}

@end

#pragma mark - Skins

@implementation UDDeclSkin (UDReferences)

- (NSArray<UDDeclReferenceProblem *> *)ud_referenceProblemsIn:(id<UDDeclWorld>)world {
    NSMutableArray<UDDeclReferenceProblem *> *problems = [NSMutableArray array];
    NSArray<UDSkinMapping *> *mappings = self.mappings ?: @[];
    for (NSUInteger row = 0; row < mappings.count; row++) {
        for (NSString *material in @[mappings[row].from ?: @"", mappings[row].to ?: @""]) {
            if ([material isEqualToString:@"*"] || [UDDeclMaterial ud_existsNamed:material in:world]) continue;
            [problems addObject:UDWarning(UDNoMaterial(material), material, @"mappings", row)];
        }
    }
    NSArray<UDSkinModel *> *models = self.associatedModels ?: @[];
    for (NSUInteger row = 0; row < models.count; row++) {
        // A file, by its extension: the engine picks a model's loader by it
        // (and a folder opens as a file on macOS).
        NSString *path = models[row].path ?: @"";
        if (path.pathExtension.length > 0 && ![path hasSuffix:@"/"] && UDHasFile(world, path)) continue;
        [problems addObject:UDError([NSString stringWithFormat:@"Model “%@” is not found", path], path, @"associatedModels", row)];
    }
    return problems;
}

@end

#pragma mark - Articulated figures

@implementation UDDeclAF (UDReferences)

/// idAF::Load's checks, and AddBody's and LoadConstraint's lookups.
- (NSArray<UDDeclReferenceProblem *> *)ud_referenceProblemsIn:(id<UDDeclWorld>)world {
    NSMutableArray<UDDeclReferenceProblem *> *problems = [NSMutableArray array];
    NSArray<UDAFBody *> *bodies = self.bodies ?: @[];
    if (bodies.count == 0 || ![bodies[0].jointName isEqualToString:@"origin"]) {
        [problems addObject:UDWarning(@"has no body which modifies the origin joint.", nil, @"bodies", NSNotFound)];
    }

    // The modelDef the figure is edited with; its mesh's joints.
    NSArray<NSString *> *joints = nil;
    NSString *model = self.model ?: @"";
    if (model.length == 0 || !UDHasDecl(world, DECL_MODELDEF, model)) {
        [problems addObject:UDWarning([NSString stringWithFormat:@"has no or defaulted modelDef '%@'", model],
                                      model.length > 0 ? model : nil, @"settings", NSNotFound)];
    } else {
        joints = [world jointNamesOfModelDef:model];
        if (joints == nil) {
            NSString *mesh = [world meshOfModelDef:model] ?: @"";
            [problems addObject:UDWarning([NSString stringWithFormat:@"has no or defaulted model '%@'", mesh], model, @"settings", NSNotFound)];
        }
    }

    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSUInteger row = 0; row < bodies.count; row++) {
        UDAFBody *body = bodies[row];
        [names addObject:body.name ?: @""];
        // idAnimator::GetJointHandle: by Icmp.
        if (joints != nil && !UDHasName(joints, body.jointName ?: @"")) {
            [problems addObject:UDError([NSString stringWithFormat:@"Body '%@' modifies unknown joint '%@'", body.name, body.jointName],
                                        [NSString stringWithFormat:@"\"%@\"", body.name], @"bodies", row)];
        }
    }

    NSArray<UDAFConstraint *> *constraints = self.constraints ?: @[];
    for (NSUInteger row = 0; row < constraints.count; row++) {
        UDAFConstraint *constraint = constraints[row];
        NSString *quoted = [NSString stringWithFormat:@"\"%@\"", constraint.name];
        // GetBody gives NULL for a name no body has: no body 1, the world for body 2.
        if (!UDHasName(names, constraint.body1 ?: @"")) {
            [problems addObject:UDError([NSString stringWithFormat:@"Constraint '%@' has no body 1: no body '%@'", constraint.name, constraint.body1],
                                        quoted, @"constraints", row)];
        }
        if (!UDHasName(names, constraint.body2 ?: @"") && [constraint.body2 caseInsensitiveCompare:@"world"] != NSOrderedSame) {
            [problems addObject:UDWarning([NSString stringWithFormat:@"Constraint '%@' binds to the world: no body '%@'", constraint.name, constraint.body2],
                                          quoted, @"constraints", row)];
        }
    }
    return problems;
}

@end

#pragma mark - Particles

@implementation UDDeclParticle (UDReferences)

- (NSArray<UDDeclReferenceProblem *> *)ud_referenceProblemsIn:(id<UDDeclWorld>)world {
    NSMutableArray<UDDeclReferenceProblem *> *problems = [NSMutableArray array];
    NSArray<UDParticleStage *> *stages = self.stages ?: @[];
    for (NSUInteger row = 0; row < stages.count; row++) {
        UDParticleStage *stage = stages[row];
        NSString *material = stage.material ?: @"";
        if (![UDDeclMaterial ud_existsNamed:material in:world]) {
            [problems addObject:UDWarning([NSString stringWithFormat:@"Stage %lu: material \u201C%@\u201D is neither a decl nor an image: "
                                           @"the engine makes it a default material", (unsigned long)row, material], material, @"stages", row)];
        }
        // ParseParametric's FindType( DECL_TABLE, token, false ): no table, from and to 0.
        for (NSString *prefix in @[@"speed", @"rotation", @"size", @"aspect"]) {
            NSString *table = [stage valueForKey:[prefix stringByAppendingString:@"Table"]];
            if (table.length == 0 || UDHasDecl(world, DECL_TABLE, table)) continue;
            [problems addObject:UDWarning([NSString stringWithFormat:@"Stage %lu: no table “%@” for its %@: the engine takes it as 0",
                                           (unsigned long)row, table, prefix], table, @"stages", row)];
        }
    }
    return problems;
}

@end

#pragma mark - FX

@implementation UDFXAction (UDReferences)

/// idRenderModelManagerLocal::GetModel's loaders, by extension.
static NSString *UDModelProblem(id<UDDeclWorld> world, NSString *path) {
    if ([path hasPrefix:@"_"]) return nil;                         // its own, "_default"
    NSString *extension = path.pathExtension.lowercaseString;
    if ([@[@"ase", @"lwo", @"flt", @"ma", @"md5mesh", @"md3"] containsObject:extension]) {
        return UDHasFile(world, path) ? nil : [NSString stringWithFormat:@"Model “%@” is not found", path];
    }
    if ([extension isEqualToString:@"prt"]) {
        // idRenderModelPrt::InitFromFile: the particle decl of its name.
        return UDHasDecl(world, DECL_PARTICLE, path) ? nil : [NSString stringWithFormat:@"No particle “%@”", path];
    }
    if ([extension isEqualToString:@"liquid"]) {
        return nil;
    }
    if (extension.length > 0) {
        return [NSString stringWithFormat:@"unknown model type '%@'", path];
    }
    return [NSString stringWithFormat:@"Model “%@” has no extension: the engine makes it a default model", path];
}

/// What the engine does not find of what it uses, @a earlier the actions
/// before it; nil where it finds it.
- (NSString *)ud_referenceProblemIn:(id<UDDeclWorld>)world after:(NSArray<UDFXAction *> *)earlier {
    NSString *kind = self.kind, *data = self.data ?: @"";
    if ([kind isEqualToString:@"light"] || [kind isEqualToString:@"attachlight"] || [kind isEqualToString:@"decal"]) {
        return [UDDeclMaterial ud_existsNamed:data in:world] ? nil : UDNoMaterial(data);
    }
    if ([kind isEqualToString:@"model"] || [kind isEqualToString:@"particle"] || [kind isEqualToString:@"attachentity"]) {
        return UDModelProblem(world, data);
    }
    if ([kind isEqualToString:@"launch"] || [kind isEqualToString:@"shockwave"]) {
        return UDHasDecl(world, DECL_ENTITYDEF, data) ? nil : [NSString stringWithFormat:@"No entityDef “%@”", data];
    }
    if ([kind isEqualToString:@"sound"]) {
        // FindSound makes a shader of a name no decl defines: its .wav.
        if (UDHasDecl(world, DECL_SOUND, data)) return nil;
        NSString *wav = data.pathExtension.length > 0 ? data : [data stringByAppendingPathExtension:@"wav"];
        NSString *ogg = [wav.stringByDeletingPathExtension stringByAppendingPathExtension:@"ogg"];
        return UDHasFile(world, wav) || UDHasFile(world, ogg) ? nil
            : [NSString stringWithFormat:@"No sound shader or sample “%@”", data];
    }
    if ([kind isEqualToString:@"uselight"] || [kind isEqualToString:@"usemodel"]) {
        // The sibling ParseSingleFXAction looks for: an earlier action by that name.
        for (UDFXAction *other in earlier) {
            if ([other.name caseInsensitiveCompare:data] == NSOrderedSame) return nil;
        }
        return [NSString stringWithFormat:@"No earlier action named “%@” to use", data];
    }
    return nil;
}

@end

@implementation UDDeclFX (UDReferences)

- (NSArray<UDDeclReferenceProblem *> *)ud_referenceProblemsIn:(id<UDDeclWorld>)world {
    NSMutableArray<UDDeclReferenceProblem *> *problems = [NSMutableArray array];
    NSArray<UDFXAction *> *actions = self.actions ?: @[];
    for (NSUInteger row = 0; row < actions.count; row++) {
        NSString *problem = [actions[row] ud_referenceProblemIn:world after:[actions subarrayWithRange:NSMakeRange(0, row)]];
        if (problem == nil) continue;
        [problems addObject:UDWarning([NSString stringWithFormat:@"Action %lu: %@", (unsigned long)row, problem],
                                      actions[row].data ?: @"", @"actions", row)];
    }
    return problems;
}

@end

#pragma mark - PDAs

@implementation UDDeclPDA (UDReferences)

/// A child the PDA names but no decl defines: not one added here and not
/// saved yet, nor one the decl manager has.
- (NSArray<UDDeclReferenceProblem *> *)ud_referenceProblemsIn:(id<UDDeclWorld>)world {
    idDeclManager *declManager = world.declManager;
    if (declManager == nil) return @[];
    NSMutableArray<UDDeclReferenceProblem *> *problems = [NSMutableArray array];
    NSArray<NSArray<NSString *> *> *lists = @[ @[@"emails", @"email", @"Email"], @[@"audios", @"audio", @"Audio log"],
                                               @[@"videos", @"video", @"Video"] ];
    for (NSArray<NSString *> *list in lists) {
        declType_t type = [declManager declTypeFromName:list[1]];
        for (UDDeclBase *child in [self valueForKey:list[0]]) {
            if (child.objectID.isTemporaryID) continue;
            // A decl no file defines has no values: its name is in its ID.
            NSString *name = [(NSIncrementalStore *)child.objectID.persistentStore referenceObjectForObjectID:child.objectID];
            if (![name isKindOfClass:[NSString class]] || name.length == 0) continue;
            if ([declManager declByName:name type:type forceParse:NO error:NULL] != nil) continue;
            [problems addObject:[[UDDeclReferenceProblem alloc]
                initWithMessage:[NSString stringWithFormat:@"%@ “%@” is not defined", list[2], name] isError:YES
                           near:[NSString stringWithFormat:@"\"%@\"", name] list:list[0] row:NSNotFound object:child]];
        }
    }
    return problems;
}

@end

#pragma mark - EntityDefs

@implementation UDDeclEntityDef (UDReferences)

/// idDeclEntityDef::Parse's warnings: an entityDef it inherits that none
/// is, a key set twice.
- (NSArray<UDDeclReferenceProblem *> *)ud_referenceProblemsIn:(id<UDDeclWorld>)world {
    NSMutableArray<UDDeclReferenceProblem *> *problems = [NSMutableArray array];
    NSArray<NSString *> *unknown = nil;
    [self ud_inheritedKeyValuesUnknown:&unknown];
    for (NSString *name in unknown) {
        [problems addObject:UDWarning([NSString stringWithFormat:@"Unknown entityDef '%@' inherited by '%@'", name, self.name],
                                      name, @"inherit", NSNotFound)];
    }
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (UDEntityKeyValue *pair in self.keyValues ?: @[]) {
        NSString *lower = pair.key.lowercaseString ?: @"";
        if (![seen containsObject:lower]) {
            [seen addObject:lower];
            continue;
        }
        [problems addObject:[[UDDeclReferenceProblem alloc] initWithMessage:[NSString stringWithFormat:@"'%@' already defined", pair.key]
            isError:NO near:[NSString stringWithFormat:@"\"%@\"", pair.key] list:@"keyValues" row:NSNotFound object:pair]];
    }
    return problems;
}

@end

#pragma mark - Materials

@implementation UDMaterialParser (UDReferences)

- (NSArray<UDDeclReferenceProblem *> *)ud_imageProblemsIn:(id<UDDeclWorld>)world {
    NSMutableArray<UDDeclReferenceProblem *> *problems = [NSMutableArray array];
    for (UDMaterialStageInfo *stage in self.stages) {
        if (stage.imageName.length == 0 || stage.textIndex < 0 || stage.cubeMap != UDCubeFiles2D) continue;
        if ([UDImageProgram imageExistsNamed:stage.imageName fileSystem:world.fileSystem]) continue;
        [problems addObject:UDWarning([NSString stringWithFormat:@"Couldn't load image: %@", [UDImageProgram imageNameFromName:stage.imageName]],
                                      stage.imageName, @"stages", (NSUInteger)stage.textIndex)];
    }
    return problems;
}

@end

/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclEntityDef.h — entityDefs and mapDefs (idDeclEntityDef).
 */

#import "UDDeclElement.h"

NS_ASSUME_NONNULL_BEGIN

/// What a spawnArg's value is: the entry it takes.
typedef NS_ENUM(NSInteger, UDSpawnArgType) {
    UDSpawnArgText,
    UDSpawnArgNumber,
    UDSpawnArgInteger,
    UDSpawnArgVector,       // "x y z"
    UDSpawnArgBool,         // "1" or "0"
    UDSpawnArgColor,        // "r g b", 0 to 1
    UDSpawnArgReference,    // a name, picked
};

/// What a reference spawnArg names: a decl (of a type), a material, a
/// modelDef or a model file, a GUI.
typedef NS_ENUM(NSInteger, UDSpawnArgNames) {
    UDSpawnArgNamesDecl,
    UDSpawnArgNamesMaterial,
    UDSpawnArgNamesEntityModel,
    UDSpawnArgNamesGui,
};

/// One of an entityDef's key/value pairs (a spawnArg).
@interface UDEntityKeyValue : UDDeclElement
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *value;
+ (instancetype)keyValueWithKey:(NSString *)key value:(NSString *)value;
@end

/// An inherited pair: the key/value, and the entityDef it comes from.
@interface UDInheritedKeyValue : NSObject
@property (nonatomic, readonly, copy) NSString *key;
@property (nonatomic, readonly, copy) NSString *value;
@property (nonatomic, readonly, copy) NSString *from;
@end

/// An entityDef (and a mapDef, which the engine parses as one): its own
/// key/value pairs, in order, as idDeclEntityDef::Parse reads them before it
/// merges in what it inherits. TRANSIENT, as a table's values are.
@interface UDDeclEntityDef : UDDeclBase
@property (nonatomic, copy, nullable) NSArray<UDEntityKeyValue *> *keyValues;

/// The "inherit" pair's value, or nil; setting it sets, adds (first) or,
/// with nil or "", removes that pair.
@property (nonatomic, copy, nullable) NSString *inherit;

/// What it inherits and does not set itself, as idDeclEntityDef::Parse
/// merges it (each "inherit…" key's entityDef, its own inheritance
/// resolved, filling in the keys not yet set), from the decls in its
/// context. @a unknown gets the inherited names no entityDef has.
- (NSArray<UDInheritedKeyValue *> *)ud_inheritedKeyValuesUnknown:(NSArray<NSString *> * _Nullable * _Nullable)unknown;

/// The spawnArgs' help, from the editor_* keys of the decl and what it
/// inherits, as Radiant's EClass_InitFromDict reads them: the entity's
/// editor_usage, and each key's editor_var (editor_int, editor_bool, ...).
- (nullable NSString *)ud_usage;
- (nullable NSString *)ud_helpForKey:(NSString *)key;
/// The type the editor_* key that gives @a key's help names: "var",
/// "int", "float", "bool", "color", "mat", "model", "gui" or "snd"; nil
/// for none.
- (nullable NSString *)ud_editorTypeForKey:(NSString *)key;

/// What a spawnArg @a key of value @a value is: the editor_* key's type
/// (@a editorType) where it has one, else the key's name (…color, snd_,
/// model, def_, mtr_, skin, gui, fx, smoke_ …), else what its value looks
/// like. A reference's @a names and @a declType (-1 for none): what it
/// names.
+ (UDSpawnArgType)ud_typeOfKey:(NSString *)key value:(nullable NSString *)value editorType:(nullable NSString *)editorType
                         names:(nullable UDSpawnArgNames *)names declType:(nullable int *)declType;
/// The same of its own pair @a pair, its editor_* key's type its help's.
- (UDSpawnArgType)ud_typeOfPair:(UDEntityKeyValue *)pair names:(nullable UDSpawnArgNames *)names declType:(nullable int *)declType;
/// Whether @a text, trimmed, is one number (a whole one, with @a integer).
+ (BOOL)ud_isNumber:(NSString *)text integer:(BOOL)integer;
/// @a value's numbers, split at blanks, where it is @a count numbers; nil
/// where it is not.
+ (nullable NSArray<NSString *> *)ud_numbersOfValue:(NSString *)value count:(NSUInteger)count;
/// A colour's value ("r g b") as the retail defs write one: each channel
/// with no more digits than it needs, up to four.
+ (NSString *)ud_colorValueOfRed:(double)red green:(double)green blue:(double)blue;
@end

@interface UDDeclMapDef : UDDeclEntityDef
@end

NS_ASSUME_NONNULL_END

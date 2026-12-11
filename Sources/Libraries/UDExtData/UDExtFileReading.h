/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDExtFileReading.h — not public: what the kinds' readers (ParseParms,
 * ported) share with the file: a block being read, its entries noted from
 * the tokens the reader read for them.
 */

#import "UDExtFile.h"
#import "UDExtReader.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDExtBlock ()
@property (nonatomic, readwrite) UDConfigToken *nameToken;
@property (nonatomic, readwrite, copy) NSString *name;
@property (nonatomic, readwrite, nullable) UDConfigToken *openToken;
@property (nonatomic, readwrite, nullable) UDConfigToken *closeToken;
@property (nonatomic, readwrite) NSArray<UDExtEntry *> *entries;
@property (nonatomic, readwrite) NSRange range;
@property (nonatomic, readwrite) BOOL isValid;
@end

/// A block as its reader reads it.
@interface UDExtBlockBuilder : NSObject
- (instancetype)initWithNameToken:(UDConfigToken *)nameToken reader:(UDExtReader *)reader;
@property (nonatomic, readonly) UDConfigToken *nameToken;
/// Its name as the game wants it (the NPC's, the saber's …).
@property (nonatomic, readonly) const char *name;
/// Its name where it is not its name token's (weapons.dat's and
/// items.dat's: a key's value).
@property (nonatomic, copy, nullable) NSString *blockName;
@property (nonatomic, readonly) UDExtReader *reader;
@property (nonatomic, nullable) UDConfigToken *openToken;
@property (nonatomic, nullable) UDConfigToken *closeToken;
/// What its ParseParms returned.
@property (nonatomic) BOOL valid;
/// The tokens read so far: an entry's first is its key.
@property (nonatomic, readonly) NSUInteger mark;
/// The token read since @a mark, where it is a brace: the block's.
- (void)noteBrace:(NSUInteger)mark;
/// An entry of the tokens read since @a mark (its key's, its values'),
/// @a key what it is.
- (void)addEntrySince:(NSUInteger)mark key:(nullable UDExtKey *)key;
- (UDExtBlock *)blockEndingAt:(NSUInteger)end;
@end

@interface UDExtFile (UDExtReading)
- (BOOL)_readVehicle:(UDExtBlockBuilder *)block from:(const char *)p;
- (BOOL)_readVehicleWeapon:(UDExtBlockBuilder *)block from:(const char *)p;
- (BOOL)_readSaber:(UDExtBlockBuilder *)block from:(const char *)p;
- (BOOL)_readNPC:(UDExtBlockBuilder *)block from:(const char *)p;
/// weapons.dat's or items.dat's blocks, the file's.
- (void)_readDat;
- (void)_setBlocks:(NSArray<UDExtBlock *> *)blocks problems:(NSArray<UDConfigProblem *> *)problems;
@end

/// The keys of @a kind, all games'.
NSArray<UDExtKey *> *UDExtAllKeys(UDExtKind kind);
UDExtKey *UDExtMakeKey(NSString *name, NSArray<NSNumber *> *valueKinds, NSString *summary, UDExtGame games,
                       NSArray<NSString *> *_Nullable names);
/// The names a value of @a kind is one of in @a game, nil for any.
NSArray<NSString *> *_Nullable UDExtNamesOfValueKind(UDExtValueKind kind, UDExtGame game);
/// The sabers' keys (the keyword tables of WP_SaberParseParms).
NSArray<UDExtKey *> *UDExtSaberKeys(void);
/// The NPCs' keys (NPC_ParseParms' branches, the force powers).
NSArray<UDExtKey *> *UDExtNPCKeys(void);
/// weapons.dat's keys (WpnParms), or items.dat's (ItemParms).
NSArray<UDExtKey *> *UDExtDatKeys(BOOL items);
/// The vehicles' keys (vehicleFields), or the vehicle weapons'
/// (vehWeaponFields).
NSArray<UDExtKey *> *UDExtVehicleKeys(BOOL weapons);

NS_ASSUME_NONNULL_END

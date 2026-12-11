/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDSiegeFile.h — a siege file of Jedi Academy's multiplayer as it reads
 * one: a class (ext_data/Siege/Classes/*.scl), a team
 * (ext_data/Siege/Teams/*.team) or a map's (maps/*.siege).
 *
 * The game does not read these from the start to the end: it asks for a
 * group by its name (BG_SiegeGetValueGroup: the text between its braces,
 * tabs made spaces) and for a key's value in one (BG_SiegeGetPairedValue:
 * the word after it, or what is in quotes), each a scan of the text. A
 * file here is what those scans find: its groups and their pairs, a
 * group's within it, as BG_SiegeGetPairedValue passes over them, each key
 * with the value asking for it gets (which may be on a line after it: the
 * scan for another key takes that for a key, not one here). Its problems are what the game's own asking says
 * (BG_SiegeParseClassFile, BG_SiegeParseTeamFile, InitSiegeMode's): its
 * scans' errors, which stop the game, and its readers'.
 */

#import <Foundation/Foundation.h>
#import "UDConfigText.h"
#import "UDExtFile.h"

NS_ASSUME_NONNULL_BEGIN

/// What a siege file is, by where the game looks for it.
typedef NS_ENUM(NSInteger, UDSiegeKind) {
    UDSiegeKindNone,
    UDSiegeKindClass,           // ext_data/Siege/Classes/*.scl (BG_SiegeLoadClasses)
    UDSiegeKindTeam,            // ext_data/Siege/Teams/*.team (BG_SiegeLoadTeams)
    UDSiegeKindMap,             // maps/<map>.siege (InitSiegeMode, CG_InitSiegeMode)
};

/// What a group is to the game, by where it is and its name.
typedef NS_ENUM(NSInteger, UDSiegeRole) {
    UDSiegeRoleFile,            // the file's own pairs, outside any group
    UDSiegeRoleClassInfo,       // a class's ClassInfo
    UDSiegeRoleTeamClasses,     // a team's Classes: class1, class2 …
    UDSiegeRoleMapTeams,        // a map's Teams: team1, team2
    UDSiegeRoleMapTeam,         // a map's team, named by Teams' team1 or team2
    UDSiegeRoleObjective,       // a team's Objective1, Objective2 …
    UDSiegeRoleOther,           // one the game does not ask for
};

/// A key and its value as BG_SiegeGetPairedValue finds them.
@interface UDSiegePair : NSObject
@property (nonatomic, readonly) UDConfigToken *keyToken;
/// The value as the file has it (its quotes with it), nil where the file
/// ends before one.
@property (nonatomic, readonly, nullable) UDConfigToken *valueToken;
/// What the game makes of it (no quotes), "" for none.
@property (nonatomic, readonly, copy) NSString *value;
/// What it is, nil where the game does not ask for it there.
@property (nonatomic, readonly, nullable) UDExtKey *key;
@end

/// A group: its name, its braces, its pairs and the groups in it.
@interface UDSiegeGroup : NSObject
/// Its name, nil for the file's own.
@property (nonatomic, readonly, nullable) UDConfigToken *nameToken;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly) UDSiegeRole role;
@property (nonatomic, readonly, nullable) UDConfigToken *openToken;
/// Its '}', nil where the file ends in it.
@property (nonatomic, readonly, nullable) UDConfigToken *closeToken;
@property (nonatomic, readonly) NSArray<UDSiegePair *> *pairs;
@property (nonatomic, readonly) NSArray<UDSiegeGroup *> *groups;
/// From its name to its '}' (the whole text for the file's).
@property (nonatomic, readonly) NSRange range;
/// The first pair of @a key (case ignored), as the game finds it.
- (nullable UDSiegePair *)pairNamed:(NSString *)key;
/// The first group named @a name (case ignored).
- (nullable UDSiegeGroup *)groupNamed:(NSString *)name;
@end

@interface UDSiegeFile : NSObject

/// The kind of the file at @a path (where the game looks for it, its
/// extension), UDSiegeKindNone for none.
+ (UDSiegeKind)kindOfPath:(NSString *)path;
/// The keys the game asks for in a group of @a role in a file of @a kind.
+ (NSArray<UDExtKey *> *)keysOfRole:(UDSiegeRole)role kind:(UDSiegeKind)kind;
/// @a text (the file named @a name, a @a kind's) as the game reads it.
+ (instancetype)fileOfText:(NSData *)text kind:(UDSiegeKind)kind name:(NSString *)name;

@property (nonatomic, readonly) UDSiegeKind kind;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSData *text;
/// Whether the game reads it at all: it passes over a class file of 4096
/// bytes or more, a team file of 2048, a map's of 16384, saying nothing.
@property (nonatomic, readonly, getter=isRead) BOOL read;
/// The file's own group: its pairs, and its groups.
@property (nonatomic, readonly) UDSiegeGroup *file;
/// What the game printed, or stopped with, asking for what it reads.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;

@end

NS_ASSUME_NONNULL_END

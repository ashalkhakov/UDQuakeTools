/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * rvGEScript.h — a window's scripts as statements, not text (not the
 * engine's: its editor edited them as text, GEItemScriptsDlg). A script
 * (an event's braced section, as the window wrapper keeps it) is read as
 * idWindow::ParseScript and idGuiScript::Parse read it: commands of
 * idGuiScript's command list with their parameters, and if, its condition
 * and its blocks; and written back as the engine's GUIs write them.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// One statement: a command and its parameters, or an if.
@interface rvGEScriptStatement : NSObject <NSCopying>

/// A command made new: its parameters as many as it needs, empty.
+ (instancetype)statementWithCommand:(NSString *)command;

/// The command (set, transition, …) as the command list names it, or "if".
@property (nonatomic, copy) NSString *command;
/// Its parameters, as the script writes them inside their quotes (a
/// string's escapes, \n and \", kept).
@property (nonatomic, strong) NSMutableArray<NSString *> *arguments;
/// An if's condition (an expression's text), its statements, and its else
/// block's (nil when it has none).
@property (nonatomic, copy) NSString *condition;
@property (nonatomic, strong) NSMutableArray<rvGEScriptStatement *> *statements;
@property (nonatomic, strong, nullable) NSMutableArray<rvGEScriptStatement *> *elseStatements;
@property (nonatomic, readonly) BOOL isIf;

/// The statement on one line, as the script would have it (an if: its
/// condition only).
- (NSString *)summary;

/// (not the engine's) Its parameters by the rows an editor shows them in,
/// one a parameter name: resetTime's one is its time (the Time row, the
/// Window one empty).
- (NSArray<NSString *> *)shownArguments;
/// How many parameter rows it shows: as many as it has names for or has
/// (a set of "cmd" one more, for the next); none for an if.
- (NSUInteger)shownArgumentCount;
/// The parameters as the rows have them: the empty ones it may go without
/// taken off the end (resetTime's empty window too); whether they changed.
- (BOOL)setShownArguments:(NSArray<NSString *> *)shown;
/// An if's condition as edited (trimmed; "1" when empty); whether it changed.
- (BOOL)setEditedCondition:(NSString *)condition;
/// Whether an else may be added (an if without one), and added.
- (BOOL)canAddElse;
- (BOOL)addElse;

/// @a statement taken out of @a from (at its place) and put in @a to at
/// @a index (as the list was before it went); NO, and nothing moved, when
/// it is not in @a from or would stay where it is.
+ (BOOL)moveStatement:(rvGEScriptStatement *)statement from:(NSMutableArray<rvGEScriptStatement *> *)from
                   to:(NSMutableArray<rvGEScriptStatement *> *)to index:(NSInteger)index;

@end

/// The language: its commands, their parameters, its events; reading and
/// writing a script.
@interface rvGEScript : NSObject

/// @a text (a braced section) as statements; nil, and why in @a message,
/// when it does not read.
+ (nullable NSMutableArray<rvGEScriptStatement *> *)statementsFromText:(NSString *)text
                                                               message:(NSString *_Nullable *_Nullable)message;
/// The statements as a braced section, a tab each level in.
+ (NSString *)textFromStatements:(NSArray<rvGEScriptStatement *> *)statements;

/// idGuiScript's command list's names, then "if".
+ (NSArray<NSString *> *)commands;
/// What each of a command's parameters is (the ones it may go without
/// last), and how many it needs at least.
+ (NSArray<NSString *> *)parameterNamesOf:(NSString *)command;
+ (NSInteger)minimumParametersOf:(NSString *)command;
/// What the command does, and each parameter (by its index).
+ (NSString *)helpOf:(NSString *)command;
+ (NSString *)helpOf:(NSString *)command parameter:(NSInteger)index;

/// The events a window has scripts for (idWindow's script names, onTime,
/// onNamedEvent), and what each is.
+ (NSArray<NSString *> *)events;
+ (NSString *)helpOfEvent:(NSString *)event;
/// A script's key (as the wrapper keeps it: "onTime 500") made of an event
/// and its parameter, and taken apart.
+ (NSString *)keyOfEvent:(NSString *)event parameter:(nullable NSString *)parameter;
+ (NSString *)eventOfKey:(NSString *)key;
+ (nullable NSString *)parameterOfKey:(NSString *)key;
/// (not the engine's) What an event's parameter is: "Time" (onTime),
/// "Name" (onNamedEvent), nil when it takes none.
+ (nullable NSString *)parameterNameOfEvent:(NSString *)event;
/// The key of @a event with @a parameter as entered: a time not above 0 is
/// 0, an empty name event1, an event without one none.
+ (NSString *)keyOfEvent:(NSString *)event enteredParameter:(nullable NSString *)parameter;
/// (not the engine's) What a command's parameter names, for a picker:
/// "window", "variable", "sound", or nil (a value, a time).
+ (nullable NSString *)namesKindOf:(NSString *)command parameter:(NSInteger)index;
/// The variables every window has that scripts set (@a transition: that
/// transitions move).
+ (NSArray<NSString *> *)windowVariablesSet:(BOOL)transition;

/// A window's variables, as the wrapper keeps them ("definefloat\t\"name\""):
/// the kinds there are, a key made of a kind and a name, and taken apart.
+ (NSArray<NSString *> *)variableKinds;
+ (NSString *)keyOfVariableKind:(NSString *)kind name:(NSString *)name;
+ (NSString *)kindOfVariableKey:(NSString *)key;
+ (NSString *)nameOfVariableKey:(NSString *)key;

@end

NS_ASSUME_NONNULL_END

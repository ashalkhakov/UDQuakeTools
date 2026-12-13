/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuSource.h — a menu file as its game reads it. Team Arena, RTCW and
 * Jedi Academy's multiplayer read it with botlib's precompiler
 * (trap_PC_LoadSource, trap_PC_ReadToken), which is idParser's ancestor, so
 * idParser reads it here (its #include and #define; the dialect's global
 * defines read first where the UI has them); and ui_shared.c's PC_
 * functions over it (PC_Float_Parse, PC_Script_Parse, …), with
 * PC_SourceError's messages kept as problems. Jedi Academy's single player
 * reads it a word at a time instead (UD_COM_ParseExt's words; a number the
 * next word on the line, as atoi or atof converts it), every message a
 * warning (docs/specs/jka/menus.md, section c). The same methods read
 * either way, as the dialect says.
 * Not in the engine: where in the file the keywords it reads are, for an
 * edit to change those alone.
 */

#import <Foundation/Foundation.h>
#import "UDMenuDefs.h"
#import "UDMenuDialect.h"
#import "idFileAccess.h"
#import "idToken.h"

NS_ASSUME_NONNULL_BEGIN

/// What PC_SourceError (an error) or PC_SourceWarning printed: the file
/// and line the parser was at.
@interface UDMenuProblem : NSObject
- (instancetype)initWithFile:(NSString *)file line:(NSInteger)line message:(NSString *)message isError:(BOOL)isError;
@property (nonatomic, readonly, copy) NSString *file;
@property (nonatomic, readonly) NSInteger line;         // 1-based
@property (nonatomic, readonly, copy) NSString *message;
@property (nonatomic, readonly) BOOL isError;
@end

/// A keyword of a menu or item as the file has it: from the keyword to the
/// end of the last token of what it read (its value, or the whole item).
@interface UDMenuKeyword : NSObject
- (instancetype)initWithKeyword:(NSString *)keyword range:(NSRange)range line:(NSInteger)line;
@property (nonatomic, readonly, copy) NSString *keyword;
/// Bytes of the file's text; an edit of the text moves it (UDMenuEditing).
@property (nonatomic) NSRange range;
@property (nonatomic, readonly) NSInteger line;
@end

@interface UDMenuSource : NSObject

/// trap_PC_LoadSource: @a path through @a fileSystem, read as @a dialect
/// reads it for @a module (the UI's with the dialect's global defines); nil
/// when not there.
- (nullable instancetype)initWithFile:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem
                              dialect:(UDMenuDialect *)dialect module:(UDMenuModule)module;
/// The same, of @a text (named @a path): a file being edited.
- (instancetype)initWithText:(NSData *)text name:(NSString *)path fileSystem:(nullable id<idFileSystemReading>)fileSystem
                     dialect:(UDMenuDialect *)dialect module:(UDMenuModule)module;
/// The UI's.
- (nullable instancetype)initWithFile:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem
                              dialect:(UDMenuDialect *)dialect;
- (instancetype)initWithText:(NSData *)text name:(NSString *)path fileSystem:(nullable id<idFileSystemReading>)fileSystem
                     dialect:(UDMenuDialect *)dialect;
/// Team Arena's.
- (nullable instancetype)initWithFile:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem;
- (instancetype)initWithText:(NSData *)text name:(NSString *)path fileSystem:(nullable id<idFileSystemReading>)fileSystem;

@property (nonatomic, readonly, copy) NSString *fileName;
@property (nonatomic, readonly) UDMenuDialect *dialect;
/// What it was read through (an #include's, DC->fileText's files), nil for none.
@property (nonatomic, readonly, nullable) id<idFileSystemReading> fileSystem;
/// Who reads it (the UI, the cgame): where a keyword's function is not the
/// same in both (Jedi Academy multiplayer's isSaber).
@property (nonatomic, readonly) UDMenuModule module;
/// What the parse printed, in order: shared with whoever gave it (a display
/// collects all its files').
@property (nonatomic, strong) NSMutableArray<UDMenuProblem *> *problems;

/// trap_PC_ReadToken: the next token, a string's quotes stripped; NO at
/// the end, @a token cleared then. (Read a word at a time, the next word
/// across line breaks, which ends at a blank alone: "{a" is one.)
- (BOOL)readToken:(idToken *)token;

/// Read a word at a time: the next word that is not empty, across line
/// breaks; else readToken:.
- (BOOL)readWord:(idToken *)token;

/// Read a word at a time: a number left on the line read and dropped (a
/// font's size, not used); nothing else read. Nothing with the precompiler.
- (void)skipNumberOnLine;

- (BOOL)parseFloat:(float *)f;                      // PC_Float_Parse
- (BOOL)parseColor:(float *)c;                      // PC_Color_Parse: 4 floats
- (BOOL)parseInt:(int *)i;                          // PC_Int_Parse
- (BOOL)parseRect:(UDMenuRect *)r;                  // PC_Rect_Parse
- (BOOL)parseString:(NSString *__strong _Nullable *_Nonnull)out;    // PC_String_Parse
- (BOOL)parseScript:(NSString *__strong _Nullable *_Nonnull)out;    // PC_Script_Parse
// (Strong out parameters: a menu's ivars are read into.)

/// PC_SourceError: an error at the parser's file and line.
- (void)error:(NSString *)format, ... NS_FORMAT_FUNCTION(1, 2);
/// A warning there (Com_Printf's yellow).
- (void)warning:(NSString *)format, ... NS_FORMAT_FUNCTION(1, 2);

/// Where in this file the last token read from it (not an #include's)
/// starts and ends; -1 before one.
@property (nonatomic, readonly) int tokenStart;
@property (nonatomic, readonly) int tokenEnd;
/// The line the parser is at in this file (or the #include it is in).
@property (nonatomic, readonly) int line;

@end

NS_ASSUME_NONNULL_END

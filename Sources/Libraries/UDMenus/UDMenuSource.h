/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuSource.h — a menu file as Team Arena reads it: botlib's precompiler
 * (trap_PC_LoadSource, trap_PC_ReadToken), which is idParser's ancestor, so
 * idParser reads it here (its #include and #define); and ui_shared.c's
 * PC_ functions over it (PC_Float_Parse, PC_Script_Parse, …), with
 * PC_SourceError's messages kept as problems. Not in the engine: where in
 * the file the keywords it reads are, for an edit to change those alone.
 */

#import <Foundation/Foundation.h>
#import "UDMenuDefs.h"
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

/// trap_PC_LoadSource: @a path through @a fileSystem; nil when not there.
- (nullable instancetype)initWithFile:(NSString *)path fileSystem:(id<idFileSystemReading>)fileSystem;
/// The same, of @a text (named @a path): a file being edited.
- (instancetype)initWithText:(NSData *)text name:(NSString *)path fileSystem:(nullable id<idFileSystemReading>)fileSystem;

@property (nonatomic, readonly, copy) NSString *fileName;
/// What the parse printed, in order: shared with whoever gave it (a display
/// collects all its files').
@property (nonatomic, strong) NSMutableArray<UDMenuProblem *> *problems;

/// trap_PC_ReadToken: the next token, a string's quotes stripped; NO at the
/// end. @a token is cleared then.
- (BOOL)readToken:(idToken *)token;

- (BOOL)parseFloat:(float *)f;                      // PC_Float_Parse
- (BOOL)parseColor:(float *)c;                      // PC_Color_Parse: 4 floats
- (BOOL)parseInt:(int *)i;                          // PC_Int_Parse
- (BOOL)parseRect:(UDMenuRect *)r;                  // PC_Rect_Parse
- (BOOL)parseString:(NSString *__strong _Nullable *_Nonnull)out;    // PC_String_Parse
- (BOOL)parseScript:(NSString *__strong _Nullable *_Nonnull)out;    // PC_Script_Parse
// (Strong out parameters: a menu's ivars are read into.)

/// PC_SourceError: an error at the parser's file and line.
- (void)error:(NSString *)format, ... NS_FORMAT_FUNCTION(1, 2);

/// Where in this file the last token read from it (not an #include's)
/// starts and ends; -1 before one.
@property (nonatomic, readonly) int tokenStart;
@property (nonatomic, readonly) int tokenEnd;
/// The line the parser is at in this file (or the #include it is in).
@property (nonatomic, readonly) int line;

@end

NS_ASSUME_NONNULL_END

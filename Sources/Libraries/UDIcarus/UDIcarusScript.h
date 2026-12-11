/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusScript.h — an ICARUS script (Jedi Academy's, scripts/…/NAME.txt)
 * compiled as IBIze compiles it: its tokenizer and its interpreter
 * (Tokenizer.cpp, Interpreter.cpp, OpenJK's codemp/icarus), ported, give
 * the blocks of the .IBI the game runs, and what IBIze prints of the first
 * error it stops at; and an .IBI made source again (not IBIze's: each
 * block written as the statement IBIze makes it of).
 *
 * IBIze's own main is not among the sources; it set the tokenizer up as the
 * interpreter needs it: its symbols the interpreter's ({ } < > ( ) = !),
 * no keywords, its flags none (# lines directives).
 */

#import <Foundation/Foundation.h>
#import "UDIcarusBlock.h"
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

/// A token of the text as the tokenizer reads it: its type (a
/// UDIcarusID: TK_STRING, TK_IDENTIFIER, a symbol …), its text (a
/// string's without its quotes), and its bytes in the text.
@interface UDIcarusToken : NSObject
@property (nonatomic, readonly) int type;
@property (nonatomic, readonly, copy) NSString *text;
@property (nonatomic, readonly) NSRange range;
@end

/// What IBIze makes of a text.
@interface UDIcarusCompilation : NSObject
/// The blocks it wrote, those before the error where it stopped.
@property (nonatomic, readonly) NSArray<UDIcarusBlock *> *blocks;
/// The .IBI where it compiled (Interpret gave 0); nil where it stopped.
@property (nonatomic, readonly, nullable) NSData *data;
/// What it printed: the interpreter's error (where it stopped, or where a
/// statement it reads on from failed), the tokenizer's ("Error -- 14 …").
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;
/// Interpret's answer: 0, or the block it stopped at (less than 0: after it).
@property (nonatomic, readonly) int badBlock;
@end

@interface UDIcarusScript : NSObject

/// @a text compiled as IBIze compiles it.
+ (UDIcarusCompilation *)compileText:(NSData *)text;

/// @a text's tokens as the tokenizer reads them, line ends among them.
+ (NSArray<UDIcarusToken *> *)tokensOfText:(NSData *)text;

@end

/// The source of compiled scripts (UDIcarusSource.m).
@interface UDIcarusScript (UDIcarusSource)

/// The source of an .IBI: each block as the statement IBIze makes it of
/// (affect, task, loop, if and else opening a { the block end closes), its
/// values written as they compile to the same bytes; nil, and why in @a
/// problem, where the game does not read it or a block is none IBIze writes.
+ (nullable NSString *)sourceOfData:(NSData *)data problem:(NSString *_Nullable *_Nullable)problem;
+ (nullable NSString *)sourceOfBlocks:(NSArray<UDIcarusBlock *> *)blocks problem:(NSString *_Nullable *_Nullable)problem;

/// Whether @a path (the game's) is a script's source: scripts/…/*.txt.
+ (BOOL)isSourcePath:(NSString *)path;
/// Whether @a path is a compiled script: *.ibi.
+ (BOOL)isCompiledPath:(NSString *)path;
/// Where IBIze writes @a source's .IBI: beside it, its extension .IBI.
+ (NSString *)compiledPathOfSource:(NSString *)source;

@end

NS_ASSUME_NONNULL_END

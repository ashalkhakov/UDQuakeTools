/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDIcarusScript.h — a Jedi Academy ICARUS script (scripts/…/NAME.txt)
 * compiled to the blocks of the .IBI the game runs, byte for byte as the
 * retail scripts were compiled, with the problem it stops at; and an .IBI
 * made source again (UDIcarusSource.m). docs/specs/jka/icarus.md says how.
 */

#import <Foundation/Foundation.h>
#import "UDIcarusBlock.h"
#import "UDConfigText.h"

NS_ASSUME_NONNULL_BEGIN

/// A token of the text: its type (TK_STRING, TK_IDENTIFIER, a symbol …),
/// its text (a string's without its quotes) and its bytes in the text.
@interface UDIcarusToken : NSObject
@property (nonatomic, readonly) int type;
@property (nonatomic, readonly, copy) NSString *text;
@property (nonatomic, readonly) NSRange range;
@end

/// What compiling a text gives.
@interface UDIcarusCompilation : NSObject
/// The blocks written: all of them, or those before it stopped.
@property (nonatomic, readonly) NSArray<UDIcarusBlock *> *blocks;
/// The .IBI where it compiled (badBlock 0); nil where it stopped.
@property (nonatomic, readonly, nullable) NSData *data;
/// Its errors, in the text's order: where it stopped, where a statement it
/// reads on from failed, what the tokenizer could not read.
@property (nonatomic, readonly) NSArray<UDConfigProblem *> *problems;
/// 0, or the statement it stopped in (its number from 1); less than 0 where
/// it stopped between statements, after that many.
@property (nonatomic, readonly) int badBlock;
@end

@interface UDIcarusScript : NSObject

/// @a text compiled.
+ (UDIcarusCompilation *)compileText:(NSData *)text;

/// @a text's tokens, line breaks among them.
+ (NSArray<UDIcarusToken *> *)tokensOfText:(NSData *)text;

@end

/// The source of compiled scripts (UDIcarusSource.m).
@interface UDIcarusScript (UDIcarusSource)

/// The source of an .IBI: each block as the statement that compiles to it
/// (affect, task, loop, if and else opening a { the block end closes), its
/// values written as they compile to the same bytes; nil, and why in @a
/// problem, where the game does not read it or a block is none compiled.
+ (nullable NSString *)sourceOfData:(NSData *)data problem:(NSString *_Nullable *_Nullable)problem;
+ (nullable NSString *)sourceOfBlocks:(NSArray<UDIcarusBlock *> *)blocks problem:(NSString *_Nullable *_Nullable)problem;

/// Whether @a path (the game's) is a script's source: scripts/…/*.txt.
+ (BOOL)isSourcePath:(NSString *)path;
/// Whether @a path is a compiled script: *.ibi.
+ (BOOL)isCompiledPath:(NSString *)path;
/// Where @a source's .IBI goes: beside it, its extension .IBI.
+ (NSString *)compiledPathOfSource:(NSString *)source;

@end

NS_ASSUME_NONNULL_END

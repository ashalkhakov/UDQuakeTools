/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclKeywordDecl.h — decls kept as their tokens, cut where their engine
 * parser cuts them: Doom 3's materials, idTech 3's shaders.
 */

#import "UDDeclBase.h"
#import "UDGame.h"
#import "idToken.h"

@class idLexer, idDeclManager, UDSourceTokens, UDSourceToken, UDDeclKeywordDecl, UDDeclTextProblem;

NS_ASSUME_NONNULL_BEGIN

#pragma mark - What a parse read, where

// A decl of these is its body's tokens as idLexer reads them, each with the
// whitespace and comments before it (UDSourceTokens): written back, the
// text as it was. What is what in them is its engine parser's to say (a
// port: UDMaterialParser, UDShaderParser), which notes each keyword it
// reads where it is (UDDeclTextRecorder): the tokens it reads for a keyword
// are that keyword's, a stage's braces and what is between them that
// stage's. An edit puts tokens in, changes them or takes them out; the rest
// stay as they were.

typedef NS_ENUM(NSInteger, UDDeclTextKind) {
    UDDeclTextKeyword,
    UDDeclTextStage,
    /// What the parse did not get through: the rest of the text, from the
    /// keyword it gave up on, as it is.
    UDDeclTextUnparsed,
};

/// A keyword the parse read from the text, where it is: from its token's
/// whitespace (idLexer's) to where the next one's begins; a stage's keywords
/// are its children.
@interface UDDeclTextNode : NSObject
@property (nonatomic, readonly) UDDeclTextKind kind;
/// The keyword token, as written.
@property (nonatomic, copy, readonly, nullable) NSString *keyword;
/// What the parse read for it: the token it keeps, when it says (a parser
/// sets it as it reads), else the text after the keyword.
@property (nonatomic, copy, nullable) NSString *value;
/// A stage's: its keywords; NO for a stage the parse gave up in (its
/// unparsed rest is its last child).
@property (nonatomic, copy, readonly, nullable) NSArray<UDDeclTextNode *> *children;
@property (nonatomic, readonly) BOOL closed;
/// Where in the text's UTF-8 bytes its leading begins (its keyword token's
/// whitespace, as idLexer has it); a stage's close brace's, -1 for none.
@property (nonatomic, readonly) NSInteger leadingStart;
@property (nonatomic, readonly) NSInteger closingStart;
@end

/// What a parser keeps of the text as it reads the body from @a lexer: the
/// keywords and stages, noted as it meets them (tokens of another lexer,
/// one it opened on something else, are not the text's).
@interface UDDeclTextRecorder : NSObject
- (instancetype)initWithText:(NSData *)text lexer:(idLexer *)lexer;
@property (nonatomic, readonly) idLexer *lexer;
/// A keyword (or a stage's open brace) just read, at the level the parse is
/// at; nil for another lexer's.
- (nullable UDDeclTextNode *)noteToken:(idToken *)token inLexer:(idLexer *)src kind:(UDDeclTextKind)kind;
/// A close brace just read: the open stage's, or the body's.
- (void)noteClose:(idToken *)token inLexer:(idLexer *)src;
/// The parse gave up: the keyword it was on, and the rest of the text to
/// the body's close brace, as it is.
- (void)noteUnparsedRest;
@property (nonatomic, readonly) BOOL bodyClosed;
/// The body's keywords and stages, each with what it read: when the parse
/// @a gaveUp (and noted its unparsed rest), to the text's last brace.
- (NSArray<UDDeclTextNode *> *)bodyGivingUp:(BOOL)gaveUp;
@end

#pragma mark - Keys

typedef NS_ENUM(NSInteger, UDDeclKeyKind) {
    /// its keyword's value, as the parse read it
    UDDeclKeyValue,
    /// the same, written in quotes
    UDDeclKeyQuotedValue,
    /// its keyword there or not
    UDDeclKeyFlag,
    /// which of its keywords is there (the first)
    UDDeclKeyOneOf,
    /// its keyword with its parameter (its keywords' second: "surfaceparm",
    /// "nodraw") there or not, of the keyword's others
    UDDeclKeyParameterFlag,
};

/// A value of a decl or stage, by KVC: which keywords it is.
@interface UDDeclKey : NSObject
+ (instancetype)keyWithKind:(UDDeclKeyKind)kind keywords:(NSArray<NSString *> *)keywords;
@property (nonatomic, readonly) UDDeclKeyKind kind;
@property (nonatomic, copy, readonly) NSArray<NSString *> *keywords;
@end

#pragma mark - The decls

/// One of a decl's stages, as the parse finds them in the text (a shortcut
/// keyword of the decl, such as a material's "diffusemap", is one). It is
/// its decl's: two of the same decl at the same place are equal. Its values
/// are its decl's stage keys; setting one is an edit of its decl's tokens.
@interface UDDeclKeywordStage : NSObject
+ (instancetype)stageOfDecl:(UDDeclKeywordDecl *)decl index:(NSUInteger)index;
@property (nonatomic, weak, readonly, nullable) UDDeclKeywordDecl *decl;
@property (nonatomic, readonly) NSUInteger index;
/// The shortcut keyword it is, nil for a braced stage.
@property (nonatomic, copy, readonly, nullable) NSString *shortcut;
/// Its text: "{ … }", or its shortcut keyword and what follows it.
@property (nonatomic, copy, readonly) NSString *text;
@end

/// Abstract: a decl kept as its tokens. A subclass says how its text is
/// read (its lexer flags, its parser's body) and what its keys are; its
/// entity has a transient "tokens" attribute.
@interface UDDeclKeywordDecl : UDDeclBase
/// Its body's tokens, from its open brace. TRANSIENT, as a table's values.
@property (nonatomic, strong, nullable) UDSourceTokens *tokens;
/// Its stages, in the text's order (of +ud_stageClass).
@property (nonatomic, readonly) NSArray<__kindof UDDeclKeywordStage *> *stages;

/// A stage, its text @a text ("{ … }" or a shortcut keyword and its
/// value), put in before stage @a index (after the last for the stages' count).
- (void)ud_insertStageText:(NSString *)text atIndex:(NSUInteger)index;
- (void)ud_removeStageAtIndex:(NSUInteger)index;
/// Stages @a index and @a otherIndex, each where the other was.
- (void)ud_exchangeStageAtIndex:(NSUInteger)index withStageAtIndex:(NSUInteger)otherIndex;
/// The stage at @a index put before row @a row (as a drop above it puts
/// it), a place at a time (MaterialDoc's MoveStage); where it is then,
/// NSNotFound where it does not move.
- (NSUInteger)ud_moveStageAtIndex:(NSUInteger)index toRow:(NSUInteger)row;

/// A stage's value, and setting it (an edit of the tokens).
- (nullable id)ud_valueOfStage:(NSUInteger)index forKey:(NSString *)key;
- (void)ud_setValue:(nullable id)value ofStage:(NSUInteger)index forKey:(NSString *)key;
- (NSString *)ud_textOfStage:(NSUInteger)index;
/// The shortcut keyword stage @a index is and what it read, nil for a braced one.
- (nullable NSString *)ud_shortcutOfStage:(NSUInteger)index value:(NSString * _Nullable * _Nullable)value;
/// A shortcut stage's value set: its tokens after its keyword.
- (void)ud_setShortcutValue:(NSString *)value ofStage:(NSUInteger)index;
/// Stage @a index's tokens put in its place as @a text instead (a shortcut
/// written out as the braced stage it stands for).
- (void)ud_replaceStage:(NSUInteger)index withText:(NSString *)text;

/// The keys a decl's and a stage's values are under.
+ (NSArray<NSString *> *)ud_declValueKeys;
+ (NSArray<NSString *> *)ud_stageValueKeys;

// What a subclass says.
/// Its parser's keys: the decl's, by KVC name.
+ (NSDictionary<NSString *, UDDeclKey *> *)ud_declKeys;
/// The stages'.
+ (NSDictionary<NSString *, UDDeclKey *> *)ud_stageKeys;
/// The decl keywords that are stages by themselves (lowercase); none.
+ (NSSet<NSString *> *)ud_shortcutKeywords;
/// How its text is tokenized (idLexer's flags) in @a game's files.
+ (int)ud_lexerFlagsForGame:(UDGameType)game;
/// The game its files are (its store's decl manager's settings'; unknown
/// without one).
- (UDGameType)ud_game;
/// What goes before a keyword put in: the decl's own, a stage's.
+ (NSString *)ud_keywordLeading;
+ (NSString *)ud_stageKeywordLeading;
/// The class its stages are.
+ (Class)ud_stageClass;
/// Its parser's reading of @a text (its body, from its open brace): the
/// keywords and stages it went through.
- (NSArray<UDDeclTextNode *> *)ud_bodyOfText:(NSString *)text;

// The codec, for a subclass's: its body's tokens, from its open brace (the
// decl manager keeps the header as the file has it), and back.
+ (nullable NSDictionary<NSString *, id> *)ud_tokensValuesFromText:(NSData *)data
                                                              name:(NSString *)name
                                                          fileName:(NSString *)fileName
                                                           lineNum:(int)lineNum
                                                        fileSystem:(nullable id)fileSystem
                                                             error:(NSError **)error;
+ (NSData *)ud_textOfTokensValues:(NSDictionary<NSString *, id> *)values defaultDefinition:(NSString *)defaultDefinition;
@end

NS_ASSUME_NONNULL_END

/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuWindow.h — Team Arena's windowDef_t (ioq3's code/ui/ui_shared.h),
 * what a menu and its items have alike: the menu's (UDMenu) and the item's
 * (UDMenuItem) are each one of these. Its fields are the engine's, public
 * as there; a shader's handle is its name here, registered where drawn.
 */

#import <Foundation/Foundation.h>
#import "UDMenuDefs.h"
#import "UDMenuSource.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDMenuWindow : NSObject {
@public
    UDMenuRect rect;                // client coord rectangle
    UDMenuRect rectClient;          // screen coord rectangle
    NSString *_Nullable name;
    NSString *_Nullable group;      // if it belongs to a group
    NSString *_Nullable cinematicName;
    int cinematic;                  // cinematic handle
    int style;
    int border;
    int ownerDraw;                  // ownerDraw style
    int ownerDrawFlags;             // show flags for ownerdraw items
    float borderSize;
    int flags;                      // visible, focus, mouseover, cursor
    UDMenuRect rectEffects;         // for various effects
    UDMenuRect rectEffects2;        // for various effects
    int offsetTime;                 // time based value for various effects
    int nextTime;                   // time next effect should cycle
    float foreColor[4];             // text color
    float backColor[4];             // border color
    float borderColor[4];           // border color
    float outlineColor[4];          // border color
    NSString *_Nullable background; // background asset: the shader's name
    // Jedi Academy single player's
    int delayTime;                      // time when delay expires
    NSString *_Nullable delayedScript;  // what is left of a script while delaying
}

/// Window_Init: a border of 1, white, no cinematic.
- (instancetype)init;

/// Not in the engine: the file it was read from, its text there (the
/// "menudef { … }" or "itemDef { … }", bytes), and its keywords' in order.
@property (nonatomic, copy, nullable) NSString *fileName;
@property (nonatomic) NSRange sourceRange;
@property (nonatomic, readonly) NSMutableArray<UDMenuKeyword *> *keywords;

/// Its keyword table in @a dialect (KeywordHash_Find's, Q_stricmp's case):
/// the method that reads @a keyword's value, NULL for none (a menu's, an
/// item's).
+ (nullable SEL)parserForKeyword:(const char *)keyword dialect:(UDMenuDialect *)dialect;
/// Not in the engine: its table's keywords in @a dialect, in the table's
/// order.
+ (NSArray<NSString *> *)keywordsOfDialect:(UDMenuDialect *)dialect;

/// Jedi Academy single player's names (a type, a style, an alignment): the
/// string read looked up by @a handle's dialect's @a lookUp (its
/// -…Named: method) into @a value; one it doesn't know is PC_ParseWarning's
/// @a warning (a format taking the name), @a value kept. NO only where no
/// string was read.
- (BOOL)parseName:(UDMenuSource *)handle into:(int *)value lookUp:(SEL)lookUp warning:(NSString *)warning;

/// The keyword just read (its token @a keyword at @a start) read on with
/// its table's method, noted where it is: NO where its method failed (an
/// error, or the dialect's warning, in @a failed's words). A keyword the
/// table lacks is printed in @a unknown's, skipped (YES).
- (BOOL)parseKeyword:(const char *)keyword start:(int)start line:(int)line from:(UDMenuSource *)src
         unknownFormat:(NSString *)unknown failedFormat:(NSString *)failed;

@end

NS_ASSUME_NONNULL_END

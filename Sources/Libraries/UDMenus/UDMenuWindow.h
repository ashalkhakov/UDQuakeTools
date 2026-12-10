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
}

/// Window_Init: a border of 1, white, no cinematic.
- (instancetype)init;

/// Not in the engine: the file it was read from, its text there (the
/// "menudef { … }" or "itemDef { … }", bytes), and its keywords' in order.
@property (nonatomic, copy, nullable) NSString *fileName;
@property (nonatomic) NSRange sourceRange;
@property (nonatomic, readonly) NSMutableArray<UDMenuKeyword *> *keywords;

/// Its keyword table (KeywordHash_Find's, Q_stricmp's case): the method
/// that reads @a keyword's value, NULL for none.
+ (nullable SEL)parseSelectorForKeyword:(const char *)keyword;
/// Not in the engine: its table's keywords, in the table's order (none
/// here; a menu's, an item's).
+ (NSArray<NSString *> *)keywordNames;

/// For a subclass's table: KeywordHash_Add's, a dictionary of @a pairs
/// ({keyword, method name}, ending in NULLs), its keywords lower-cased (the
/// lookup is Q_stricmp's); and KeywordHash_Find's, in it.
+ (NSDictionary<NSString *, NSString *> *)keywordTable:(const char *_Nullable const (*_Nonnull)[2])pairs;
+ (nullable SEL)selectorForKeyword:(const char *)keyword inTable:(NSDictionary<NSString *, NSString *> *)table;
/// The keywords of @a pairs, in order (for +keywordNames).
+ (NSArray<NSString *> *)keywordNames:(const char *_Nullable const (*_Nonnull)[2])pairs;

/// The keyword just read (its token @a keyword at @a start) read on with
/// its table's method, noted where it is: NO where its method failed.
/// A keyword the table lacks is an error, skipped (YES).
- (BOOL)parseKeyword:(const char *)keyword start:(int)start line:(int)line from:(UDMenuSource *)src
         unknownFormat:(NSString *)unknown failedFormat:(NSString *)failed;

@end

NS_ASSUME_NONNULL_END

/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * rvGEWindowWrapper.h — the GUI editor's side of a window
 * (tools/guied/GEWindowWrapper.h, GEWindowWrapper.cpp), ported: the text
 * the window was parsed from, kept as the editor writes it back (its
 * state keys, its variables, its scripts), its rectangle on the screen, and
 * what the editor marks it (selected, hidden, deleted, expanded).
 *
 * idWindow::Parse makes one for every window while its manager is editing
 * (com_editors & EDITOR_GUI). The engine hangs it on the window as a
 * "guied_wrapper" variable holding its address, for want of a field; here
 * the window holds it (idWindow's guiedWrapper), the wrapper its window
 * weakly.
 */

#import <Foundation/Foundation.h>
#import "idMath.h"
#import "idWindowEditorWrapper.h"

@class idWindow, idDict;

NS_ASSUME_NONNULL_BEGIN

/// rvGEWindowWrapper::EWindowType
typedef NS_ENUM(int, rvGEWindowType) {
    WT_UNKNOWN,
    WT_NORMAL,
    WT_EDIT,
    WT_HTML,
    WT_CHOICE,
    WT_SLIDER,
    WT_BIND,
    WT_LIST,
    WT_RENDER,
    WT_TRANSITION
};

@interface rvGEWindowWrapper : NSObject <idWindowEditorWrapper>

/// A wrapper for @a window, hung on it; its type from the window's class
/// where it is one of the item windows'.
- (instancetype)initWithWindow:(idWindow *)window type:(rvGEWindowType)type;

/// GetWrapper: @a window's wrapper, nil when it has none.
+ (nullable rvGEWindowWrapper *)wrapperOf:(nullable idWindow *)window;

@property (nonatomic, weak, readonly, nullable) idWindow *window;

/// The window's text, as the editor keeps it: its state keys ("rect" →
/// "0,0,640,480") and its variables ("float\t\"x\"" → the rest) in the
/// order read; its scripts ("onAction", "onEvent name", "onTime 100") as
/// their braced text.
@property (nonatomic, strong, readonly) idDict *stateDict;
@property (nonatomic, strong, readonly) idDict *variableDict;
@property (nonatomic, strong, readonly) idDict *scriptDict;

/// The rect, in its parent's coordinates and on the screen (the 640x480).
@property (nonatomic, readonly) idRectangle clientRect;
@property (nonatomic, readonly) idRectangle screenRect;

@property (nonatomic) rvGEWindowType windowType;

- (int)childCount;
- (int)depth;
- (nullable idWindow *)childAtIndex:(int)index;

- (void)setRect:(idRectangle)rect;
- (void)setState:(idDict *)dict;
- (void)setStateKey:(NSString *)key value:(NSString *)value update:(BOOL)update;
- (void)deleteStateKey:(NSString *)key;

@property (nonatomic) BOOL flippedHorz;
@property (nonatomic) BOOL flippedVert;
@property (nonatomic) BOOL hidden;
@property (nonatomic) BOOL deleted;
@property (nonatomic) BOOL selected;
@property (nonatomic, readonly) BOOL expanded;
- (BOOL)canHaveChildren;
/// CanMoveAndSize: its rect is numbers, not an expression.
- (BOOL)canMoveAndSize;

- (BOOL)expand;
- (BOOL)collapse;

/// The topmost window under ( @a x, @a y ) on the screen, this one or
/// one of its children; the hidden and deleted not, if @a visibleOnly.
- (nullable idWindow *)windowFromPointX:(float)x y:(float)y visibleOnly:(BOOL)visibleOnly;
/// Not the engine's: so, but @a passed (and their children) passed
/// through, as the hidden are.
- (nullable idWindow *)windowFromPointX:(float)x y:(float)y visibleOnly:(BOOL)visibleOnly passing:(nullable NSSet<idWindow *> *)passed;

/// After the window is parsed: its visibility and rect read.
- (void)finish;

/// VerfiyStateKey: whether @a value, read as @a name's, is all a value of
/// it (the window parses it whole, without an error); what it read in
/// @a result. The window's state as it was after.
- (BOOL)verifyStateKey:(NSString *)name value:(NSString *)value result:(NSString *_Nullable *_Nullable)result;

+ (rvGEWindowType)windowTypeFromString:(NSString *)string;
+ (NSString *)stringFromWindowType:(rvGEWindowType)type;

@end

/// (not the engine's) The window's scripts and variables, as an edit of
/// them makes them anew (for rvGEWorkspace's setScripts:variables:…): the
/// script and variable keys are rvGEScript's.
@interface rvGEWindowWrapper (rvGEScripts)

/// Whether the window has a script for @a key.
- (BOOL)hasScriptForKey:(NSString *)key;
/// The scripts with @a key's script @a text (nil: taken off), in its place
/// (or last, when it has none); or, @a newKey given, renamed there.
- (idDict *)scriptsWith:(NSString *)key text:(nullable NSString *)text renamedTo:(nullable NSString *)newKey;
/// A key for @a event the window has no script for: a time 1 s after its
/// last (0 the first), a name not used (eventN); the event itself else.
- (NSString *)newKeyOfEvent:(NSString *)event;

/// Its variables as rows: kind, name, value each.
- (NSArray<NSArray<NSString *> *> *)variableRows;
/// Its variables' names (the key itself where it has no name).
- (NSArray<NSString *> *)variableNames;
/// The variables with a new one (definefloat "variableN", 0) last.
- (idDict *)variablesWithNewVariable;
/// The variables without the one at @a index; nil when there is none there.
- (nullable idDict *)variablesWithoutIndex:(NSInteger)index;
/// The variables with the one at @a index's kind, name or value
/// (@a part 0, 1, 2) @a text; nil, and why in @a message, when the kind is
/// not one, or the text is empty or as it was.
- (nullable idDict *)variablesWithPart:(NSUInteger)part ofIndex:(NSInteger)index text:(NSString *)text
                               message:(NSString *_Nullable *_Nullable)message;

/// The window and those under it, from it down.
- (NSArray<idWindow *> *)windowsFromHere;

@end

/// IsExpression (tools/guied/guied.cpp): whether @a s is an expression
/// rather than numbers, commas and signs.
BOOL rvGE_IsExpression(NSString *s);

/// StringFromVec4 (guied.cpp): "r,g,b,a", each as idStr::FloatArrayToString
/// writes it.
NSString *rvGE_StringFromVec4(idVec4 v);

/// idStr::StripQuotes: a leading quote, and then a trailing one, gone.
NSString *rvGE_StripQuotes(NSString *s);

NS_ASSUME_NONNULL_END

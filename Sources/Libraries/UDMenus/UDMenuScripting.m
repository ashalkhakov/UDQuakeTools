/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuScripting.m — ui_shared.c's scripts, focus and menus opened
 * (ioq3), ported. What a script asks of the game (a sound, a command for
 * its console, a cinematic, ui_main.c's own scripts) is not done here.
 */

#import "UDMenuScripting.h"
#import "UDMenuPainting.h"
#import "UDMenuCOMParse.h"

#define SCROLLBAR_SIZE 16.0

/// A menu's text as the game has it: its bytes, NUL-ended.
static NSData *UDScriptBytes(NSString *text, NSUInteger max) {
	NSMutableData *bytes = [[text dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES] mutableCopy] ?: [NSMutableData data];
	if (bytes.length > max) bytes.length = max;     // Q_strcat( script, 1024, s )
	[bytes appendBytes:"" length:1];
	return bytes;
}

/// Float_Parse, Int_Parse, Rect_Parse, Color_Parse: from the script's text.
static BOOL Float_Parse(const char **p, float *f) {
	char token[UD_MAX_TOKEN_CHARS];
	UD_COM_ParseExt(p, NO, token);
	if (token[0] != 0) {
		*f = atof(token);
		return YES;
	}
	return NO;
}

static BOOL Int_Parse(const char **p, int *i) {
	char token[UD_MAX_TOKEN_CHARS];
	UD_COM_ParseExt(p, NO, token);
	if (token[0] != 0) {
		*i = atoi(token);
		return YES;
	}
	return NO;
}

static BOOL Rect_Parse(const char **p, UDMenuRect *r) {
	return Float_Parse(p, &r->x) && Float_Parse(p, &r->y) && Float_Parse(p, &r->w) && Float_Parse(p, &r->h);
}

static BOOL Color_Parse(const char **p, float *c) {
	for (int i = 0; i < 4; i++) {
		float f;
		if (!Float_Parse(p, &f)) {
			return NO;
		}
		c[i] = f;
	}
	return YES;
}

/// Rect_ContainsPoint
static BOOL Rect_ContainsPoint(const UDMenuRect *rect, float x, float y) {
	return x > rect->x && x < rect->x + rect->w && y > rect->y && y < rect->y + rect->h;
}

/// IsVisible
static BOOL IsVisible(int flags) {
	return (flags & WINDOW_VISIBLE && !(flags & WINDOW_FADINGOUT));
}

/// commandList's names, in its order.
static const char *const commandList[] = {
	"fadein", "fadeout", "show", "hide", "setcolor", "open", "conditionalopen", "close", "setasset",
	"setbackground", "setitemcolor", "setteamcolor", "setfocus", "setplayermodel", "setplayerhead",
	"transition", "setcvar", "exec", "play", "playlooped", "orbit"
};

@implementation UDMenuItem (UDMenuScripting)

- (void)runScript:(NSString *)s display:(UDMenuDisplay *)dc {
	if (s.length == 0) {
		return;
	}
	NSData *script = UDScriptBytes(s, 1023);
	const char *p = script.bytes;
	while (1) {
		// expect command then arguments, ; ends command, NULL ends script
		NSString *command = UD_String_Parse(&p);
		if (command == nil) {
			return;
		}

		if ([command isEqualToString:@";"]) {
			continue;
		}

		int handler = -1;
		for (int i = 0; i < (int)(sizeof(commandList) / sizeof(commandList[0])); i++) {
			if (strcasecmp(command.UTF8String, commandList[i]) == 0) {
				handler = i;
				break;
			}
		}
		UDMenu *menu = parent;
		NSString *itemName, *name2, *name3;
		switch (handler) {
			case 0:     // fadein: group/name
				if ((itemName = UD_String_Parse(&p))) [self fadeItemsNamed:itemName out:NO];
				break;
			case 1:     // fadeout
				if ((itemName = UD_String_Parse(&p))) [self fadeItemsNamed:itemName out:YES];
				break;
			case 2:     // show
				if ((itemName = UD_String_Parse(&p))) [self showItemsNamed:itemName show:YES];
				break;
			case 3:     // hide
				if ((itemName = UD_String_Parse(&p))) [self showItemsNamed:itemName show:NO];
				break;
			case 4:     // setcolor: works on this
				[self scriptSetColor:&p];
				break;
			case 5:     // open: menu
				if ((itemName = UD_String_Parse(&p))) [dc openMenuNamed:itemName];
				break;
			case 6:     // conditionalopen: menu
				if ((itemName = UD_String_Parse(&p)) && (name2 = UD_String_Parse(&p)) && (name3 = UD_String_Parse(&p))) {
					float val = [dc cvarValue:itemName];
					[dc openMenuNamed:val == 0.f ? name3 : name2];
				}
				break;
			case 7:     // close: menu
				if ((itemName = UD_String_Parse(&p))) [dc closeMenuNamed:itemName];
				break;
			case 8:     // setasset: works on this (a model's: nothing)
				(void)UD_String_Parse(&p);
				break;
			case 9:     // setbackground: works on this
				if ((itemName = UD_String_Parse(&p))) background = itemName;
				break;
			case 10:    // setitemcolor: group/name
				[self scriptSetItemColor:&p];
				break;
			case 11: {  // setteamcolor: sets this background color to team color
				float color[4] = { 0 };
				[dc getTeamColor:color];
				memcpy(backColor, color, sizeof(color));
				break;
			}
			case 12:    // setfocus
				if ((itemName = UD_String_Parse(&p))) {
					UDMenuItem *focusItem = [menu itemNamed:itemName];
					if (focusItem && !(focusItem->flags & WINDOW_DECORATION) && !(focusItem->flags & WINDOW_HASFOCUS)) {
						[menu clearFocus:dc];
						focusItem->flags |= WINDOW_HASFOCUS;
						if (focusItem->onFocus) {
							[focusItem runScript:focusItem->onFocus display:dc];
						}
					}
				}
				break;
			case 13:    // setplayermodel
				if ((itemName = UD_String_Parse(&p))) [dc setCvar:@"team_model" value:itemName];
				break;
			case 14:    // setplayerhead
				if ((itemName = UD_String_Parse(&p))) [dc setCvar:@"team_headmodel" value:itemName];
				break;
			case 15:    // transition: group/name
				[self scriptTransition:&p];
				break;
			case 16:    // setcvar
				if ((itemName = UD_String_Parse(&p)) && (name2 = UD_String_Parse(&p))) [dc setCvar:itemName value:name2];
				break;
			case 17:    // exec: DC->executeText, the game's console
			case 18:    // play: a sound
			case 19:    // playlooped: the background track
				(void)UD_String_Parse(&p);
				break;
			case 20:    // orbit: group/name
				[self scriptOrbit:&p];
				break;
			default:
				// not in our auto list, pass to handler: ui_main.c's
				// UI_RunMenuScript (uiScript …), the game's, reads its own
				// arguments; here the command's are skipped to its ;
				while (1) {
					const char *before = p;
					NSString *arg = UD_String_Parse(&p);
					if (arg == nil || [arg isEqualToString:@";"]) {
						if (arg == nil) p = before;
						break;
					}
				}
				break;
		}
	}
}

/// Menu_ShowItemByName
- (void)showItemsNamed:(NSString *)itemName show:(BOOL)bShow {
	for (UDMenuItem *item in [parent itemsMatchingGroup:itemName]) {
		if (bShow) {
			item->flags |= WINDOW_VISIBLE;
		} else {
			item->flags &= ~WINDOW_VISIBLE;
			// stop cinematics playing in the window
			if (item->cinematic >= 0) {
				item->cinematic = -1;
			}
		}
	}
}

/// Menu_FadeItemByName
- (void)fadeItemsNamed:(NSString *)itemName out:(BOOL)fadeOut {
	for (UDMenuItem *item in [parent itemsMatchingGroup:itemName]) {
		if (fadeOut) {
			item->flags |= (WINDOW_FADINGOUT | WINDOW_VISIBLE);
			item->flags &= ~WINDOW_FADINGIN;
		} else {
			item->flags |= (WINDOW_VISIBLE | WINDOW_FADINGIN);
			item->flags &= ~WINDOW_FADINGOUT;
		}
	}
}

/// Script_SetColor
- (void)scriptSetColor:(const char **)args {
	NSString *itemName = UD_String_Parse(args);
	// expecting type of color to set and 4 args for the color
	if (itemName) {
		float *out = NULL;
		if ([itemName caseInsensitiveCompare:@"backcolor"] == NSOrderedSame) {
			out = backColor;
			flags |= WINDOW_BACKCOLORSET;
		} else if ([itemName caseInsensitiveCompare:@"forecolor"] == NSOrderedSame) {
			out = foreColor;
			flags |= WINDOW_FORECOLORSET;
		} else if ([itemName caseInsensitiveCompare:@"bordercolor"] == NSOrderedSame) {
			out = borderColor;
		}

		if (out) {
			for (int i = 0; i < 4; i++) {
				float f;
				if (!Float_Parse(args, &f)) {
					return;
				}
				out[i] = f;
			}
		}
	}
}

/// Script_SetItemColor
- (void)scriptSetItemColor:(const char **)args {
	NSString *itemname, *itemName;
	float color[4];
	// expecting type of color to set and 4 args for the color
	if ((itemname = UD_String_Parse(args)) && (itemName = UD_String_Parse(args))) {
		NSArray<UDMenuItem *> *items = [parent itemsMatchingGroup:itemname];

		if (!Color_Parse(args, color)) {
			return;
		}

		for (UDMenuItem *item2 in items) {
			float *out = NULL;
			if ([itemName caseInsensitiveCompare:@"backcolor"] == NSOrderedSame) {
				out = item2->backColor;
			} else if ([itemName caseInsensitiveCompare:@"forecolor"] == NSOrderedSame) {
				out = item2->foreColor;
				item2->flags |= WINDOW_FORECOLORSET;
			} else if ([itemName caseInsensitiveCompare:@"bordercolor"] == NSOrderedSame) {
				out = item2->borderColor;
			}

			if (out) {
				memcpy(out, color, sizeof(color));
			}
		}
	}
}

/// Script_Transition, Menu_TransitionItemByName
- (void)scriptTransition:(const char **)args {
	UDMenuRect rectFrom, rectTo;
	int time;
	float amt;

	NSString *itemName = UD_String_Parse(args);
	if (itemName) {
		if (Rect_Parse(args, &rectFrom) && Rect_Parse(args, &rectTo) && Int_Parse(args, &time) && Float_Parse(args, &amt)) {
			for (UDMenuItem *item in [parent itemsMatchingGroup:itemName]) {
				item->flags |= (WINDOW_INTRANSITION | WINDOW_VISIBLE);
				item->offsetTime = time;
				item->rectClient = rectFrom;
				item->rectEffects = rectTo;
				item->rectEffects2.x = fabs(rectTo.x - rectFrom.x) / amt;
				item->rectEffects2.y = fabs(rectTo.y - rectFrom.y) / amt;
				item->rectEffects2.w = fabs(rectTo.w - rectFrom.w) / amt;
				item->rectEffects2.h = fabs(rectTo.h - rectFrom.h) / amt;
				[item updatePosition];
			}
		}
	}
}

/// Script_Orbit, Menu_OrbitItemByName
- (void)scriptOrbit:(const char **)args {
	float cx, cy, x, y;
	int time;

	NSString *itemName = UD_String_Parse(args);
	if (itemName) {
		if (Float_Parse(args, &x) && Float_Parse(args, &y) && Float_Parse(args, &cx) && Float_Parse(args, &cy) && Int_Parse(args, &time)) {
			for (UDMenuItem *item in [parent itemsMatchingGroup:itemName]) {
				item->flags |= (WINDOW_ORBITING | WINDOW_VISIBLE);
				item->offsetTime = time;
				item->rectEffects.x = cx;
				item->rectEffects.y = cy;
				item->rectClient.x = x;
				item->rectClient.y = y;
				[item updatePosition];
			}
		}
	}
}

- (BOOL)setFocusX:(float)x y:(float)y display:(UDMenuDisplay *)dc {
	// sanity check, non-null, not a decoration and does not already have the focus
	if (flags & WINDOW_DECORATION || flags & WINDOW_HASFOCUS || !(flags & WINDOW_VISIBLE)) {
		return NO;
	}

	UDMenu *menu = parent;

	// items can be enabled and disabled based on cvars
	if (cvarFlags & (CVAR_ENABLE | CVAR_DISABLE) && ![self enableShowViaCvar:CVAR_ENABLE display:dc]) {
		return NO;
	}

	if (cvarFlags & (CVAR_SHOW | CVAR_HIDE) && ![self enableShowViaCvar:CVAR_SHOW display:dc]) {
		return NO;
	}

	UDMenuItem *oldFocus = [menu clearFocus:dc];

	if (type == ITEM_TYPE_TEXT) {
		UDMenuRect r = textRect;
		r.y -= r.h;
		if (Rect_ContainsPoint(&r, x, y)) {
			flags |= WINDOW_HASFOCUS;
		} else {
			if (oldFocus) {
				oldFocus->flags |= WINDOW_HASFOCUS;
				if (oldFocus->onFocus) {
					[oldFocus runScript:oldFocus->onFocus display:dc];
				}
			}
		}
	} else {
		flags |= WINDOW_HASFOCUS;
		if (onFocus) {
			[self runScript:onFocus display:dc];
		}
	}

	NSUInteger index = [menu.items indexOfObjectIdenticalTo:self];
	if (index != NSNotFound) {
		menu->cursorItem = (int)index;
	}

	return YES;
}

/// Item_ListBox_OverLB
- (int)listBoxOverX:(float)x y:(float)y display:(UDMenuDisplay *)dc {
	UDMenuRect r;
	int thumbstart;

	if (flags & WINDOW_HORIZONTAL) {
		// check if on left arrow
		r.x = rect.x;
		r.y = rect.y + rect.h - SCROLLBAR_SIZE;
		r.h = r.w = SCROLLBAR_SIZE;
		if (Rect_ContainsPoint(&r, x, y)) {
			return WINDOW_LB_LEFTARROW;
		}
		// check if on right arrow
		r.x = rect.x + rect.w - SCROLLBAR_SIZE;
		if (Rect_ContainsPoint(&r, x, y)) {
			return WINDOW_LB_RIGHTARROW;
		}
		// check if on thumb
		thumbstart = [self listBoxThumbPosition:dc];
		r.x = thumbstart;
		if (Rect_ContainsPoint(&r, x, y)) {
			return WINDOW_LB_THUMB;
		}
		r.x = rect.x + SCROLLBAR_SIZE;
		r.w = thumbstart - r.x;
		if (Rect_ContainsPoint(&r, x, y)) {
			return WINDOW_LB_PGUP;
		}
		r.x = thumbstart + SCROLLBAR_SIZE;
		r.w = rect.x + rect.w - SCROLLBAR_SIZE;
		if (Rect_ContainsPoint(&r, x, y)) {
			return WINDOW_LB_PGDN;
		}
	} else {
		r.x = rect.x + rect.w - SCROLLBAR_SIZE;
		r.y = rect.y;
		r.h = r.w = SCROLLBAR_SIZE;
		if (Rect_ContainsPoint(&r, x, y)) {
			return WINDOW_LB_LEFTARROW;
		}
		r.y = rect.y + rect.h - SCROLLBAR_SIZE;
		if (Rect_ContainsPoint(&r, x, y)) {
			return WINDOW_LB_RIGHTARROW;
		}
		thumbstart = [self listBoxThumbPosition:dc];
		r.y = thumbstart;
		if (Rect_ContainsPoint(&r, x, y)) {
			return WINDOW_LB_THUMB;
		}
		r.y = rect.y + SCROLLBAR_SIZE;
		r.h = thumbstart - r.y;
		if (Rect_ContainsPoint(&r, x, y)) {
			return WINDOW_LB_PGUP;
		}
		r.y = thumbstart + SCROLLBAR_SIZE;
		r.h = rect.y + rect.h - SCROLLBAR_SIZE;
		if (Rect_ContainsPoint(&r, x, y)) {
			return WINDOW_LB_PGDN;
		}
	}
	return 0;
}

/// Item_ListBox_MouseEnter
- (void)listBoxMouseEnterX:(float)x y:(float)y display:(UDMenuDisplay *)dc {
	UDMenuRect r;
	UDMenuListBox *listPtr = self.listBox;
	if (listPtr == nil) {
		return;
	}

	flags &= ~(WINDOW_LB_LEFTARROW | WINDOW_LB_RIGHTARROW | WINDOW_LB_THUMB | WINDOW_LB_PGUP | WINDOW_LB_PGDN);
	flags |= [self listBoxOverX:x y:y display:dc];

	if (flags & WINDOW_HORIZONTAL) {
		if (!(flags & (WINDOW_LB_LEFTARROW | WINDOW_LB_RIGHTARROW | WINDOW_LB_THUMB | WINDOW_LB_PGUP | WINDOW_LB_PGDN))) {
			// check for selection hit as we have exausted buttons and thumb
			if (listPtr->elementStyle == LISTBOX_IMAGE) {
				r.x = rect.x;
				r.y = rect.y;
				r.h = rect.h - SCROLLBAR_SIZE;
				r.w = rect.w - listPtr->drawPadding;
				if (Rect_ContainsPoint(&r, x, y)) {
					listPtr->cursorPos =  (int)((x - r.x) / listPtr->elementWidth)  + listPtr->startPos;
					if (listPtr->cursorPos >= listPtr->endPos) {
						listPtr->cursorPos = listPtr->endPos;
					}
				}
			} else {
				// text hit..
			}
		}
	} else if (!(flags & (WINDOW_LB_LEFTARROW | WINDOW_LB_RIGHTARROW | WINDOW_LB_THUMB | WINDOW_LB_PGUP | WINDOW_LB_PGDN))) {
		r.x = rect.x;
		r.y = rect.y;
		r.w = rect.w - SCROLLBAR_SIZE;
		r.h = rect.h - listPtr->drawPadding;
		if (Rect_ContainsPoint(&r, x, y)) {
			listPtr->cursorPos =  (int)((y - 2 - r.y) / listPtr->elementHeight)  + listPtr->startPos;
			if (listPtr->cursorPos > listPtr->endPos) {
				listPtr->cursorPos = listPtr->endPos;
			}
		}
	}
}

- (void)mouseEnterX:(float)x y:(float)y display:(UDMenuDisplay *)dc {
	UDMenuRect r = textRect;
	r.y -= r.h;
	// in the text rect?

	// items can be enabled and disabled based on cvars
	if (cvarFlags & (CVAR_ENABLE | CVAR_DISABLE) && ![self enableShowViaCvar:CVAR_ENABLE display:dc]) {
		return;
	}

	if (cvarFlags & (CVAR_SHOW | CVAR_HIDE) && ![self enableShowViaCvar:CVAR_SHOW display:dc]) {
		return;
	}

	if (Rect_ContainsPoint(&r, x, y)) {
		if (!(flags & WINDOW_MOUSEOVERTEXT)) {
			[self runScript:mouseEnterText display:dc];
			flags |= WINDOW_MOUSEOVERTEXT;
		}
		if (!(flags & WINDOW_MOUSEOVER)) {
			[self runScript:mouseEnter display:dc];
			flags |= WINDOW_MOUSEOVER;
		}

	} else {
		// not in the text rect
		if (flags & WINDOW_MOUSEOVERTEXT) {
			// if we were
			[self runScript:mouseExitText display:dc];
			flags &= ~WINDOW_MOUSEOVERTEXT;
		}
		if (!(flags & WINDOW_MOUSEOVER)) {
			[self runScript:mouseEnter display:dc];
			flags |= WINDOW_MOUSEOVER;
		}

		if (type == ITEM_TYPE_LISTBOX) {
			[self listBoxMouseEnterX:x y:y display:dc];
		}
	}
}

- (void)mouseLeave:(UDMenuDisplay *)dc {
	if (flags & WINDOW_MOUSEOVERTEXT) {
		[self runScript:mouseExitText display:dc];
		flags &= ~WINDOW_MOUSEOVERTEXT;
	}
	[self runScript:mouseExit display:dc];
	flags &= ~(WINDOW_LB_RIGHTARROW | WINDOW_LB_LEFTARROW);
}

@end

@implementation UDMenu (UDMenuScripting)

- (UDMenuItem *)itemNamed:(NSString *)itemName {
	for (UDMenuItem *item in self.items) {
		if (item->name && [itemName caseInsensitiveCompare:item->name] == NSOrderedSame) {
			return item;
		}
	}
	return nil;
}

- (NSArray<UDMenuItem *> *)itemsMatchingGroup:(NSString *)itemName {
	NSMutableArray<UDMenuItem *> *items = [NSMutableArray array];
	for (UDMenuItem *item in self.items) {
		if ((item->name && [item->name caseInsensitiveCompare:itemName] == NSOrderedSame) ||
		    (item->group && [item->group caseInsensitiveCompare:itemName] == NSOrderedSame)) {
			[items addObject:item];
		}
	}
	return items;
}

- (UDMenuItem *)focusedItem {
	for (UDMenuItem *item in self.items) {
		if (item->flags & WINDOW_HASFOCUS) {
			return item;
		}
	}
	return nil;
}

- (UDMenuItem *)clearFocus:(UDMenuDisplay *)dc {
	UDMenuItem *ret = nil;

	for (UDMenuItem *item in self.items) {
		if (item->flags & WINDOW_HASFOCUS) {
			ret = item;
		}
		item->flags &= ~WINDOW_HASFOCUS;
		if (item->leaveFocus) {
			[item runScript:item->leaveFocus display:dc];
		}
	}

	return ret;
}

/// Item_CorrectedTextRect
static UDMenuRect UDCorrectedTextRect(UDMenuItem *item) {
	UDMenuRect r = item->textRect;
	if (r.w) {
		r.y -= r.h;
	}
	return r;
}

- (void)handleMouseMoveX:(float)x y:(float)y display:(UDMenuDisplay *)dc {
	BOOL focusSet = NO;

	if (!(flags & (WINDOW_VISIBLE | WINDOW_FORCED))) {
		return;
	}

	if (dc.captureItem) {
		//Item_MouseMove(itemCapture, x, y);
		return;
	}

	if (dc.waitingForKey || dc.editingField) {
		return;
	}

	// FIXME: this is the whole issue of focus vs. mouse over..
	// need a better overall solution as i don't like going through everything twice
	for (int pass = 0; pass < 2; pass++) {
		for (UDMenuItem *item in [self.items copy]) {
			// turn off focus each item
			// menu->items[i].window.flags &= ~WINDOW_HASFOCUS;

			if (!(item->flags & (WINDOW_VISIBLE | WINDOW_FORCED))) {
				continue;
			}

			// items can be enabled and disabled based on cvars
			if (item->cvarFlags & (CVAR_ENABLE | CVAR_DISABLE) && ![item enableShowViaCvar:CVAR_ENABLE display:dc]) {
				continue;
			}

			if (item->cvarFlags & (CVAR_SHOW | CVAR_HIDE) && ![item enableShowViaCvar:CVAR_SHOW display:dc]) {
				continue;
			}

			if (Rect_ContainsPoint(&item->rect, x, y)) {
				if (pass == 1) {
					UDMenuItem *overItem = item;
					if (overItem->type == ITEM_TYPE_TEXT && overItem->text) {
						UDMenuRect r = UDCorrectedTextRect(overItem);
						if (!Rect_ContainsPoint(&r, x, y)) {
							continue;
						}
					}
					// if we are over an item
					if (IsVisible(overItem->flags)) {
						// different one
						[overItem mouseEnterX:x y:y display:dc];
						// Item_SetMouseOver(overItem, qtrue);

						// if item is not a decoration see if it can take focus
						if (!focusSet) {
							focusSet = [overItem setFocusX:x y:y display:dc];
						}
					}
				}
			} else if (item->flags & WINDOW_MOUSEOVER) {
				[item mouseLeave:dc];
				// Item_SetMouseOver( item, qfalse )
				item->flags &= ~WINDOW_MOUSEOVER;
			}
		}
	}
}

/// Menu_RunCloseScript: its onClose, where it is visible.
- (void)runCloseScript:(UDMenuDisplay *)dc {
	if (flags & WINDOW_VISIBLE && onClose) {
		UDMenuItem *item = [[UDMenuItem alloc] init];
		item->parent = self;
		[item runScript:onClose display:dc];
	}
}

@end

@implementation UDMenuDisplay (UDMenuScripting)

/// Menus_Activate: visible, focused, its onOpen run (its background track
/// the game's).
- (void)activateMenu:(UDMenu *)menu {
	menu->flags |= (WINDOW_HASFOCUS | WINDOW_VISIBLE);
	if (menu->onOpen) {
		UDMenuItem *item = [[UDMenuItem alloc] init];
		item->parent = menu;
		[item runScript:menu->onOpen display:self];
	}
}

- (UDMenu *)openMenuNamed:(NSString *)name {
	UDMenu *m = nil;
	for (UDMenu *menu in [self.menus copy]) {
		if (menu->name && [menu->name caseInsensitiveCompare:name] == NSOrderedSame) {
			m = menu;
			[self activateMenu:m];
			// menuStack: the menu that had the focus (a key's close goes back to it)
		} else {
			menu->flags &= ~WINDOW_HASFOCUS;
		}
	}
	return m;
}

- (void)closeMenuNamed:(NSString *)name {
	UDMenu *menu = [self menuNamed:name];
	if (menu != nil) {
		[menu runCloseScript:self];
		menu->flags &= ~(WINDOW_VISIBLE | WINDOW_HASFOCUS);
	}
}

- (void)closeAll {
	for (UDMenu *menu in [self.menus copy]) {
		[menu runCloseScript:self];
		menu->flags &= ~(WINDOW_HASFOCUS | WINDOW_VISIBLE);
	}
}

- (UDMenu *)focusedMenu {
	for (UDMenu *menu in self.menus) {
		if (menu->flags & WINDOW_HASFOCUS && menu->flags & WINDOW_VISIBLE) {
			return menu;
		}
	}
	return nil;
}

- (void)mouseMoveX:(float)x y:(float)y {
	self.cursorX = x;
	self.cursorY = y;
	UDMenu *menu = self.focusedMenu;
	if (menu) {
		if (menu->flags & WINDOW_POPUP) {
			[menu handleMouseMoveX:x y:y display:self];
			return;
		}
	}
	for (UDMenu *each in [self.menus copy]) {
		[each handleMouseMoveX:x y:y display:self];
	}
}

@end

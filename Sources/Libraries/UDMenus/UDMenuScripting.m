/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuScripting.m — ui_shared.c's scripts, focus and menus opened
 * (ioq3), ported. What a script asks of the game (a sound, a command for
 * its console, a cinematic, ui_main.c's own scripts) is not done here.
 */

#import "UDMenuScripting.h"
#import "UDMenuPainting.h"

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

/// Script_*'s signature: NO stops the script (Jedi Academy's).
typedef BOOL (*UDScriptCommand)(id, SEL, const char **, UDMenuDisplay *);

/// String_Parse whose name may be "*cvar": the cvar's value (Jedi Academy
/// multiplayer's).
static NSString *UDNameOrCvar(NSString *name, UDMenuDisplay *dc) {
	if ([name hasPrefix:@"*"]) {
		return [dc cvarString:[name substringFromIndex:1]];
	}
	return name;
}

@implementation UDMenuItem (UDMenuScripting)

/*
Item_RunScript: each command its dialect's commandList's (Script_*), the
rest the game's (DC->runScript, ui_main.c's UI_RunMenuScript, whose
arguments are skipped to its ;). Jedi Academy's commands may stop it.
*/
- (void)runScript:(NSString *)s display:(UDMenuDisplay *)dc {
	if (s.length == 0) {
		return;
	}
	NSData *script = UDScriptBytes(s, (NSUInteger)dc.dialect.scriptLength - 1);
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

		SEL handler = [dc.dialect scriptCommand:command.UTF8String];
		if (handler && [self respondsToSelector:handler]) {
			UDScriptCommand run = (UDScriptCommand)[self methodForSelector:handler];
			if (!run(self, handler, &p, dc)) {
				return;
			}
			continue;
		}
		// not in our auto list, pass to handler: the game's reads its own
		// arguments; here the command's are skipped to its ;
		while (1) {
			const char *before = p;
			NSString *arg = UD_String_Parse(&p);
			if (arg == nil || [arg isEqualToString:@";"]) {
				if (arg == nil) p = before;
				break;
			}
		}
	}
}

- (BOOL)Script_FadeIn:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	if ((name = UD_String_Parse(args))) [self fadeItemsNamed:name out:NO];
	return YES;
}

- (BOOL)Script_FadeOut:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	if ((name = UD_String_Parse(args))) [self fadeItemsNamed:name out:YES];
	return YES;
}

- (BOOL)Script_Show:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	if ((name = UD_String_Parse(args))) [self showItemsNamed:name show:YES];
	return YES;
}

- (BOOL)Script_Hide:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	if ((name = UD_String_Parse(args))) [self showItemsNamed:name show:NO];
	return YES;
}

/// works on this
- (BOOL)Script_SetColor:(const char **)args display:(UDMenuDisplay *)dc {
	[self scriptSetColor:args];
	return YES;
}

- (BOOL)Script_Open:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	if ((name = UD_String_Parse(args))) [dc openMenuNamed:name];
	return YES;
}

- (BOOL)Script_ConditionalOpen:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *cvar, *name1, *name2;
	if ((cvar = UD_String_Parse(args)) && (name1 = UD_String_Parse(args)) && (name2 = UD_String_Parse(args))) {
		float val = [dc cvarValue:cvar];
		[dc openMenuNamed:val == 0.f ? name2 : name1];
	}
	return YES;
}

/// Jedi Academy's closes all for "all"
- (BOOL)Script_Close:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	if ((name = UD_String_Parse(args))) {
		if ([self is:UDMenuJA] && [name caseInsensitiveCompare:@"all"] == NSOrderedSame) {
			[dc closeAll];
		} else {
			[dc closeMenuNamed:name];
		}
	}
	return YES;
}

/// works on this (a model's: nothing)
- (BOOL)Script_SetAsset:(const char **)args display:(UDMenuDisplay *)dc {
	(void)UD_String_Parse(args);
	return YES;
}

/// works on this
- (BOOL)Script_SetBackground:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	if ((name = UD_String_Parse(args))) background = name;
	return YES;
}

/// group/name (Jedi Academy multiplayer's may be "*cvar")
- (BOOL)Script_SetItemColor:(const char **)args display:(UDMenuDisplay *)dc {
	[self scriptSetItemColor:args display:dc];
	return YES;
}

/// sets this background color to team color
- (BOOL)Script_SetTeamColor:(const char **)args display:(UDMenuDisplay *)dc {
	float color[4] = { 0 };
	[dc getTeamColor:color];
	memcpy(backColor, color, sizeof(color));
	return YES;
}

- (BOOL)Script_SetFocus:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	UDMenu *menu = parent;
	if ((name = UD_String_Parse(args))) {
		UDMenuItem *focusItem = [menu itemNamed:name];
		if (focusItem && !(focusItem->flags & WINDOW_DECORATION) && !(focusItem->flags & WINDOW_HASFOCUS)) {
			[menu clearFocus:dc];
			focusItem->flags |= WINDOW_HASFOCUS;
			if (focusItem->onFocus) {
				[focusItem runScript:focusItem->onFocus display:dc];
			}
		}
	}
	return YES;
}

/// Jedi Academy multiplayer's sets model
- (BOOL)Script_SetPlayerModel:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	if ((name = UD_String_Parse(args))) [dc setCvar:([self is:UDMenuJAMP] ? @"model" : @"team_model") value:name];
	return YES;
}

- (BOOL)Script_SetPlayerHead:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	if ((name = UD_String_Parse(args))) [dc setCvar:@"team_headmodel" value:name];
	return YES;
}

/// group/name
- (BOOL)Script_Transition:(const char **)args display:(UDMenuDisplay *)dc {
	[self scriptTransition:args];
	return YES;
}

/// Jedi Academy single player's "(NULL)" is ""
- (BOOL)Script_SetCvar:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *cvar, *val;
	if ((cvar = UD_String_Parse(args)) && (val = UD_String_Parse(args))) {
		if ([self is:UDMenuJASP] && [val caseInsensitiveCompare:@"(NULL)"] == NSOrderedSame) val = @"";
		[dc setCvar:cvar value:val];
	}
	return YES;
}

/// DC->executeText: the game's console
- (BOOL)Script_Exec:(const char **)args display:(UDMenuDisplay *)dc {
	(void)UD_String_Parse(args);
	return YES;
}

/// a sound
- (BOOL)Script_Play:(const char **)args display:(UDMenuDisplay *)dc {
	(void)UD_String_Parse(args);
	return YES;
}

/// the background track
- (BOOL)Script_playLooped:(const char **)args display:(UDMenuDisplay *)dc {
	(void)UD_String_Parse(args);
	return YES;
}

/// group/name
- (BOOL)Script_Orbit:(const char **)args display:(UDMenuDisplay *)dc {
	[self scriptOrbit:args];
	return YES;
}

// RTCW's

/// cg_clipboardName's item shown
- (BOOL)Script_Clipboard:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *curscript = [dc cvarString:@"cg_clipboardName"];
	if (curscript.length > 63) curscript = [curscript substringToIndex:63];
	[self showItemsNamed:curscript show:YES];
	return YES;
}

/// single player's notebook: the page cg_notebookpages has after the
/// increment (multiplayer's does nothing)
- (BOOL)Script_NotebookShowpage:(const char **)args display:(UDMenuDisplay *)dc {
	enum { NOTEBOOK_MAX_PAGES = 6 };
	int i, inc, curpage, newpage = 0, pages;

	if (![self is:UDMenuWolfSP]) {
		return YES;
	}

	pages = (int)[dc cvarValue:@"cg_notebookpages"];

	if (Int_Parse(args, &inc)) {

		curpage = (int)[dc cvarValue:@"ui_notebookCurrentPage"];

		if (inc == 0) {     // opening
			if (pages && !curpage) {        // only open to cover if no pages exist
				inc = 1;    // otherwise, go to first available page
			}
		}

		if (inc == 999) {   // jump to end
			curpage = 0;
			inc = -1;
		} else if (inc == -999) {   // jump to start
			curpage = 0;
			inc = 0;
		} else if (inc > 500) {
			curpage = inc;
			inc = 0;
		}

		if (inc) {
			if (inc > 0) {
				for (i = 1; i < NOTEBOOK_MAX_PAGES; i++) {
					newpage = curpage + i;
					if (newpage > NOTEBOOK_MAX_PAGES) {
						newpage = newpage % NOTEBOOK_MAX_PAGES;
					}

					if (newpage == 0) {
						continue;
					}

					if (pages & (1 << (abs(newpage - 1)))) {
						break;
					}
				}
				if (i < NOTEBOOK_MAX_PAGES) {   // a valid page was found
					curpage = newpage;
				}

			} else {
				for (i = 1; i < NOTEBOOK_MAX_PAGES; i++) {
					newpage = curpage - i;
					if (newpage <= 0) {
						newpage = newpage + NOTEBOOK_MAX_PAGES;
					}

					if (pages & (1 << (abs(newpage - 1)))) {
						break;
					}
				}
				if (i < NOTEBOOK_MAX_PAGES) {   // a valid page was found
					curpage = newpage;
				}
			}
		}

		// hide all the pages
		[self showItemsNamed:@"cover" show:NO];
		for (i = 1; i <= NOTEBOOK_MAX_PAGES; i++) {
			[self showItemsNamed:[NSString stringWithFormat:@"page%d", i] show:NO];
		}

		// show the visible one
		if (curpage) {
			[self showItemsNamed:[NSString stringWithFormat:@"page%d", curpage] show:YES];
		} else {
			[self showItemsNamed:@"cover" show:YES];
		}

		[dc setCvar:@"ui_notebookCurrentPage" value:[NSString stringWithFormat:@"%d", curpage]];
	}
	return YES;
}

/// DC->feederAddItem: the game's feeders
- (BOOL)Script_AddListItem:(const char **)args display:(UDMenuDisplay *)dc {
	(void)(UD_String_Parse(args) && UD_String_Parse(args) && UD_String_Parse(args));
	return YES;
}

- (BOOL)Script_ClearCvar:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *cvar;
	if ((cvar = UD_String_Parse(args))) [dc setCvar:cvar value:@""];
	return YES;
}

/// DC->checkAutoUpdate, DC->getAutoUpdate: the client's
- (BOOL)Script_CheckAutoUpdate:(const char **)args display:(UDMenuDisplay *)dc {
	return YES;
}

- (BOOL)Script_GetAutoUpdate:(const char **)args display:(UDMenuDisplay *)dc {
	return YES;
}

// Jedi Academy's

/// the items' rectangle from the cvar's "x y w h", in the menu's
- (BOOL)Script_SetItemRectCvar:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *itemName, *cvarName;
	UDMenuItem *item2 = nil;
	UDMenu *menu = parent;

	// expecting item group and cvar to get value from
	if ((itemName = UD_String_Parse(args)) && (cvarName = UD_String_Parse(args))) {
		item2 = [menu itemNamed:itemName];
		if (item2) {
			NSData *cvarBuf = UDScriptBytes([dc cvarString:cvarName], 1023);
			const char *holdBuf = cvarBuf.bytes;
			NSString *holdVal;
			if ((holdVal = UD_String_Parse(&holdBuf))) {
				item2->rectClient.x = holdVal.floatValue + menu->rect.x;
				if ((holdVal = UD_String_Parse(&holdBuf))) {
					item2->rectClient.y = holdVal.floatValue + menu->rect.y;
					if ((holdVal = UD_String_Parse(&holdBuf))) {
						item2->rectClient.w = holdVal.floatValue;
						if ((holdVal = UD_String_Parse(&holdBuf))) {
							item2->rectClient.h = holdVal.floatValue;
							item2->rect = item2->rectClient;
							return YES;
						}
					}
				}
			}
		}
	}

	// Default values in case things screw up
	if (item2) {
		item2->rectClient = (UDMenuRect){ 0, 0, 0, 0 };
	}
	return YES;
}

/// Menu_SetItemBackground
- (BOOL)Script_SetItemBackground:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *itemName, *name;
	if ((itemName = UD_String_Parse(args)) && (name = UD_String_Parse(args))) {
		for (UDMenuItem *item in [parent itemsMatchingGroup:itemName]) {
			item->background = name;
		}
	}
	return YES;
}

/// Menu_SetItemText: "*cvar" makes it the cvar's
- (BOOL)Script_SetItemText:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *itemName, *newText;
	if ((itemName = UD_String_Parse(args)) && (newText = UD_String_Parse(args))) {
		for (UDMenuItem *item in [parent itemsMatchingGroup:itemName]) {
			[item setTextOrCvar:newText display:dc];
		}
	}
	return YES;
}

/// Menu_SetItemText's, for an item
- (void)setTextOrCvar:(NSString *)newText display:(UDMenuDisplay *)dc {
	if ([newText hasPrefix:@"*"]) {
		if ([self is:UDMenuJAMP]) text = nil;    // would take precedence over the cvar's
		cvar = [newText substringFromIndex:1];
		UDMenuEditField *editPtr = self.editField;
		BOOL edits = [self is:UDMenuJASP] || type == ITEM_TYPE_EDITFIELD || type == ITEM_TYPE_NUMERICFIELD ||
		             type == ITEM_TYPE_YESNO || type == ITEM_TYPE_BIND || type == ITEM_TYPE_SLIDER || type == ITEM_TYPE_TEXT;
		if (editPtr && edits) {
			editPtr->minVal = -1;
			editPtr->maxVal = -1;
			editPtr->defVal = -1;
		}
		return;
	}
	UDMenuTextScroll *scrollPtr = [self.dialect itemTypeHasTextScroll:type] ? self.textScroll : nil;
	if (scrollPtr) {
		scrollPtr->startPos = 0;
		scrollPtr->endPos = 0;
	}
	if (scrollPtr && [self is:UDMenuJASP] && cvar) {
		text = [dc cvarString:cvar];
	} else {
		text = newText;
	}
	// multiplayer's lines built again (where next painted)
	if (scrollPtr && [self is:UDMenuJAMP]) {
		scrollPtr->pLines = nil;
	}
}

/// group/name's color from the cvar's "r g b a" (multiplayer's)
- (BOOL)Script_SetItemColorCvar:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *itemname, *name, *colorCvarName;
	float color[4] = { 0, 0, 0, 0 };

	// expecting type of color to set and 4 args for the color
	if ((itemname = UD_String_Parse(args)) && (name = UD_String_Parse(args))) {
		itemname = UDNameOrCvar(itemname, dc);
		NSArray<UDMenuItem *> *items = [parent itemsMatchingGroup:itemname];

		// Get the cvar with the color
		if (!(colorCvarName = UD_String_Parse(args))) {
			return YES;
		}
		NSData *cvarBuf = UDScriptBytes([dc cvarString:colorCvarName], 1023);
		const char *holdBuf = cvarBuf.bytes;
		NSString *holdVal;
		for (int i = 0; i < 4 && (holdVal = UD_String_Parse(&holdBuf)); i++) {
			color[i] = holdVal.floatValue;
		}

		for (UDMenuItem *item2 in items) {
			[item2 setColorNamed:name to:color];
		}
	}
	return YES;
}

/// backcolor, forecolor (set), bordercolor: Menu_SetItemColor's
- (void)setColorNamed:(NSString *)name to:(const float *)color {
	float *out = NULL;
	if ([name caseInsensitiveCompare:@"backcolor"] == NSOrderedSame) {
		out = backColor;
	} else if ([name caseInsensitiveCompare:@"forecolor"] == NSOrderedSame) {
		out = foreColor;
		flags |= WINDOW_FORECOLORSET;
	} else if ([name caseInsensitiveCompare:@"bordercolor"] == NSOrderedSame) {
		out = borderColor;
	}
	if (out) {
		for (int i = 0; i < 4; i++) {
			out[i] = color[i];
		}
	}
}

/// group/name's rectangle (multiplayer's in the menu's)
- (BOOL)Script_SetItemRect:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *itemname;
	UDMenuRect r;
	UDMenu *menu = parent;

	if ((itemname = UD_String_Parse(args))) {
		NSArray<UDMenuItem *> *items = [menu itemsMatchingGroup:itemname];
		if (!Rect_Parse(args, &r)) {
			return YES;
		}
		for (UDMenuItem *item2 in items) {
			if ([self is:UDMenuJAMP]) {
				item2->rect = (UDMenuRect){ r.x + menu->rect.x, r.y + menu->rect.y, r.w, r.h };
			} else {
				item2->rect = r;
			}
		}
	}
	return YES;
}

- (BOOL)Script_SetCvarToCvar:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *cvar, *val;
	if ((cvar = UD_String_Parse(args)) && (val = UD_String_Parse(args))) {
		[dc setCvar:cvar value:[dc cvarString:val]];
	}
	return YES;
}

/// group/name scaled at once (a transition of no time)
- (BOOL)Script_Scale:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	float scale;
	if ((name = UD_String_Parse(args))) {
		name = UDNameOrCvar(name, dc);
		NSArray<UDMenuItem *> *items = [parent itemsMatchingGroup:name];
		if (Float_Parse(args, &scale)) {
			for (UDMenuItem *itemFound in items) {
				UDMenuRect rectTo;
				rectTo.h = itemFound->rect.h * scale;
				rectTo.w = itemFound->rect.w * scale;
				rectTo.x = itemFound->rect.x + ((itemFound->rect.h - rectTo.h) / 2);
				rectTo.y = itemFound->rect.y + ((itemFound->rect.w - rectTo.w) / 2);
				[self transitionItemsNamed:name from:NULL to:rectTo time:1 amount:1];
			}
		}
	}
	return YES;
}

/// Menu_ItemDisable, in the focused menu
- (BOOL)Script_Disable:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	int value;
	if ((name = UD_String_Parse(args))) {
		name = UDNameOrCvar(name, dc);
		if (Int_Parse(args, &value)) {
			for (UDMenuItem *itemFound in [dc.focusedMenu itemsMatchingGroup:name]) {
				itemFound->disabled = value != 0;
				// Just in case it had focus
				itemFound->flags &= ~WINDOW_MOUSEOVER;
			}
		}
	}
	return YES;
}

/// UI_DeferMenuScript (ui_main.c): VideoSetup with the video changed, its
/// warning menu opened; RulesBackout as ui_rules_backout says
- (BOOL)deferScript:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	// Whats the reason for being deferred?
	if (!(name = UD_String_Parse(args))) {
		return NO;
	}
	if ([name caseInsensitiveCompare:@"VideoSetup"] == NSOrderedSame) {
		NSString *warningMenuName;
		if (!(warningMenuName = UD_String_Parse(args))) {
			return NO;
		}
		BOOL deferred = (int)[dc cvarValue:@"ui_r_modified"] != 0;
		if (deferred) {
			[dc openMenuNamed:warningMenuName];
		}
		return deferred;
	}
	if ([name caseInsensitiveCompare:@"RulesBackout"] == NSOrderedSame) {
		BOOL deferred = (int)[dc cvarValue:@"ui_rules_backout"] != 0;
		[dc setCvar:@"ui_rules_backout" value:@"0"];
		return deferred;
	}
	return NO;
}

/// the rest put off where the game says so: the script stops
- (BOOL)Script_Defer:(const char **)args display:(UDMenuDisplay *)dc {
	if ([self deferScript:args display:dc]) {
		dc.deferredScriptItem = self;
		dc.deferredScript = [[NSString alloc] initWithBytes:*args length:MIN(strlen(*args), (size_t)1023)
		                                           encoding:NSISOLatin1StringEncoding];
		return NO;
	}
	return YES;
}

- (BOOL)Script_RunDeferred:(const char **)args display:(UDMenuDisplay *)dc {
	UDMenuItem *item = dc.deferredScriptItem;
	if (dc.deferredScript.length == 0 || !item) {
		return YES;
	}
	[item runScript:dc.deferredScript display:dc];
	return YES;
}

/// group/name moved to a rectangle (from where it is)
- (BOOL)Script_Transition2:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	UDMenuRect rectTo;
	int time;
	float amt;
	if ((name = UD_String_Parse(args))) {
		if (Rect_Parse(args, &rectTo) && Int_Parse(args, &time) && Float_Parse(args, &amt)) {
			[self transitionItemsNamed:name from:NULL to:rectTo time:time amount:amt];
		} else {
			[dc print:[NSString stringWithFormat:@"WARNING: Script_Transition2: error parsing '%@'", name] file:@"" isError:NO];
		}
	}
	return YES;
}

/// a model's: its bounds and field of view (nothing drawn of it here)
- (BOOL)Script_Transition3:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name = UD_String_Parse(args);
	if (name) {
		for (int i = 0; i < 10; i++) {
			if (!UD_String_Parse(args)) {
				[dc print:[NSString stringWithFormat:@"WARNING: Script_Transition2: error parsing '%@'", name] file:@"" isError:NO];
				return YES;
			}
		}
	}
	return YES;
}

// Jedi Academy single player's

/// Item_ActivateByName: the item no longer inactive
- (BOOL)Script_Activate:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *menuName, *name;
	if ((menuName = UD_String_Parse(args)) && (name = UD_String_Parse(args))) {
		UDMenuItem *item = [[dc menuNamed:menuName] itemNamed:name];
		if (item) item->flags &= ~WINDOW_INACTIVE;
	}
	return YES;
}

/// GoToMenu: what the game saved (Menus_SaveGoToMenu, which it no longer calls)
- (BOOL)Script_OpenGoToMenu:(const char **)args display:(UDMenuDisplay *)dc {
	return YES;
}

- (BOOL)Script_PlayVoice:(const char **)args display:(UDMenuDisplay *)dc {
	(void)UD_String_Parse(args);
	return YES;
}

- (BOOL)Script_StopVoice:(const char **)args display:(UDMenuDisplay *)dc {
	return YES;
}

/// the item's window flags gain the number's
- (BOOL)Script_SetItemFlag:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *itemName, *number;
	if ((itemName = UD_String_Parse(args))) {
		UDMenuItem *item = [parent itemNamed:itemName];
		if ((number = UD_String_Parse(args)) && item) {
			item->flags |= number.intValue;
		}
	}
	return YES;
}

/// Menus_ShowItems: the menu visible, focused, its items shown
- (BOOL)Script_ShowMenu:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *name;
	if ((name = UD_String_Parse(args))) {
		UDMenu *menu = [dc menuNamed:name];
		if (!menu) {
			[dc print:@"WARNING: No menu was found. Could not show items." file:@"" isError:NO];
			return YES;
		}
		menu->flags |= (WINDOW_HASFOCUS | WINDOW_VISIBLE);
		for (UDMenuItem *item in menu.items) {
			item->cvarFlags = CVAR_SHOW;
		}
	}
	return YES;
}

/// the rest run after so many milliseconds (as it is painted): the script stops
- (BOOL)Script_Delay:(const char **)args display:(UDMenuDisplay *)dc {
	int time;
	if (Int_Parse(args, &time)) {
		flags |= WINDOW_SCRIPTWAITING;
		delayTime = dc.realTime + time;
		delayedScript = @(*args);
	} else {
		[dc print:@"WARNING: Script_Delay: error parsing" file:@"" isError:NO];
	}
	return NO;
}

/// the game's feeders: nothing to step through here
- (BOOL)Script_IncrementFeeder:(const char **)args display:(UDMenuDisplay *)dc {
	return YES;
}

- (BOOL)Script_DecrementFeeder:(const char **)args display:(UDMenuDisplay *)dc {
	return YES;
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

/// Script_SetItemColor (Jedi Academy multiplayer's group may be "*cvar")
- (void)scriptSetItemColor:(const char **)args display:(UDMenuDisplay *)dc {
	NSString *itemname, *name;
	float color[4];
	// expecting type of color to set and 4 args for the color
	if ((itemname = UD_String_Parse(args)) && (name = UD_String_Parse(args))) {
		if ([self is:UDMenuJAMP]) itemname = UDNameOrCvar(itemname, dc);
		NSArray<UDMenuItem *> *items = [parent itemsMatchingGroup:itemname];

		if (!Color_Parse(args, color)) {
			return;
		}

		for (UDMenuItem *item2 in items) {
			[item2 setColorNamed:name to:color];
		}
	}
}

/// Menu_TransitionItemByName: the group's items from @a from (Jedi
/// Academy's may give none: the first's rectangle) to @a to.
- (void)transitionItemsNamed:(NSString *)itemName from:(const UDMenuRect *)from to:(UDMenuRect)rectTo
                        time:(int)time amount:(float)amt {
	UDMenuRect rectFrom = { 0, 0, 0, 0 };
	BOOL hasFrom = from != NULL;
	if (hasFrom) rectFrom = *from;
	for (UDMenuItem *item in [parent itemsMatchingGroup:itemName]) {
		if (!hasFrom) {
			rectFrom = item->rect;      // the FIRST one's, for all of them
			hasFrom = YES;
		}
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

/// Script_Transition, Menu_TransitionItemByName
- (void)scriptTransition:(const char **)args {
	UDMenuRect rectFrom, rectTo;
	int time;
	float amt;

	NSString *itemName = UD_String_Parse(args);
	if (itemName) {
		if (Rect_Parse(args, &rectFrom) && Rect_Parse(args, &rectTo) && Int_Parse(args, &time) && Float_Parse(args, &amt)) {
			[self transitionItemsNamed:itemName from:&rectFrom to:rectTo time:time amount:amt];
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
		item->flags = 0;	// err, item is fake here, but we want a valid flag before calling runscript
		[item runScript:menu->onOpen display:self];

		if ([self is:UDMenuJASP] && (item->flags & WINDOW_SCRIPTWAITING)) {
			// in case runscript set waiting, copy it up to the menu
			menu->flags |= WINDOW_SCRIPTWAITING;
			menu->delayedScript = item->delayedScript;
			menu->delayTime = item->delayTime;
		}
	}
	// Jedi Academy's: the next appearance slot's items show now (single
	// player's from the first slot again)
	menu->appearanceTime = 0;
	if ([self is:UDMenuJASP]) menu->appearanceCnt = 0;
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

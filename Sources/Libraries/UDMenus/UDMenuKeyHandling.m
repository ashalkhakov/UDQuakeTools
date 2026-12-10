/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuKeyHandling.m — ui_shared.c's key handling (ioq3), ported. What it
 * asks of the game is not done here: an ownerdraw's keys
 * (DC->ownerDrawHandleKey), the debug mode and screenshot of F11 and F12. A
 * bind item's keys are the display's (UDMenuKeyBindings).
 */

#import "UDMenuKeyHandling.h"
#import "UDMenuKeyBindings.h"
#import "UDMenuKeyCodes.h"
#import "UDMenuCapture.h"
#import "UDMenuPainting.h"
#import "UDMenuScripting.h"

#define DOUBLE_CLICK_DELAY 300

#define SLIDER_WIDTH 96.0
#define SLIDER_THUMB_WIDTH 12.0
#define SLIDER_THUMB_HEIGHT 20.0

/// Rect_ContainsPoint
static BOOL Rect_ContainsPoint(const UDMenuRect *rect, float x, float y) {
	return x > rect->x && x < rect->x + rect->w && y > rect->y && y < rect->y + rect->h;
}

/// Item_CorrectedTextRect
static UDMenuRect Item_CorrectedTextRect(UDMenuItem *item) {
	UDMenuRect rect = { 0 };
	if (item) {
		rect = item->textRect;
		if (rect.w) {
			rect.y -= rect.h;
		}
	}
	return rect;
}

/// UI_SelectForKey: menu item key horizontal action: -1 = previous value,
/// 1 = next value, 0 = no change
static int UI_SelectForKey(int key) {
	switch (key) {
		case Q3_K_MOUSE1:
		case Q3_K_MOUSE3:
		case Q3_K_ENTER:
		case Q3_K_KP_ENTER:
		case Q3_K_RIGHTARROW:
		case Q3_K_KP_RIGHTARROW:
		case Q3_K_JOY1:
		case Q3_K_JOY2:
		case Q3_K_JOY3:
		case Q3_K_JOY4:
			return 1; // next

		case Q3_K_MOUSE2:
		case Q3_K_LEFTARROW:
		case Q3_K_KP_LEFTARROW:
			return -1; // previous
	}

	// no change
	return 0;
}

/// va("%i") or va("%f") of a value, as Item_Multi_HandleKey sets it
static NSString *UDCvarNumber(float value) {
	if (((float)((int) value)) == value) {
		return [NSString stringWithFormat:@"%i", (int) value];
	}
	return [NSString stringWithFormat:@"%f", value];
}

@implementation UDMenuItem (UDMenuKeyHandling)

- (BOOL)handleKey:(int)key down:(BOOL)down display:(UDMenuDisplay *)dc {
	if (dc.captureItem) {
		dc.captureItem = nil;
		dc.capture = nil;
	} else {
		if (down && (key == Q3_K_MOUSE1 || key == Q3_K_MOUSE2 || key == Q3_K_MOUSE3)) {
			UDMenuCapture *capture = [UDMenuCapture captureOfItem:self key:key display:dc];
			if (capture) {
				dc.capture = capture;
				dc.captureItem = self;
			}
		}
	}

	if (!down) {
		return NO;
	}

	switch (type) {
		case ITEM_TYPE_BUTTON:
		case ITEM_TYPE_RADIOBUTTON:
		case ITEM_TYPE_CHECKBOX:
			return NO;
		case ITEM_TYPE_EDITFIELD:
		case ITEM_TYPE_NUMERICFIELD:
			//return Item_TextField_HandleKey(item, key);
			return NO;
		case ITEM_TYPE_COMBO:
			return NO;
		case ITEM_TYPE_LISTBOX:
			return [self listBoxHandleKey:key down:down force:NO display:dc];
		case ITEM_TYPE_YESNO:
			return [self yesNoHandleKey:key display:dc];
		case ITEM_TYPE_MULTI:
			return [self multiHandleKey:key display:dc];
		case ITEM_TYPE_OWNERDRAW:
			return [dc ownerDrawHandleKey:ownerDraw flags:ownerDrawFlags special:&special key:key];
		case ITEM_TYPE_BIND:
			return [self bindHandleKey:key down:down display:dc];
		case ITEM_TYPE_SLIDER:
			return [self sliderHandleKey:key down:down display:dc];
		default:
			return NO;
	}
}

- (void)runAction:(UDMenuDisplay *)dc {
	[self runScript:action display:dc];
}

/// the list's cursor at @a cursorPos, shown, selected
static void UDListBoxMoveCursor(UDMenuItem *item, UDMenuListBox *listPtr, int viewmax, UDMenuDisplay *dc) {
	if (listPtr->cursorPos < listPtr->startPos) {
		listPtr->startPos = listPtr->cursorPos;
	}
	if (listPtr->cursorPos >= listPtr->startPos + viewmax) {
		listPtr->startPos = listPtr->cursorPos - viewmax + 1;
	}
	item->cursorPos = listPtr->cursorPos;
	[dc feederSelection:item->special index:item->cursorPos];
}

- (BOOL)listBoxHandleKey:(int)key down:(BOOL)down force:(BOOL)force display:(UDMenuDisplay *)dc {
	UDMenuListBox *listPtr = self.listBox;
	if (listPtr == nil) {
		return NO;
	}
	int count = [dc feederCount:special];
	int max, viewmax;

	if (force || (Rect_ContainsPoint(&rect, dc.cursorX, dc.cursorY) && flags & WINDOW_HASFOCUS)) {
		max = [self listBoxMaxScroll:dc];
		if (flags & WINDOW_HORIZONTAL) {
			viewmax = (rect.w / listPtr->elementWidth);
			if (key == Q3_K_LEFTARROW || key == Q3_K_KP_LEFTARROW) {
				if (!listPtr->notselectable) {
					listPtr->cursorPos--;
					if (listPtr->cursorPos < 0) {
						listPtr->cursorPos = 0;
					}
					UDListBoxMoveCursor(self, listPtr, viewmax, dc);
				}
				else {
					listPtr->startPos--;
					if (listPtr->startPos < 0)
						listPtr->startPos = 0;
				}
				return YES;
			}
			if (key == Q3_K_RIGHTARROW || key == Q3_K_KP_RIGHTARROW) {
				if (!listPtr->notselectable) {
					listPtr->cursorPos++;
					if (listPtr->cursorPos < listPtr->startPos) {
						listPtr->startPos = listPtr->cursorPos;
					}
					if (listPtr->cursorPos >= count) {
						listPtr->cursorPos = count-1;
					}
					UDListBoxMoveCursor(self, listPtr, viewmax, dc);
				}
				else {
					listPtr->startPos++;
					if (listPtr->startPos >= count)
						listPtr->startPos = count-1;
				}
				return YES;
			}
		}
		else {
			viewmax = (rect.h / listPtr->elementHeight);
			if (key == Q3_K_UPARROW || key == Q3_K_KP_UPARROW) {
				if (!listPtr->notselectable) {
					listPtr->cursorPos--;
					if (listPtr->cursorPos < 0) {
						listPtr->cursorPos = 0;
					}
					UDListBoxMoveCursor(self, listPtr, viewmax, dc);
				}
				else {
					listPtr->startPos--;
					if (listPtr->startPos < 0)
						listPtr->startPos = 0;
				}
				return YES;
			}
			if (key == Q3_K_DOWNARROW || key == Q3_K_KP_DOWNARROW) {
				if (!listPtr->notselectable) {
					listPtr->cursorPos++;
					if (listPtr->cursorPos < listPtr->startPos) {
						listPtr->startPos = listPtr->cursorPos;
					}
					if (listPtr->cursorPos >= count) {
						listPtr->cursorPos = count-1;
					}
					UDListBoxMoveCursor(self, listPtr, viewmax, dc);
				}
				else {
					listPtr->startPos++;
					if (listPtr->startPos > max)
						listPtr->startPos = max;
				}
				return YES;
			}
		}

		// Use mouse wheel in vertical and horizontal menus.
		// If scrolling 3 items would replace over half of the
		// displayed items, only scroll 1 item at a time.
		if (key == Q3_K_MWHEELUP) {
			int scroll = viewmax < 6 ? 1 : 3;
			listPtr->startPos -= scroll;
			if (listPtr->startPos < 0) {
				listPtr->startPos = 0;
			}
			return YES;
		}
		if (key == Q3_K_MWHEELDOWN) {
			int scroll = viewmax < 6 ? 1 : 3;
			listPtr->startPos += scroll;
			if (listPtr->startPos > max) {
				listPtr->startPos = max;
			}
			return YES;
		}

		// mouse hit
		if (key == Q3_K_MOUSE1 || key == Q3_K_MOUSE2) {
			if (flags & WINDOW_LB_LEFTARROW) {
				listPtr->startPos--;
				if (listPtr->startPos < 0) {
					listPtr->startPos = 0;
				}
			} else if (flags & WINDOW_LB_RIGHTARROW) {
				// one down
				listPtr->startPos++;
				if (listPtr->startPos > max) {
					listPtr->startPos = max;
				}
			} else if (flags & WINDOW_LB_PGUP) {
				// page up
				listPtr->startPos -= viewmax;
				if (listPtr->startPos < 0) {
					listPtr->startPos = 0;
				}
			} else if (flags & WINDOW_LB_PGDN) {
				// page down
				listPtr->startPos += viewmax;
				if (listPtr->startPos > max) {
					listPtr->startPos = max;
				}
			} else if (flags & WINDOW_LB_THUMB) {
				// Display_SetCaptureItem(item);
			} else {
				// select an item
				if (dc.realTime < dc.lastListBoxClickTime && listPtr->doubleClick) {
					[self runScript:listPtr->doubleClick display:dc];
				}
				dc.lastListBoxClickTime = dc.realTime + DOUBLE_CLICK_DELAY;
				if (cursorPos != listPtr->cursorPos) {
					cursorPos = listPtr->cursorPos;
					[dc feederSelection:special index:cursorPos];
				}
			}
			return YES;
		}
		if (key == Q3_K_HOME || key == Q3_K_KP_HOME) {
			// home
			listPtr->startPos = 0;
			return YES;
		}
		if (key == Q3_K_END || key == Q3_K_KP_END) {
			// end
			listPtr->startPos = max;
			return YES;
		}
		if (key == Q3_K_PGUP || key == Q3_K_KP_PGUP) {
			// page up
			if (!listPtr->notselectable) {
				listPtr->cursorPos -= viewmax;
				if (listPtr->cursorPos < 0) {
					listPtr->cursorPos = 0;
				}
				UDListBoxMoveCursor(self, listPtr, viewmax, dc);
			}
			else {
				listPtr->startPos -= viewmax;
				if (listPtr->startPos < 0) {
					listPtr->startPos = 0;
				}
			}
			return YES;
		}
		if (key == Q3_K_PGDN || key == Q3_K_KP_PGDN) {
			// page down
			if (!listPtr->notselectable) {
				listPtr->cursorPos += viewmax;
				if (listPtr->cursorPos < listPtr->startPos) {
					listPtr->startPos = listPtr->cursorPos;
				}
				if (listPtr->cursorPos >= count) {
					listPtr->cursorPos = count-1;
				}
				UDListBoxMoveCursor(self, listPtr, viewmax, dc);
			}
			else {
				listPtr->startPos += viewmax;
				if (listPtr->startPos > max) {
					listPtr->startPos = max;
				}
			}
			return YES;
		}
	}
	return NO;
}

/// Item_YesNo_HandleKey
- (BOOL)yesNoHandleKey:(int)key display:(UDMenuDisplay *)dc {
	if (cvar) {
		BOOL doAction = NO;
		if (key == Q3_K_MOUSE1 || key == Q3_K_MOUSE2 || key == Q3_K_MOUSE3) {
			if (Rect_ContainsPoint(&rect, dc.cursorX, dc.cursorY) && flags & WINDOW_HASFOCUS) {
				doAction = YES;
			}
		} else if (UI_SelectForKey(key) != 0) {
			doAction = YES;
		}
		if (doAction) {
			[dc setCvar:cvar value:[NSString stringWithFormat:@"%i", ![dc cvarValue:cvar]]];
			return YES;
		}
	}

	return NO;
}

/// Item_Multi_FindCvarByValue
- (int)multiFindCvarByValue:(UDMenuDisplay *)dc {
	UDMenuMulti *multiPtr = self.multi;
	if (multiPtr && cvar) {
		NSString *buff = nil;
		float value = 0;
		if (multiPtr->strDef) {
			buff = [dc cvarString:cvar];
		} else {
			value = [dc cvarValue:cvar];
		}
		for (int i = 0; i < multiPtr->count; i++) {
			if (multiPtr->strDef) {
				if (multiPtr->cvarStr[i] && [buff caseInsensitiveCompare:multiPtr->cvarStr[i]] == NSOrderedSame) {
					return i;
				}
			} else {
				if (multiPtr->cvarValue[i] == value) {
					return i;
				}
			}
		}
	}
	return 0;
}

/// Item_Multi_HandleKey
- (BOOL)multiHandleKey:(int)key display:(UDMenuDisplay *)dc {
	UDMenuMulti *multiPtr = self.multi;
	if (multiPtr) {
		if (cvar) {
			int select = 0;
			if (key == Q3_K_MOUSE1 || key == Q3_K_MOUSE2 || key == Q3_K_MOUSE3) {
				if (Rect_ContainsPoint(&rect, dc.cursorX, dc.cursorY) && flags & WINDOW_HASFOCUS) {
					select = (key == Q3_K_MOUSE2) ? -1 : 1;
				}
			} else {
				select = UI_SelectForKey(key);
			}
			if (select != 0) {
				int current = [self multiFindCvarByValue:dc] + select;
				int max = multiPtr->count;  // Item_Multi_CountSettings
				if (current < 0) {
					current = max-1;
				} else if (current >= max) {
					current = 0;
				}

				if (multiPtr->videoMode) {
					if (multiPtr->cvarValue[current] != -1) {
						[dc setCvar:@"r_mode" value:[NSString stringWithFormat:@"%i", (int) multiPtr->cvarValue[current]]];
					} else {
						// "<w>x<h>"
						NSString *mode = multiPtr->cvarStr[current] ?: @"";
						NSRange x = [mode rangeOfString:@"x"];
						int w = atoi([mode substringToIndex:x.location == NSNotFound ? mode.length : MIN(x.location, 7)].UTF8String);
						int h = x.location == NSNotFound ? 0 : atoi([mode substringFromIndex:NSMaxRange(x)].UTF8String);

						[dc setCvar:@"r_mode" value:@"-1"];
						[dc setCvar:@"r_customwidth" value:[NSString stringWithFormat:@"%i", w]];
						[dc setCvar:@"r_customheight" value:[NSString stringWithFormat:@"%i", h]];
					}
				}

				if (multiPtr->strDef) {
					[dc setCvar:cvar value:multiPtr->cvarStr[current] ?: @""];
				} else {
					[dc setCvar:cvar value:UDCvarNumber(multiPtr->cvarValue[current])];
				}
				return YES;
			}
		}
	}
	return NO;
}

- (BOOL)textFieldHandleKey:(int)key display:(UDMenuDisplay *)dc {
	char buff[1024];
	int len;
	UDMenuItem *newItem = nil;
	UDMenuEditField *editPtr = self.editField;

	if (cvar && editPtr) {

		memset(buff, 0, sizeof(buff));
		NSData *value = [[dc cvarString:cvar] dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES];
		memcpy(buff, value.bytes, MIN(value.length, sizeof(buff) - 1));
		len = (int)strlen(buff);
		if (editPtr->maxChars && len > editPtr->maxChars) {
			len = editPtr->maxChars;
		}
		if (key & Q3_K_CHAR_FLAG) {
			key &= ~Q3_K_CHAR_FLAG;


			if (key == 'h' - 'a' + 1) {   // ctrl-h is backspace
				if (cursorPos > 0) {
					memmove(&buff[cursorPos - 1], &buff[cursorPos], len + 1 - cursorPos);
					cursorPos--;
					if (cursorPos < editPtr->paintOffset) {
						editPtr->paintOffset--;
					}
				}
				[self setCvarText:buff display:dc];
				return YES;
			}


			//
			// ignore any non printable chars
			//
			if (key < 32 || !cvar) {
				return YES;
			}

			if (type == ITEM_TYPE_NUMERICFIELD) {
				if (key < '0' || key > '9') {
					return NO;
				}
			}

			if (!dc.overstrikeMode) {
				if ((len == UD_MAX_EDITFIELD - 1) || (editPtr->maxChars && len >= editPtr->maxChars)) {
					return YES;
				}
				memmove(&buff[cursorPos + 1], &buff[cursorPos], len + 1 - cursorPos);
			} else {
				if (editPtr->maxChars && cursorPos >= editPtr->maxChars) {
					return YES;
				}
			}

			buff[cursorPos] = key;

			[self setCvarText:buff display:dc];

			if (cursorPos < len + 1) {
				cursorPos++;
				if (editPtr->maxPaintChars && cursorPos > editPtr->maxPaintChars) {
					editPtr->paintOffset++;
				}
			}

		} else {

			if (key == Q3_K_DEL || key == Q3_K_KP_DEL) {
				if (cursorPos < len) {
					memmove(buff + cursorPos, buff + cursorPos + 1, len - cursorPos);
					[self setCvarText:buff display:dc];
				}
				return YES;
			}

			if (key == Q3_K_RIGHTARROW || key == Q3_K_KP_RIGHTARROW) {
				if (editPtr->maxPaintChars && cursorPos >= editPtr->maxPaintChars && cursorPos < len) {
					cursorPos++;
					editPtr->paintOffset++;
					return YES;
				}
				if (cursorPos < len) {
					cursorPos++;
				}
				return YES;
			}

			if (key == Q3_K_LEFTARROW || key == Q3_K_KP_LEFTARROW) {
				if (cursorPos > 0) {
					cursorPos--;
				}
				if (cursorPos < editPtr->paintOffset) {
					editPtr->paintOffset--;
				}
				return YES;
			}

			if (key == Q3_K_HOME || key == Q3_K_KP_HOME) {
				cursorPos = 0;
				editPtr->paintOffset = 0;
				return YES;
			}

			if (key == Q3_K_END || key == Q3_K_KP_END) {
				cursorPos = len;
				if (cursorPos > editPtr->maxPaintChars) {
					editPtr->paintOffset = len - editPtr->maxPaintChars;
				}
				return YES;
			}

			if (key == Q3_K_INS || key == Q3_K_KP_INS) {
				dc.overstrikeMode = !dc.overstrikeMode;
				return YES;
			}
		}

		if (key == Q3_K_TAB || key == Q3_K_DOWNARROW || key == Q3_K_KP_DOWNARROW) {
			newItem = [parent setNextCursorItem:dc];
			if (newItem && (newItem->type == ITEM_TYPE_EDITFIELD || newItem->type == ITEM_TYPE_NUMERICFIELD)) {
				dc.editItem = newItem;
			}
		}

		if (key == Q3_K_UPARROW || key == Q3_K_KP_UPARROW) {
			newItem = [parent setPrevCursorItem:dc];
			if (newItem && (newItem->type == ITEM_TYPE_EDITFIELD || newItem->type == ITEM_TYPE_NUMERICFIELD)) {
				dc.editItem = newItem;
			}
		}

		if (key == Q3_K_ENTER || key == Q3_K_KP_ENTER || key == Q3_K_ESCAPE) {
			return NO;
		}

		return YES;
	}
	return NO;
}

/// DC->setCVar( item->cvar, buff )
- (void)setCvarText:(const char *)buff display:(UDMenuDisplay *)dc {
	[dc setCvar:cvar value:[[NSString alloc] initWithBytes:buff length:strlen(buff) encoding:NSISOLatin1StringEncoding] ?: @""];
}

- (int)sliderOverX:(float)x y:(float)y display:(UDMenuDisplay *)dc {
	UDMenuRect r;

	r.x = [self sliderThumbPosition:dc] - (SLIDER_THUMB_WIDTH / 2);
	r.y = rect.y - 2;
	r.w = SLIDER_THUMB_WIDTH;
	r.h = SLIDER_THUMB_HEIGHT;

	if (Rect_ContainsPoint(&r, x, y)) {
		return WINDOW_LB_THUMB;
	}
	return 0;
}

/// Item_Slider_HandleKey
- (BOOL)sliderHandleKey:(int)key down:(BOOL)down display:(UDMenuDisplay *)dc {
	float x, value, width, work;

	if (cvar) {
		if (key == Q3_K_MOUSE1 || key == Q3_K_MOUSE2 || key == Q3_K_MOUSE3) {
			UDMenuEditField *editDef = self.editField;
			if (editDef && Rect_ContainsPoint(&rect, dc.cursorX, dc.cursorY) && flags & WINDOW_HASFOCUS) {
				UDMenuRect testRect;
				width = SLIDER_WIDTH;
				if (text) {
					x = textRect.x + textRect.w + 8;
				} else {
					x = rect.x;
				}

				testRect = rect;
				testRect.x = x;
				value = (float)SLIDER_THUMB_WIDTH / 2;
				testRect.x -= value;
				testRect.w = (SLIDER_WIDTH + (float)SLIDER_THUMB_WIDTH / 2);
				if (Rect_ContainsPoint(&testRect, dc.cursorX, dc.cursorY)) {
					work = dc.cursorX - x;
					value = work / width;
					value *= (editDef->maxVal - editDef->minVal);
					value += editDef->minVal;
					[dc setCvar:cvar value:[NSString stringWithFormat:@"%f", value]];
					return YES;
				}
			}
		} else {
			int select = UI_SelectForKey(key);
			if (select != 0) {
				UDMenuEditField *editDef = self.editField;
				if (editDef) {
					// 20 is number of steps
					value = [dc cvarValue:cvar] + (((editDef->maxVal - editDef->minVal)/20) * select);

					if (value < editDef->minVal)
						value = editDef->minVal;
					else if (value > editDef->maxVal)
						value = editDef->maxVal;

					[dc setCvar:cvar value:[NSString stringWithFormat:@"%f", value]];
					return YES;
				}
			}
		}
	}
	// DC->Print("slider handle key exit\n")
	return NO;
}

/// Item_Bind_HandleKey: waiting for the key, Escape ending the wait,
/// Backspace unbinding its command, another key bound to it (the UI's
/// g_bindings, the client's keys: UDMenuKeyBindings).
- (BOOL)bindHandleKey:(int)key down:(BOOL)down display:(UDMenuDisplay *)dc {
	if (!dc.waitingForKey) {
		if (down && ((key == Q3_K_MOUSE1 && Rect_ContainsPoint(&rect, dc.cursorX, dc.cursorY))
				|| key == Q3_K_ENTER || key == Q3_K_KP_ENTER || key == Q3_K_JOY1 || key == Q3_K_JOY2 || key == Q3_K_JOY3 || key == Q3_K_JOY4)) {
			dc.waitingForKey = YES;
			dc.bindItem = self;
		}
		return YES;
	}
	else {
		if (dc.bindItem == nil) {
			return YES;
		}

		if (key & Q3_K_CHAR_FLAG) {
			return YES;
		}

		switch (key) {
			case Q3_K_ESCAPE:
				dc.waitingForKey = NO;
				return YES;

			case Q3_K_BACKSPACE:
				[dc.controls unbindCommand:cvar ?: @"" keys:dc.keyBindings];
				[dc.controls setConfig:dc.keyBindings];
				dc.waitingForKey = NO;
				dc.bindItem = nil;
				return YES;

			case '`':
				return YES;
		}
	}

	[dc.controls bindKey:key toCommand:cvar ?: @"" keys:dc.keyBindings];
	[dc.controls setConfig:dc.keyBindings];
	dc.waitingForKey = NO;

	return YES;
}

@end

@implementation UDMenu (UDMenuKeyHandling)

- (UDMenuItem *)setPrevCursorItem:(UDMenuDisplay *)dc {
	BOOL wrapped = NO;
	int oldCursor = cursorItem;
	int itemCount = (int)self.items.count;

	if (cursorItem < 0) {
		cursorItem = itemCount-1;
		wrapped = YES;
	}

	while (cursorItem > -1) {

		cursorItem--;
		if (cursorItem < 0 && !wrapped) {
			wrapped = YES;
			cursorItem = itemCount -1;
		}
		if (cursorItem < 0) {
			// the engine reads items[-1] here
			break;
		}

		UDMenuItem *item = self.items[cursorItem];
		if ([item setFocusX:dc.cursorX y:dc.cursorY display:dc]) {
			[self handleMouseMoveX:item->rect.x + 1 y:item->rect.y + 1 display:dc];
			return item;
		}
	}
	cursorItem = oldCursor;
	return nil;
}

- (UDMenuItem *)setNextCursorItem:(UDMenuDisplay *)dc {
	BOOL wrapped = NO;
	int oldCursor = cursorItem;
	int itemCount = (int)self.items.count;

	if (cursorItem == -1) {
		cursorItem = 0;
		wrapped = YES;
	}

	while (cursorItem < itemCount) {

		cursorItem++;
		if (cursorItem >= itemCount && !wrapped) {
			wrapped = YES;
			cursorItem = 0;
		}
		if (cursorItem >= itemCount) {
			// the engine reads items[itemCount] here
			break;
		}
		UDMenuItem *item = self.items[cursorItem];
		if ([item setFocusX:dc.cursorX y:dc.cursorY display:dc]) {
			[self handleMouseMoveX:item->rect.x + 1 y:item->rect.y + 1 display:dc];
			return item;
		}

	}

	cursorItem = oldCursor;
	return nil;
}

- (void)handleOutOfBoundsClick:(int)key down:(BOOL)down display:(UDMenuDisplay *)dc {
	// basically the behaviour we are looking for is if there are windows in the stack.. see if
	// the cursor is within any of them.. if not close them otherwise activate them and pass the
	// key on.. force a mouse move to activate focus and script stuff
	if (down && flags & WINDOW_OOB_CLICK) {
		[self runCloseScript:dc];
		flags &= ~(WINDOW_HASFOCUS | WINDOW_VISIBLE);
	}

	for (UDMenu *menu in [dc.menus copy]) {
		if ([menu overActiveItemX:dc.cursorX y:dc.cursorY display:dc]) {
			[self runCloseScript:dc];
			flags &= ~(WINDOW_HASFOCUS | WINDOW_VISIBLE);
			[dc activateMenu:menu];
			[menu handleMouseMoveX:dc.cursorX y:dc.cursorY display:dc];
			[menu handleKey:key down:down display:dc];
		}
	}

	// Display_VisibleMenuCount() == 0: DC->Pause( qfalse ), the game's
}

- (BOOL)overActiveItemX:(float)x y:(float)y display:(UDMenuDisplay *)dc {
	if (flags & (WINDOW_VISIBLE | WINDOW_FORCED)) {
		if (Rect_ContainsPoint(&rect, x, y)) {
			for (UDMenuItem *item in self.items) {
				// turn off focus each item
				// menu->items[i].window.flags &= ~WINDOW_HASFOCUS;

				if (!(item->flags & (WINDOW_VISIBLE | WINDOW_FORCED))) {
					continue;
				}

				if (item->flags & WINDOW_DECORATION) {
					continue;
				}

				if (Rect_ContainsPoint(&item->rect, x, y)) {
					UDMenuItem *overItem = item;
					if (overItem->type == ITEM_TYPE_TEXT && overItem->text) {
						UDMenuRect r = Item_CorrectedTextRect(overItem);
						if (Rect_ContainsPoint(&r, x, y)) {
							return YES;
						} else {
							continue;
						}
					} else {
						return YES;
					}
				}
			}

		}
	}
	return NO;
}

- (void)handleKey:(int)key down:(BOOL)down display:(UDMenuDisplay *)dc {
	UDMenuItem *item = nil;

	if (dc.waitingForKey && down) {
		if (dc.bindItem) {
			[dc.bindItem bindHandleKey:key down:down display:dc];
		}
		return;
	}

	if (dc.editingField && down) {
		if (![dc.editItem textFieldHandleKey:key display:dc]) {
			dc.editingField = NO;
			dc.editItem = nil;
			return;
		} else if (key == Q3_K_MOUSE1 || key == Q3_K_MOUSE2 || key == Q3_K_MOUSE3) {
			dc.editingField = NO;
			dc.editItem = nil;
			[dc mouseMoveX:dc.cursorX y:dc.cursorY];
		} else if (key == Q3_K_TAB || key == Q3_K_UPARROW || key == Q3_K_DOWNARROW) {
			return;
		}
	}

	// see if the mouse is within the window bounds and if so is this a mouse click
	if (down && !(flags & WINDOW_POPUP) && !Rect_ContainsPoint(&rect, dc.cursorX, dc.cursorY)) {
		if (!dc.handlingOutOfBoundsClick && (key == Q3_K_MOUSE1 || key == Q3_K_MOUSE2 || key == Q3_K_MOUSE3)) {
			dc.handlingOutOfBoundsClick = YES;
			[self handleOutOfBoundsClick:key down:down display:dc];
			dc.handlingOutOfBoundsClick = NO;
			return;
		}
	}

	// get the item with focus
	for (UDMenuItem *each in self.items) {
		if (each->flags & WINDOW_HASFOCUS) {
			item = each;
		}
	}

	if (item != nil) {
		if ([item handleKey:key down:down display:dc]) {
			[item runAction:dc];
			return;
		}
	}

	if (!down) {
		return;
	}

	// default handling
	switch (key) {

		case Q3_K_F11:      // the debug mode, where developer is set
		case Q3_K_F12:      // a screenshot, where developer is set
			break;
		case Q3_K_KP_UPARROW:
		case Q3_K_UPARROW:
			[self setPrevCursorItem:dc];
			break;

		case Q3_K_ESCAPE:
			if (!dc.waitingForKey && onESC) {
				UDMenuItem *it = [[UDMenuItem alloc] init];
				it->parent = self;
				[it runScript:onESC display:dc];
			}
			break;
		case Q3_K_TAB:
		case Q3_K_KP_DOWNARROW:
		case Q3_K_DOWNARROW:
			[self setNextCursorItem:dc];
			break;

		case Q3_K_MOUSE1:
		case Q3_K_MOUSE2:
			if (item) {
				if (item->type == ITEM_TYPE_TEXT) {
					UDMenuRect r = Item_CorrectedTextRect(item);
					if (Rect_ContainsPoint(&r, dc.cursorX, dc.cursorY)) {
						[item runAction:dc];
					}
				} else if (item->type == ITEM_TYPE_EDITFIELD || item->type == ITEM_TYPE_NUMERICFIELD) {
					if (Rect_ContainsPoint(&item->rect, dc.cursorX, dc.cursorY)) {
						item->cursorPos = 0;
						dc.editingField = YES;
						dc.editItem = item;
					}
				} else {
					if (Rect_ContainsPoint(&item->rect, dc.cursorX, dc.cursorY)) {
						[item runAction:dc];
					}
				}
			}
			break;

		case Q3_K_JOY1:
		case Q3_K_JOY2:
		case Q3_K_JOY3:
		case Q3_K_JOY4:
		case Q3_K_AUX1:
		case Q3_K_AUX2:
		case Q3_K_AUX3:
		case Q3_K_AUX4:
		case Q3_K_AUX5:
		case Q3_K_AUX6:
		case Q3_K_AUX7:
		case Q3_K_AUX8:
		case Q3_K_AUX9:
		case Q3_K_AUX10:
		case Q3_K_AUX11:
		case Q3_K_AUX12:
		case Q3_K_AUX13:
		case Q3_K_AUX14:
		case Q3_K_AUX15:
		case Q3_K_AUX16:
		case Q3_K_KP_ENTER:
		case Q3_K_ENTER:
			if (item) {
				if (item->type == ITEM_TYPE_EDITFIELD || item->type == ITEM_TYPE_NUMERICFIELD) {
					item->cursorPos = 0;
					dc.editingField = YES;
					dc.editItem = item;
				} else {
					[item runAction:dc];
				}
			}
			break;
	}
}

@end

@implementation UDMenuDisplay (UDMenuKeyHandling)

- (void)keyEvent:(int)key down:(BOOL)down {
	if (self.module == UDMenuModuleCGame) {
		if (!down) {
			return;
		}
		[self handleKey:key down:down x:self.cursorX y:self.cursorY];
		return;
	}
	if (self.menus.count > 0) {
		UDMenu *menu = self.focusedMenu;
		if (menu) {
			if (key == Q3_K_ESCAPE && down && !self.anyFullScreenVisible) {
				[self closeAll];
			} else {
				[menu handleKey:key down:down display:self];
			}
		}
		// else: the UI lets go of the keys (trap_Key_SetCatcher), the game's
	}
}

- (void)handleKey:(int)key down:(BOOL)down x:(float)x y:(float)y {
	UDMenu *menu = [self menuAtX:x y:y];
	if (menu == nil) {
		menu = self.focusedMenu;
	}
	if (menu) {
		[menu handleKey:key down:down display:self];
	}
}

- (UDMenu *)menuAtX:(float)x y:(float)y {
	for (UDMenu *menu in self.menus) {
		if (Rect_ContainsPoint(&menu->rect, x, y)) {
			return menu;
		}
	}
	return nil;
}

- (BOOL)anyFullScreenVisible {
	for (UDMenu *menu in self.menus) {
		if (menu->flags & WINDOW_VISIBLE && menu->fullScreen) {
			return YES;
		}
	}
	return NO;
}

- (int)visibleMenuCount {
	int count = 0;
	for (UDMenu *menu in self.menus) {
		if (menu->flags & (WINDOW_FORCED | WINDOW_VISIBLE)) {
			count++;
		}
	}
	return count;
}

@end

/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuPainting.m — ui_shared.c's painting (ioq3), ported: Fade,
 * Window_Paint, Item_Paint and the item types' paint, Menu_Paint. What
 * draws the game's own state (a model's scene, an ownerdraw's picture, a
 * feeder's lists, a key's binding) asks the display context, which has none.
 */

#import "UDMenuPainting.h"
#import "UDMenuDisplay.h"
#import "UDMenuScripting.h"

#define SCROLLBAR_SIZE 16.0
#define SLIDER_WIDTH 96.0
#define SLIDER_HEIGHT 16.0
#define SLIDER_THUMB_WIDTH 12.0
#define SLIDER_THUMB_HEIGHT 20.0
#define BLINK_DIVISOR 200
#define PULSE_DIVISOR 75
#define SCREEN_WIDTH 640
#define SCREEN_HEIGHT 480

/*
=================
LerpColor
=================
*/
static void LerpColor(const float *a, const float *b, float *c, float t)
{
	int i;

	// lerp and clamp each component
	for (i=0; i<4; i++)
	{
		c[i] = a[i] + t*(b[i]-a[i]);
		if (c[i] < 0)
			c[i] = 0;
		else if (c[i] > 1.0)
			c[i] = 1.0;
	}
}

/// The focus color's pulse (or the fore color's blink): LerpColor between
/// @a color and 0.8 of it, by the time.
static void UDPulse(const float *color, float *newColor, UDMenuDisplay *dc) {
	float lowLight[4];
	lowLight[0] = 0.8 * color[0];
	lowLight[1] = 0.8 * color[1];
	lowLight[2] = 0.8 * color[2];
	lowLight[3] = 0.8 * color[3];
	LerpColor(color, lowLight, newColor, 0.5+0.5*sin(dc.realTime / PULSE_DIVISOR));
}

/// A C string's text, Latin-1, as a menu's is.
static NSString *UDLatin1(const char *text) {
	return [[NSString alloc] initWithCString:text encoding:NSISOLatin1StringEncoding] ?: @"";
}

/// A menu's text as the game has it: its bytes, NUL-ended.
static NSData *UDBytes(NSString *text) {
	NSMutableData *bytes = [[text dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:YES] mutableCopy] ?: [NSMutableData data];
	[bytes appendBytes:"" length:1];
	return bytes;
}

@implementation UDMenuWindow (UDMenuPainting)

- (void)fade:(float *)f clamp:(float)clamp offsetTime:(int)offsetTime flags:(BOOL)bFlags
      amount:(float)fadeAmount display:(UDMenuDisplay *)dc {
	if (flags & (WINDOW_FADINGOUT | WINDOW_FADINGIN)) {
		if (dc.realTime > nextTime) {
			nextTime = dc.realTime + offsetTime;
			if (flags & WINDOW_FADINGOUT) {
				*f -= fadeAmount;
				if (bFlags && *f <= 0.0) {
					flags &= ~(WINDOW_FADINGOUT | WINDOW_VISIBLE);
				}
			} else {
				*f += fadeAmount;
				if (*f >= clamp) {
					*f = clamp;
					if (bFlags) {
						flags &= ~WINDOW_FADINGIN;
					}
				}
			}
		}
	}
}

/// GradientBar_Paint
static void GradientBar_Paint(UDMenuRect *rect, const float *color, UDMenuDisplay *dc) {
	// gradient bar takes two paints
	[dc setColor:color];
	[dc drawHandlePicX:rect->x y:rect->y w:rect->w h:rect->h shader:dc.gradientBar];
	[dc setColor:NULL];
}

- (void)paint:(UDMenuDisplay *)dc fadeAmount:(float)fadeAmount fadeClamp:(float)fadeClamp fadeCycle:(float)fadeCycle {
	float color[4] = {0};
	UDMenuRect fillRect;

	if (style == 0 && border == 0) {
		return;
	}

	fillRect = rect;

	if (border != 0) {
		fillRect.x += borderSize;
		fillRect.y += borderSize;
		fillRect.w -= borderSize + 1;
		fillRect.h -= borderSize + 1;
	}

	id hBackground = [dc shaderNamed:background];
	if (style == WINDOW_STYLE_FILLED) {
		// box, but possible a shader that needs filled
		if (hBackground) {
			[self fade:&backColor[3] clamp:fadeClamp offsetTime:(int)fadeCycle flags:YES amount:fadeAmount display:dc];
			[dc setColor:backColor];
			[dc drawHandlePicX:fillRect.x y:fillRect.y w:fillRect.w h:fillRect.h shader:hBackground];
			[dc setColor:NULL];
		} else {
			[dc fillRectX:fillRect.x y:fillRect.y w:fillRect.w h:fillRect.h color:backColor];
		}
	} else if (style == WINDOW_STYLE_GRADIENT) {
		GradientBar_Paint(&fillRect, backColor, dc);
		// gradient bar
	} else if (style == WINDOW_STYLE_SHADER) {
		// Jedi Academy's player colour (single player's, multiplayer's UI)
		BOOL player = (flags & WINDOW_PLAYERCOLOR)
		              && ([dc is:UDMenuJASP] || ([dc is:UDMenuJAMP] && dc.module == UDMenuModuleUI));
		if (player) {
			float playerColor[4] = {
				atoi([dc cvarString:@"ui_char_color_red"].UTF8String) / 255.0f,
				atoi([dc cvarString:@"ui_char_color_green"].UTF8String) / 255.0f,
				atoi([dc cvarString:@"ui_char_color_blue"].UTF8String) / 255.0f,
				1.0f
			};
			[dc setColor:playerColor];
		}
		if ((flags & WINDOW_FORECOLORSET) && !(player && [dc is:UDMenuJASP])) {
			[dc setColor:foreColor];
		}
		[dc drawHandlePicX:fillRect.x y:fillRect.y w:fillRect.w h:fillRect.h shader:hBackground];
		[dc setColor:NULL];
	} else if (style == WINDOW_STYLE_TEAMCOLOR && ![dc is:UDMenuJASP]) {
		[dc getTeamColor:color];
		[dc fillRectX:fillRect.x y:fillRect.y w:fillRect.w h:fillRect.h color:color];
	} else if (style == WINDOW_STYLE_CINEMATIC && ![dc is:UDMenuJASP]) {
		if (cinematic == -1) {
			// DC->playCinematic gives -1: no cinematic is played here
			cinematic = -2;
		}
	}

	if (border == WINDOW_BORDER_FULL) {
		// full
		// HACK HACK HACK
		if (style == WINDOW_STYLE_TEAMCOLOR) {
			if (color[0] > 0) {
				// red
				color[0] = 1;
				color[1] = color[2] = .5;

			} else {
				color[2] = 1;
				color[0] = color[1] = .5;
			}
			color[3] = 1;
			[dc drawRectX:rect.x y:rect.y w:rect.w h:rect.h size:borderSize color:color];
		} else {
			[dc drawRectX:rect.x y:rect.y w:rect.w h:rect.h size:borderSize color:borderColor];
		}
	} else if (border == WINDOW_BORDER_HORZ) {
		// top/bottom
		[dc setColor:borderColor];
		[dc drawTopBottomX:rect.x y:rect.y w:rect.w h:rect.h size:borderSize];
		[dc setColor:NULL];
	} else if (border == WINDOW_BORDER_VERT) {
		// left right
		[dc setColor:borderColor];
		[dc drawSidesX:rect.x y:rect.y w:rect.w h:rect.h size:borderSize];
		[dc setColor:NULL];
	} else if (border == WINDOW_BORDER_KCGRADIENT) {
		// this is just two gradient bars along each horz edge
		UDMenuRect r = rect;
		r.h = borderSize;
		GradientBar_Paint(&r, borderColor, dc);
		r.y = rect.y + rect.h - 1;
		GradientBar_Paint(&r, borderColor, dc);
	}
}

- (void)toWindowCoordsX:(float *)x y:(float *)y {
	if (border != 0) {
		*x += borderSize;
		*y += borderSize;
	}
	*x += rect.x;
	*y += rect.y;
}

@end

@implementation UDMenuItem (UDMenuPainting)

- (BOOL)enableShowViaCvar:(int)flag display:(UDMenuDisplay *)dc {
	if (enableCvar.length && cvarTest.length) {
		NSString *buff = [dc cvarString:cvarTest];

		// Jedi Academy single player's cvarSubString: the first word listed
		// looked for among the cvar's words
		if (cvarFlags & CVAR_SUBSTRING) {
			NSData *list = UDBytes(enableCvar);
			const char *l = list.bytes;
			NSString *first = UD_String_Parse(&l);
			while (first && [first isEqualToString:@";"]) first = UD_String_Parse(&l);
			BOOL found = NO;
			if (first) {
				NSData *words = UDBytes(buff);
				const char *w = words.bytes;
				NSString *word;
				while ((word = UD_String_Parse(&w))) {
					if ([word caseInsensitiveCompare:first] == NSOrderedSame) {
						found = YES;
						break;
					}
				}
			}
			return (cvarFlags & flag) ? found : !found;
		}

		NSData *script = UDBytes(enableCvar);
		const char *p = script.bytes;
		while (1) {
			// expect value then ; or NULL, NULL ends list
			NSString *val = UD_String_Parse(&p);
			if (val == nil) {
				return (cvarFlags & flag) ? NO : YES;
			}

			if ([val isEqualToString:@";"]) {
				continue;
			}

			// enable it if any of the values are true
			if (cvarFlags & flag) {
				if ([buff caseInsensitiveCompare:val] == NSOrderedSame) {
					return YES;
				}
			} else {
				// disable it if any of the values are true
				if ([buff caseInsensitiveCompare:val] == NSOrderedSame) {
					return NO;
				}
			}
		}
	}
	return YES;
}

/*
Item_SetTextExtents
*/
- (void)setTextExtents:(int *)width height:(int *)height text:(NSString *)aText display:(UDMenuDisplay *)dc {
	NSString *textPtr = aText ?: text;

	if (textPtr == nil) {
		return;
	}

	*width = textRect.w;
	*height = textRect.h;

	// keeps us from computing the widths and heights more than once
	if (*width == 0 || (type == ITEM_TYPE_OWNERDRAW && textalignment == ITEM_ALIGN_CENTER)) {
		int originalWidth = [dc textWidth:(text ? [dc resolvedText:text] : nil) font:font scale:textscale limit:0];

		if (type == ITEM_TYPE_OWNERDRAW && (textalignment == ITEM_ALIGN_CENTER || textalignment == ITEM_ALIGN_RIGHT)) {
			originalWidth += [dc ownerDrawWidth:ownerDraw scale:textscale];
		} else if ((type == ITEM_TYPE_EDITFIELD || ([self is:UDMenuWolfSP] && type == ITEM_TYPE_VALIDFILEFIELD))
		           && textalignment == ITEM_ALIGN_CENTER && cvar) {
			originalWidth += [dc textWidth:[dc cvarString:cvar] font:font scale:textscale limit:0];
		}

		*width = [dc textWidth:textPtr font:font scale:textscale limit:0];
		*height = [dc textHeight:textPtr font:font scale:textscale limit:0];
		textRect.w = *width;
		textRect.h = *height;
		textRect.x = textalignx;
		textRect.y = textaligny;
		if (textalignment == ITEM_ALIGN_RIGHT) {
			textRect.x = textalignx - originalWidth;
		} else if (textalignment == ITEM_ALIGN_CENTER) {
			textRect.x = textalignx - originalWidth / 2;
		}

		[self toWindowCoordsX:&textRect.x y:&textRect.y];
	}
}

/*
Item_TextColor
*/
- (void)textColor:(float *)newColor display:(UDMenuDisplay *)dc {
	UDMenu *menu = parent;

	[self fade:&foreColor[3] clamp:menu->fadeClamp offsetTime:menu->fadeCycle flags:YES amount:menu->fadeAmount display:dc];

	// Jedi Academy single player's: an auto-wrapped text does not pulse,
	// nothing blinks
	BOOL sp = [dc is:UDMenuJASP];
	if ((flags & WINDOW_HASFOCUS) && !(sp && (flags & WINDOW_AUTOWRAPPED))) {
		UDPulse(menu->focusColor, newColor, dc);
	} else if (textStyle == ITEM_TEXTSTYLE_BLINK && !sp && !((dc.realTime/BLINK_DIVISOR) & 1)) {
		UDPulse(foreColor, newColor, dc);
	} else {
		memcpy(newColor, foreColor, sizeof(float) * 4);
		// items can be enabled and disabled based on cvars
	}

	if (enableCvar.length && cvarTest.length) {
		if (cvarFlags & (CVAR_ENABLE | CVAR_DISABLE) && ![self enableShowViaCvar:CVAR_ENABLE display:dc]) {
			memcpy(newColor, menu->disableColor, sizeof(float) * 4);
		}
	}

	// Jedi Academy multiplayer's disable, single player's inactive items
	if ([dc is:UDMenuJAMP] && disabled) {
		memcpy(newColor, menu->disableColor, sizeof(float) * 4);
	}
	if (sp && (flags & WINDOW_INACTIVE)) {
		const float grey[4] = { 0.5f, 0.5f, 0.5f, 1.0f };
		memcpy(newColor, grey, sizeof(grey));
	}
}

/// The text the item shows: its text, else its cvar's value; nil for none.
- (nullable NSString *)paintedText:(UDMenuDisplay *)dc {
	// RTCW single player's: the save game's info the client set
	if ([self is:UDMenuWolfSP] && textSavegameInfo) {
		return [dc cvarString:@"ui_savegameInfo"];
	}
	if (text == nil) {
		if (cvar == nil) {
			return nil;
		}
		// DC->getCVarString( item->cvar, text, sizeof( text ) ): 1024 at most
		NSString *value = [dc cvarString:cvar];
		return value.length > 1023 ? [value substringToIndex:1023] : value;
	}
	// Jedi Academy's @ reference: its string
	return [dc resolvedText:text];
}

/*
Item_Text_AutoWrapped_Paint
*/
- (void)textAutoWrappedPaint:(UDMenuDisplay *)dc {
	char buff[1024];
	const char *p, *newLinePtr;
	int width = 0, height = 0, len, textWidth, newLine, newLineWidth;
	float y;
	float color[4];

	textWidth = 0;
	newLinePtr = NULL;

	NSString *textPtr = [self paintedText:dc];
	if (textPtr == nil || textPtr.length == 0) {
		return;
	}
	if ([dc is:UDMenuJASP]) {
		[self singlePlayerAutoWrappedPaint:textPtr display:dc];
		return;
	}
	[self textColor:color display:dc];
	[self setTextExtents:&width height:&height text:textPtr display:dc];

	NSData *bytes = UDBytes(textPtr);
	y = textaligny;
	len = 0;
	buff[0] = '\0';
	newLine = 0;
	newLineWidth = 0;
	p = bytes.bytes;
	while (p) {
		if (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\0') {
			newLine = len;
			newLinePtr = p+1;
			newLineWidth = textWidth;
		}
		textWidth = [dc textWidth:UDLatin1(buff) font:font scale:textscale limit:0];
		if ( (newLine && textWidth > rect.w) || *p == '\n' || *p == '\0') {
			if (len) {
				if (textalignment == ITEM_ALIGN_LEFT) {
					textRect.x = textalignx;
				} else if (textalignment == ITEM_ALIGN_RIGHT) {
					textRect.x = textalignx - newLineWidth;
				} else if (textalignment == ITEM_ALIGN_CENTER) {
					textRect.x = textalignx - newLineWidth / 2;
				}
				textRect.y = y;
				[self toWindowCoordsX:&textRect.x y:&textRect.y];
				//
				buff[newLine] = '\0';
				[dc drawTextX:textRect.x y:textRect.y font:font scale:textscale color:color text:UDLatin1(buff) adjust:0 limit:0 style:textStyle];
			}
			if (*p == '\0') {
				break;
			}
			// RTCW's: a carriage return at the line's end a space
			if ([self is:UDMenuWolf] && len > 0 && buff[len - 1] == 13) {
				buff[len - 1] = ' ';
			}
			//
			y += height + 5;
			p = newLinePtr;
			len = 0;
			newLine = 0;
			newLineWidth = 0;
			continue;
		}
		if (len >= (int)sizeof(buff) - 1) {
			// the engine's buff overruns here; a line this long is cut
			break;
		}
		buff[len++] = *p++;
		buff[len] = '\0';
	}
}

/*
Item_Text_Wrapped_Paint
*/
- (void)textWrappedPaint:(UDMenuDisplay *)dc {
	char buff[1024];
	const char *p, *start;
	int length;
	int width = 0, height = 0;
	float x, y;
	float color[4];

	// now paint the text and/or any optional images
	// default to left

	NSString *textPtr = [self paintedText:dc];
	if (textPtr == nil || textPtr.length == 0) {
		return;
	}

	[self textColor:color display:dc];
	[self setTextExtents:&width height:&height text:textPtr display:dc];

	NSData *bytes = UDBytes(textPtr);
	x = textRect.x;
	y = textRect.y;
	start = bytes.bytes;
	p = strchr(start, '\r');
	while (p && *p) {
		length = (int)(p-start+1);
		if (length > (int)sizeof(buff)) {
			length = sizeof(buff);
		}
		// Q_strncpyz( buff, start, length )
		strncpy(buff, start, length - 1);
		buff[length - 1] = 0;
		[dc drawTextX:x y:y font:font scale:textscale color:color text:UDLatin1(buff) adjust:0 limit:0 style:textStyle];
		y += height + ([dc is:UDMenuJAMP] ? 2 : 5);   // Jedi Academy multiplayer's lines closer
		start += length;
		p = strchr(p+1, '\r');
	}
	[dc drawTextX:x y:y font:font scale:textscale color:color text:UDLatin1(start) adjust:0 limit:0 style:textStyle];
}

/*
Item_Text_Paint
*/
- (void)textPaint:(UDMenuDisplay *)dc {
	int height = 0, width = 0;
	float color[4];

	if (flags & WINDOW_WRAPPED) {
		[self textWrappedPaint:dc];
		return;
	}
	if (flags & WINDOW_AUTOWRAPPED) {
		[self textAutoWrappedPaint:dc];
		return;
	}

	NSString *textPtr = [self paintedText:dc];
	if (textPtr == nil) {
		return;
	}

	// this needs to go here as it sets extents for cvar types as well
	[self setTextExtents:&width height:&height text:textPtr display:dc];

	if (textPtr.length == 0) {
		return;
	}

	[self textColor:color display:dc];

	[dc drawTextX:textRect.x y:textRect.y font:font scale:textscale color:color text:textPtr adjust:0 limit:0 style:textStyle];

	// Jedi Academy's second text, after the first
	if ([dc is:UDMenuJA] && text2.length) {
		[dc drawTextX:textRect.x + text2alignx y:textRect.y + text2aligny font:font scale:textscale color:color
		         text:[dc resolvedText:text2] adjust:0 limit:0 style:textStyle];
	}
}

/// The color a control's value is in: the focus color pulsing, else its fore color.
- (void)valueColor:(float *)newColor display:(UDMenuDisplay *)dc {
	if (flags & WINDOW_HASFOCUS) {
		UDPulse(parent->focusColor, newColor, dc);
	} else {
		memcpy(newColor, foreColor, sizeof(float) * 4);
	}
}

/*
Item_TextField_Paint
*/
- (void)textFieldPaint:(UDMenuDisplay *)dc {
	float newColor[4];
	int offset;
	UDMenuEditField *editPtr = self.editField;

	[self textPaint:dc];

	NSString *buff = @"";

	if (cvar) {
		buff = [dc cvarString:cvar];
		if ([dc is:UDMenuJAMP]) {
			buff = [dc resolvedText:buff];
		}
	}

	[self valueColor:newColor display:dc];

	int paintOffset = editPtr ? editPtr->paintOffset : 0;
	int maxPaintChars = editPtr ? editPtr->maxPaintChars : 0;
	if ([dc is:UDMenuJA]) {
		// single player's value always after the text's place; the limit in pixels
		offset = ([dc is:UDMenuJASP] || text.length) ? 8 : 0;
		maxPaintChars = (int)rect.w;
	} else {
		// NOTE: offset from the editfield prefix (like "Say: " in limbo menu)
		offset = text.length ? 8 : 0;
	}
	if ([self is:UDMenuWolfMP]) {
		// RTCW multiplayer's: characters dropped at the start until the
		// value fits in the window, the rest placed against its right edge
		int fieldOffset = -1, textLen;
		do {
			fieldOffset++;
			NSUInteger from = (NSUInteger)MAX(paintOffset + fieldOffset, 0);
			textLen = [dc textWidth:(from < buff.length ? [buff substringFromIndex:from] : @"") font:font scale:textscale limit:0];
		} while (textLen + textRect.x + textRect.w + offset > rect.x + rect.w && paintOffset + fieldOffset < (int)buff.length);
		if (fieldOffset) {
			offset += rect.x + rect.w - (textLen + textRect.x + textRect.w + offset);
		}
		paintOffset += fieldOffset;
	}
	NSString *shown = paintOffset >= 0 && paintOffset < (int)buff.length ? [buff substringFromIndex:(NSUInteger)paintOffset] : @"";
	if (flags & WINDOW_HASFOCUS && dc.editingField) {
		char cursor = dc.overstrikeMode ? '_' : '|';
		[dc drawTextWithCursorX:textRect.x + textRect.w + offset y:textRect.y font:font scale:textscale color:newColor text:shown
		              cursorPos:cursorPos - paintOffset cursor:cursor limit:maxPaintChars style:textStyle];
	} else {
		[dc drawTextX:textRect.x + textRect.w + offset y:textRect.y font:font scale:textscale color:newColor text:shown
		       adjust:0 limit:maxPaintChars style:textStyle];
	}
}

/*
Item_YesNo_Paint
*/
- (void)yesNoPaint:(UDMenuDisplay *)dc {
	float newColor[4];
	float value;

	value = (cvar) ? [dc cvarValue:cvar] : 0;

	NSString *yes = @"Yes", *no = @"No";
	if ([dc is:UDMenuJA]) {
		// the strings' words, swapped by invertyesno, in the text colour
		yes = [dc stringEdString:@"MENUS_YES"];
		no = [dc stringEdString:@"MENUS_NO"];
		if (invertYesNo) {
			NSString *swap = yes;
			yes = no;
			no = swap;
		}
		[self textColor:newColor display:dc];
	} else {
		if ([self is:UDMenuWolf]) {
			// DC->getTranslatedString: the English is the words themselves
			yes = @"yes";
			no = @"no";
		}
		[self valueColor:newColor display:dc];
	}

	if (text) {
		[self textPaint:dc];
		[dc drawTextX:textRect.x + textRect.w + 8 y:textRect.y font:font scale:textscale color:newColor text:(value != 0) ? yes : no
		       adjust:0 limit:0 style:textStyle];
	} else {
		[dc drawTextX:textRect.x y:textRect.y font:font scale:textscale color:newColor text:(value != 0) ? yes : no
		       adjust:0 limit:0 style:textStyle];
	}
}

- (NSString *)multiSetting:(UDMenuDisplay *)dc {
	NSString *buff = nil;
	float value = 0;
	int i;
	UDMenuMulti *multiPtr = self.multi;
	if (multiPtr) {
		// Jedi Academy's cvar read only where the item has one
		if (multiPtr->strDef) {
			buff = cvar ? [dc cvarString:cvar] : @"";
		} else {
			value = cvar ? [dc cvarValue:cvar] : 0;
		}
		for (i = 0; i < multiPtr->count; i++) {
			if (multiPtr->strDef) {
				if ([buff caseInsensitiveCompare:multiPtr->cvarStr[i] ?: @""] == NSOrderedSame) {
					return multiPtr->cvarList[i] ?: @"";
				}
			} else {
				if (multiPtr->cvarValue[i] == value) {
					return multiPtr->cvarList[i] ?: @"";
				}
			}
		}
	}
	// Jedi Academy's: a value no row has is "custom"
	return [dc is:UDMenuJA] ? @"@MENUS_CUSTOM" : @"";
}

/*
Item_Multi_Paint
*/
- (void)multiPaint:(UDMenuDisplay *)dc {
	float newColor[4];

	NSString *setting = [self multiSetting:dc];
	float x = textRect.x;
	if ([dc is:UDMenuJA]) {
		// a setting's @ reference resolved; multiplayer's *cvar its value
		if ([dc is:UDMenuJAMP] && [setting hasPrefix:@"*"]) {
			setting = [dc cvarString:[setting substringFromIndex:1]];
		} else {
			setting = [dc resolvedText:setting];
		}
		x += xoffset;
		[self textColor:newColor display:dc];
	} else {
		[self valueColor:newColor display:dc];
	}

	if (text) {
		[self textPaint:dc];
		[dc drawTextX:textRect.x + textRect.w + 8 y:textRect.y font:font scale:textscale color:newColor text:setting adjust:0 limit:0 style:textStyle];
	} else {
		[dc drawTextX:x y:textRect.y font:font scale:textscale color:newColor text:setting adjust:0 limit:0 style:textStyle];
	}
}

- (float)sliderThumbPosition:(UDMenuDisplay *)dc {
	float value, range, x;
	UDMenuEditField *editDef = self.editField;

	if (text) {
		x = textRect.x + textRect.w + 8;
	} else {
		x = rect.x;
	}

	if (!editDef || !cvar) {
		return x;
	}

	value = [dc cvarValue:cvar];

	if (value < editDef->minVal) {
		value = editDef->minVal;
	} else if (value > editDef->maxVal) {
		value = editDef->maxVal;
	}

	range = editDef->maxVal - editDef->minVal;
	value -= editDef->minVal;
	value /= range;
	//value /= (editDef->maxVal - editDef->minVal);
	value *= SLIDER_WIDTH;
	x += value;
	return x;
}

/*
Item_Slider_Paint
*/
- (void)sliderPaint:(UDMenuDisplay *)dc {
	float newColor[4];
	float x, y;

	[self valueColor:newColor display:dc];

	y = rect.y;
	if (text) {
		[self textPaint:dc];
		x = textRect.x + textRect.w + 8;
	} else {
		x = rect.x;
	}
	[dc setColor:newColor];
	// Jedi Academy single player's bar and thumb 2 lower
	float lower = [dc is:UDMenuJASP] ? 2 : 0;
	[dc drawHandlePicX:x y:y + lower w:SLIDER_WIDTH h:SLIDER_HEIGHT shader:dc.sliderBar];

	x = [self sliderThumbPosition:dc];
	[dc drawHandlePicX:x - (SLIDER_THUMB_WIDTH / 2) y:([dc is:UDMenuJASP] ? y + 2 : y - 2)
	                 w:SLIDER_THUMB_WIDTH h:SLIDER_THUMB_HEIGHT shader:dc.sliderThumb];
}

/*
Item_Bind_Paint
*/
- (void)bindPaint:(UDMenuDisplay *)dc {
	float newColor[4], lowLight[4];
	int maxChars = 0;
	UDMenu *menu = parent;
	UDMenuEditField *editPtr = self.editField;
	if (editPtr) {
		maxChars = editPtr->maxPaintChars;
	}

	if (flags & WINDOW_HASFOCUS) {
		if (dc.bindItem == self) {
			lowLight[0] = 0.8f * 1.0f;
			lowLight[1] = 0.8f * 0.0f;
			lowLight[2] = 0.8f * 0.0f;
			lowLight[3] = 0.8f * 1.0f;
		} else {
			lowLight[0] = 0.8f * menu->focusColor[0];
			lowLight[1] = 0.8f * menu->focusColor[1];
			lowLight[2] = 0.8f * menu->focusColor[2];
			lowLight[3] = 0.8f * menu->focusColor[3];
		}
		LerpColor(menu->focusColor, lowLight, newColor, 0.5+0.5*sin(dc.realTime / PULSE_DIVISOR));
	} else if ([dc is:UDMenuJASP]) {
		[self textColor:newColor display:dc];
	} else {
		memcpy(newColor, foreColor, sizeof(newColor));
	}

	if (text) {
		[self textPaint:dc];
		NSString *nameBind = [dc nameOfBinding:cvar ?: @""];
		if ([dc is:UDMenuJA]) {
			// the binding's name made smaller until it ends before the
			// screen's edge, and moved down by the height it lost
			int measureFont = [dc is:UDMenuJASP] ? 0 : font;
			float x = textRect.x + textRect.w + 8;
			float bindScale = textscale;
			while (bindScale > 0 && x + [dc textWidth:nameBind font:measureFont scale:bindScale limit:0] >= SCREEN_WIDTH) {
				bindScale -= 0.05f;
			}
			float down = [dc textHeight:nameBind font:measureFont scale:textscale limit:0]
			           - [dc textHeight:nameBind font:measureFont scale:bindScale limit:0];
			[dc drawTextX:x y:textRect.y + down font:font scale:bindScale color:newColor text:nameBind adjust:0 limit:maxChars style:textStyle];
		} else {
			[dc drawTextX:textRect.x + textRect.w + 8 y:textRect.y font:font scale:textscale color:newColor text:nameBind adjust:0 limit:maxChars style:textStyle];
		}
	} else {
		NSString *fixme = @"FIXME";
		if ([dc is:UDMenuJASP]) {
			// the placeholder and whether the cvar is set
			fixme = [NSString stringWithFormat:@"FIXME %d", (cvar && [dc cvarValue:cvar] != 0) ? 1 : 0];
		}
		[dc drawTextX:textRect.x y:textRect.y font:font scale:textscale color:newColor text:fixme adjust:0 limit:maxChars style:textStyle];
	}
}

/*
Item_Model_Paint: its model turned as time goes; the scene (DC->renderScene)
is the game's renderer's, not drawn here.
*/
- (void)modelPaint:(UDMenuDisplay *)dc {
	UDMenuModel *modelPtr = self.model;

	if (modelPtr == nil) {
		return;
	}

	// use item storage to track
	if (modelPtr->rotationSpeed) {
		if (dc.realTime > nextTime) {
			nextTime = dc.realTime + modelPtr->rotationSpeed;
			modelPtr->angle = (int)(modelPtr->angle + 1) % 360;
		}
	}
	if ([self is:UDMenuWolf]) {
		[self wolfModelFrames:dc];
	}
}

- (int)listBoxMaxScroll:(UDMenuDisplay *)dc {
	UDMenuListBox *listPtr = self.listBox;
	int count = [dc feederCount:special];
	int max;

	if (flags & WINDOW_HORIZONTAL) {
		max = count - (rect.w / listPtr->elementWidth) + 1;
	}
	else {
		max = count - (rect.h / listPtr->elementHeight) + 1;
	}
	if (max < 0) {
		return 0;
	}
	return max;
}

- (int)listBoxThumbPosition:(UDMenuDisplay *)dc {
	float max, pos, size;
	UDMenuListBox *listPtr = self.listBox;

	max = [self listBoxMaxScroll:dc];
	if (flags & WINDOW_HORIZONTAL) {
		size = rect.w - (SCROLLBAR_SIZE * 2) - 2;
		if (max > 0) {
			pos = (size-SCROLLBAR_SIZE) / (float) max;
		} else {
			pos = 0;
		}
		pos *= listPtr->startPos;
		return rect.x + 1 + SCROLLBAR_SIZE + pos;
	}
	else {
		size = rect.h - (SCROLLBAR_SIZE * 2) - 2;
		if (max > 0) {
			pos = (size-SCROLLBAR_SIZE) / (float) max;
		} else {
			pos = 0;
		}
		pos *= listPtr->startPos;
		return rect.y + 1 + SCROLLBAR_SIZE + pos;
	}
}

- (int)listBoxThumbDrawPosition:(UDMenuDisplay *)dc {
	int min, max;

	if (dc.captureItem == self) {
		if (flags & WINDOW_HORIZONTAL) {
			min = rect.x + SCROLLBAR_SIZE + 1;
			max = rect.x + rect.w - 2*SCROLLBAR_SIZE - 1;
			if (dc.cursorX >= min + SCROLLBAR_SIZE/2 && dc.cursorX <= max + SCROLLBAR_SIZE/2) {
				return dc.cursorX - SCROLLBAR_SIZE/2;
			}
			else {
				return [self listBoxThumbPosition:dc];
			}
		}
		else {
			min = rect.y + SCROLLBAR_SIZE + 1;
			max = rect.y + rect.h - 2*SCROLLBAR_SIZE - 1;
			if (dc.cursorY >= min + SCROLLBAR_SIZE/2 && dc.cursorY <= max + SCROLLBAR_SIZE/2) {
				return dc.cursorY - SCROLLBAR_SIZE/2;
			}
			else {
				return [self listBoxThumbPosition:dc];
			}
		}
	}
	else {
		return [self listBoxThumbPosition:dc];
	}
}

/*
Item_ListBox_Paint
*/
- (void)listBoxPaint:(UDMenuDisplay *)dc {
	float x, y, size, thumb;
	int	count, i;
	id image;
	id optionalImage;
	UDMenuListBox *listPtr = self.listBox;
	if (listPtr == nil) {
		return;
	}

	// the listbox is horizontal or vertical and has a fixed size scroll bar going either direction
	// elements are enumerated from the DC and either text or image handles are acquired from the DC as well
	// textscale is used to size the text, textalignx and textaligny are used to size image elements
	// there is no clipping available so only the last completely visible item is painted
	count = [dc feederCount:special];
	// default is vertical if horizontal flag is not here
	if (flags & WINDOW_HORIZONTAL) {
		// draw scrollbar in bottom of the window
		// bar
		x = rect.x + 1;
		y = rect.y + rect.h - SCROLLBAR_SIZE - 1;
		[dc drawHandlePicX:x y:y w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarArrowLeft];
		x += SCROLLBAR_SIZE - 1;
		size = rect.w - (SCROLLBAR_SIZE * 2);
		[dc drawHandlePicX:x y:y w:size+1 h:SCROLLBAR_SIZE shader:dc.scrollBar];
		x += size - 1;
		[dc drawHandlePicX:x y:y w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarArrowRight];
		// thumb
		thumb = [self listBoxThumbDrawPosition:dc];//Item_ListBox_ThumbPosition(item);
		if (thumb > x - SCROLLBAR_SIZE - 1) {
			thumb = x - SCROLLBAR_SIZE - 1;
		}
		[dc drawHandlePicX:thumb y:y w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarThumb];
		//
		listPtr->endPos = listPtr->startPos;
		size = rect.w - 2;
		// items
		// size contains max available space
		if (listPtr->elementStyle == LISTBOX_IMAGE) {
			// fit = 0;
			x = rect.x + 1;
			y = rect.y + 1;
			for (i = listPtr->startPos; i < count; i++) {
				// always draw at least one
				// which may overdraw the box if it is too small for the element
				image = [dc feederItemImage:special index:i];
				if (image) {
					[dc drawHandlePicX:x+1 y:y+1 w:listPtr->elementWidth - 2 h:listPtr->elementHeight - 2 shader:image];
				}

				if (i == cursorPos) {
					[dc drawRectX:x y:y w:listPtr->elementWidth-1 h:listPtr->elementHeight-1 size:borderSize color:borderColor];
				}

				size -= listPtr->elementWidth;
				if (size < listPtr->elementWidth) {
					listPtr->drawPadding = size; //listPtr->elementWidth - size;
					break;
				}
				x += listPtr->elementWidth;
				listPtr->endPos++;
				// fit++;
			}
		} else {
			//
		}
	} else {
		// draw scrollbar to right side of the window
		x = rect.x + rect.w - SCROLLBAR_SIZE - 1;
		y = rect.y + 1;
		[dc drawHandlePicX:x y:y w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarArrowUp];
		y += SCROLLBAR_SIZE - 1;

		listPtr->endPos = listPtr->startPos;
		size = rect.h - (SCROLLBAR_SIZE * 2);
		[dc drawHandlePicX:x y:y w:SCROLLBAR_SIZE h:size+1 shader:dc.scrollBar];
		y += size - 1;
		[dc drawHandlePicX:x y:y w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarArrowDown];
		// thumb
		thumb = [self listBoxThumbDrawPosition:dc];//Item_ListBox_ThumbPosition(item);
		if (thumb > y - SCROLLBAR_SIZE - 1) {
			thumb = y - SCROLLBAR_SIZE - 1;
		}
		[dc drawHandlePicX:x y:thumb w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarThumb];

		// adjust size for item painting
		size = rect.h - 2;
		if (listPtr->elementStyle == LISTBOX_IMAGE) {
			// fit = 0;
			x = rect.x + 1;
			y = rect.y + 1;
			for (i = listPtr->startPos; i < count; i++) {
				// always draw at least one
				// which may overdraw the box if it is too small for the element
				image = [dc feederItemImage:special index:i];
				if (image) {
					[dc drawHandlePicX:x+1 y:y+1 w:listPtr->elementWidth - 2 h:listPtr->elementHeight - 2 shader:image];
				}

				if (i == cursorPos) {
					[dc drawRectX:x y:y w:listPtr->elementWidth - 1 h:listPtr->elementHeight - 1 size:borderSize color:borderColor];
				}

				listPtr->endPos++;
				size -= listPtr->elementWidth;
				if (size < listPtr->elementHeight) {
					listPtr->drawPadding = listPtr->elementHeight - size;
					break;
				}
				y += listPtr->elementHeight;
				// fit++;
			}
		} else {
			x = rect.x + 1;
			y = rect.y + 1;
			for (i = listPtr->startPos; i < count; i++) {
				NSString *itemText;
				// always draw at least one
				// which may overdraw the box if it is too small for the element

				if (listPtr->numColumns > 0) {
					int j;
					for (j = 0; j < listPtr->numColumns; j++) {
						itemText = [dc feederItemText:special index:i column:j optionalImage:&optionalImage];
						if (optionalImage) {
							[dc drawHandlePicX:x + 4 + listPtr->columnInfo[j].pos y:y - 1 + listPtr->elementHeight / 2
							                 w:listPtr->columnInfo[j].width h:listPtr->columnInfo[j].width shader:optionalImage];
						} else if (itemText) {
							[dc drawTextX:x + 4 + listPtr->columnInfo[j].pos y:y + listPtr->elementHeight font:font scale:textscale color:foreColor
							         text:itemText adjust:0 limit:listPtr->columnInfo[j].maxChars style:textStyle];
						}
					}
				} else {
					itemText = [dc feederItemText:special index:i column:0 optionalImage:&optionalImage];
					if (optionalImage) {
						//DC->drawHandlePic(x + 4 + listPtr->elementHeight, y, listPtr->columnInfo[j].width, listPtr->columnInfo[j].width, optionalImage);
					} else if (itemText) {
						[dc drawTextX:x + 4 y:y + listPtr->elementHeight font:font scale:textscale color:foreColor text:itemText adjust:0 limit:0 style:textStyle];
					}
				}

				if (i == cursorPos) {
					[dc fillRectX:x + 2 y:y + 2 w:rect.w - SCROLLBAR_SIZE - 4 h:listPtr->elementHeight color:outlineColor];
				}

				size -= listPtr->elementHeight;
				if (size < listPtr->elementHeight) {
					listPtr->drawPadding = listPtr->elementHeight - size;
					break;
				}
				listPtr->endPos++;
				y += listPtr->elementHeight;
				// fit++;
			}
		}
	}
}

/*
Item_OwnerDraw_Paint
*/
- (void)ownerDrawPaint:(UDMenuDisplay *)dc {
	float color[4];
	UDMenu *menu = parent;
	[self fade:&foreColor[3] clamp:menu->fadeClamp offsetTime:menu->fadeCycle flags:YES amount:menu->fadeAmount display:dc];
	memcpy(color, foreColor, sizeof(color));
	if (numColors > 0) {
		// if the value is within one of the ranges then set color to that, otherwise leave at default
		int i;
		float f = [dc ownerDrawValue:ownerDraw];
		for (i = 0; i < numColors; i++) {
			if (f >= colorRanges[i].low && f <= colorRanges[i].high) {
				memcpy(color, colorRanges[i].color, sizeof(color));
				break;
			}
		}
	}

	if (flags & WINDOW_HASFOCUS) {
		UDPulse(menu->focusColor, color, dc);
	} else if (textStyle == ITEM_TEXTSTYLE_BLINK && !((dc.realTime/BLINK_DIVISOR) & 1)) {
		UDPulse(foreColor, color, dc);
	}

	// RTCW's: the HUD's alpha, unless explicitly ignoring it
	if ([self is:UDMenuWolf] && !(flags & WINDOW_IGNORE_HUDALPHA)) {
		color[3] *= [dc cvarValue:@"cg_hudAlpha"];
	}

	// Jedi Academy multiplayer's disable
	if ([dc is:UDMenuJAMP] && disabled) {
		memcpy(color, menu->disableColor, sizeof(color));
	}

	if (cvarFlags & (CVAR_ENABLE | CVAR_DISABLE) && ![self enableShowViaCvar:CVAR_ENABLE display:dc]) {
		memcpy(color, menu->disableColor, sizeof(color));
	}

	id hBackground = [dc shaderNamed:background];
	if (text) {
		[self textPaint:dc];
		if (text.length) {
			// +8 is an offset kludge to properly align owner draw items that have text combined with them
			[dc ownerDrawItemX:textRect.x + textRect.w + 8 y:rect.y w:rect.w h:rect.h textX:0 textY:textaligny
			         ownerDraw:ownerDraw flags:ownerDrawFlags align:alignment special:special scale:textscale
			             color:color shader:hBackground style:textStyle];
		} else {
			[dc ownerDrawItemX:textRect.x + textRect.w y:rect.y w:rect.w h:rect.h textX:0 textY:textaligny
			         ownerDraw:ownerDraw flags:ownerDrawFlags align:alignment special:special scale:textscale
			             color:color shader:hBackground style:textStyle];
		}
	} else {
		[dc ownerDrawItemX:rect.x y:rect.y w:rect.w h:rect.h textX:textalignx textY:textaligny
		         ownerDraw:ownerDraw flags:ownerDrawFlags align:alignment special:special scale:textscale
		             color:color shader:hBackground style:textStyle];
	}
}

/// Rect_ContainsPoint
static BOOL UDRectContains(const UDMenuRect *r, float x, float y) {
	return x > r->x && x < r->x + r->w && y > r->y && y < r->y + r->h;
}

/*
Jedi Academy's auto-wrapped text, single player's: broken at blanks into the
box's width, scrolled by its cursor position, an ellipsis where cut
*/
- (void)singlePlayerAutoWrappedPaint:(NSString *)textPtr display:(UDMenuDisplay *)dc {
	float color[4];
	const int medium = 0;
	[self textColor:color display:dc];

	if (value == 0 && rect.w > 0) {
		value = (int)lroundf([dc textWidth:textPtr font:medium scale:textscale limit:0] / rect.w);
	}

	// the lines
	NSData *bytes = UDBytes(textPtr);
	const char *s = bytes.bytes;
	int length = (int)strlen(s);
	float maxWidth = rect.w - textalignx;
	NSMutableArray<NSString *> *lines = [NSMutableArray array];
	char buff[1024];
	int start = 0;
	while (start < length) {
		int lastBlank = -1, len = 0, i;
		for (i = start; i < length && len < 1023; i++) {
			if (s[i] == ' ') {
				lastBlank = i;
			}
			buff[len++] = s[i];
			buff[len] = 0;
			if (lastBlank > start && [dc textWidth:UDLatin1(buff) font:medium scale:textscale limit:0] > maxWidth) {
				break;
			}
		}
		if (i < length && len < 1023 && lastBlank > start) {
			// up to the last blank
			buff[lastBlank - start] = 0;
			[lines addObject:UDLatin1(buff)];
			start = lastBlank + 1;
		} else {
			[lines addObject:UDLatin1(buff)];
			start = i;
		}
	}

	int height = [dc textHeight:textPtr font:medium scale:textscale limit:0];
	float y = textaligny;
	for (NSUInteger n = (NSUInteger)MAX(cursorPos, 0); n < lines.count; n++) {
		NSString *line = lines[n];
		if (n == (NSUInteger)cursorPos && cursorPos > 0) {
			line = [@"..." stringByAppendingString:line];
		}
		float nextY = y + height + 4;
		BOOL last = n + 1 < lines.count && nextY + height > rect.h - height;
		if (last) {
			line = [line stringByAppendingString:@"..."];
		}
		int lineWidth = [dc textWidth:line font:medium scale:textscale limit:0];
		textRect.x = textalignx;
		if (textalignment == ITEM_ALIGN_RIGHT) {
			textRect.x = textalignx - lineWidth;
		} else if (textalignment == ITEM_ALIGN_CENTER) {
			textRect.x = textalignx - lineWidth / 2;
		}
		textRect.y = y;
		[self toWindowCoordsX:&textRect.x y:&textRect.y];
		[dc drawTextX:textRect.x y:textRect.y font:font scale:textscale color:color text:line adjust:0 limit:0 style:textStyle];
		if (last) {
			special = 1;
			break;
		}
		y = nextY;
	}
}

/*
Jedi Academy's text scroll: its text broken into lines no wider than the
item less its scroll bar
*/
- (void)textScrollMakeLines:(nullable NSString *)source display:(UDMenuDisplay *)dc {
	UDMenuTextScroll *scrollPtr = self.textScroll;
	NSMutableArray<NSString *> *lines = [NSMutableArray array];
	scrollPtr->lines = lines;
	if (source.length == 0) {
		return;
	}
	float maxWidth = rect.w - SCROLLBAR_SIZE - 10;
	NSData *bytes = UDBytes([dc resolvedText:source]);
	const char *p = bytes.bytes;
	char line[1024];
	int len = 0, lastBreak = 0;
	line[0] = 0;
	while (*p && lines.count < UD_MAX_TEXTSCROLL_LINES) {
		char c = *p;
		if (c == '\n') {
			[lines addObject:UDLatin1(line)];
			len = lastBreak = 0;
			line[0] = 0;
			p++;
			continue;
		}
		if (len == 0 && c == ' ') {
			p++;
			continue;
		}
		line[len++] = c;
		line[len] = 0;
		p++;
		if (c == ' ' || strchr("!?,.;:", c)) {
			lastBreak = len;
		}
		if ([dc textWidth:UDLatin1(line) font:font scale:textscale limit:0] >= maxWidth || len >= 1023) {
			// after the last blank or punctuation, else before the
			// character that made it too wide; the rest read again
			int cut = lastBreak > 0 ? lastBreak : len - 1;
			if (cut <= 0) {
				cut = len;
			}
			p -= len - cut;
			line[cut] = 0;
			[lines addObject:UDLatin1(line)];
			len = lastBreak = 0;
			line[0] = 0;
		}
	}
	if (len > 0 && lines.count < UD_MAX_TEXTSCROLL_LINES) {
		[lines addObject:UDLatin1(line)];
	}
}

/// The most the text scroll's first line can be: the lines less those that
/// fit, plus one, at least 0.
- (int)textScrollMaxScroll {
	UDMenuTextScroll *scrollPtr = self.textScroll;
	int fit = scrollPtr->lineHeight > 0 ? (int)(rect.h / scrollPtr->lineHeight) : 0;
	int max = (int)scrollPtr->lines.count - fit + 1;
	return max < 0 ? 0 : max;
}

/// Where the text scroll's thumb is (and follows the pointer while dragged).
- (float)textScrollThumbPosition:(UDMenuDisplay *)dc {
	UDMenuTextScroll *scrollPtr = self.textScroll;
	if (dc.captureItem == self) {
		float min = rect.y + SCROLLBAR_SIZE + 1;
		float max = rect.y + rect.h - 2 * SCROLLBAR_SIZE - 1;
		if (dc.cursorY >= min + SCROLLBAR_SIZE / 2 && dc.cursorY <= max + SCROLLBAR_SIZE / 2) {
			return dc.cursorY - SCROLLBAR_SIZE / 2;
		}
	}
	float size = rect.h - (SCROLLBAR_SIZE * 2) - 2;
	int max = [self textScrollMaxScroll];
	float pos = max > 0 ? (size - SCROLLBAR_SIZE) / (float)max : 0;
	return rect.y + 1 + SCROLLBAR_SIZE + pos * scrollPtr->startLine;
}

/*
Jedi Academy's text scroll painted: its scroll bar, then its lines from the
first shown
*/
- (void)textScrollPaint:(UDMenuDisplay *)dc {
	UDMenuTextScroll *scrollPtr = self.textScroll;
	if (scrollPtr == nil) {
		return;
	}

	if ([dc is:UDMenuJASP]) {
		[self textScrollMakeLines:(cvar ? [dc cvarString:cvar] : text) display:dc];
	} else if (cvar) {
		[self textScrollMakeLines:[dc cvarString:cvar] display:dc];
	} else if (scrollPtr->lines == nil) {
		[self textScrollMakeLines:text display:dc];
	}

	int count = (int)scrollPtr->lines.count;
	if ([dc is:UDMenuJAMP] || count * scrollPtr->lineHeight > rect.h - 2) {
		float x = rect.x + rect.w - SCROLLBAR_SIZE - 1;
		float y = rect.y + 1;
		[dc drawHandlePicX:x y:y w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarArrowUp];
		y += SCROLLBAR_SIZE - 1;
		float size = rect.h - (SCROLLBAR_SIZE * 2);
		[dc drawHandlePicX:x y:y w:SCROLLBAR_SIZE h:size + 1 shader:dc.scrollBar];
		y += size - 1;
		[dc drawHandlePicX:x y:y w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarArrowDown];
		float thumb = [self textScrollThumbPosition:dc];
		if (thumb > y - SCROLLBAR_SIZE - 1) {
			thumb = y - SCROLLBAR_SIZE - 1;
		}
		[dc drawHandlePicX:x y:thumb w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarThumb];
	}

	float x = rect.x + textalignx + 5;
	float y = rect.y + textaligny + 1;
	float bottom = rect.y + rect.h;
	scrollPtr->endLine = scrollPtr->startLine;
	for (int i = MAX(scrollPtr->startLine, 0); i < count; i++) {
		if (y + scrollPtr->lineHeight > bottom) {
			break;
		}
		[dc drawTextX:x y:y font:font scale:textscale color:foreColor text:scrollPtr->lines[(NSUInteger)i]
		       adjust:0 limit:0 style:textStyle];
		scrollPtr->endLine = i;
		y += scrollPtr->lineHeight;
		if (scrollPtr->lineHeight <= 0) {
			break;
		}
	}
	scrollPtr->drawPadding = (int)(bottom - y);
}

/*
Jedi Academy's description: while the pointer is over the item, its desctext
at the menu's place, in its colour and scale
*/
- (void)descriptionPaint:(UDMenuDisplay *)dc {
	UDMenu *menu = parent;
	const int small2 = 4, medium = 0;
	if (descText.length == 0 || dc.waitingForKey || !UDRectContains(&rect, dc.cursorX, dc.cursorY)) {
		return;
	}
	if ([dc is:UDMenuJASP] && (cvarFlags & (CVAR_ENABLE | CVAR_DISABLE)) && ![self enableShowViaCvar:CVAR_ENABLE display:dc]) {
		return;
	}
	NSString *desc = [dc resolvedText:descText];
	float scale = menu->descScale != 0 ? menu->descScale : 1;
	float x = menu->descX, y = menu->descY;
	int width = [dc textWidth:desc font:small2 scale:scale limit:0];
	if (menu->descAlignment == ITEM_ALIGN_CENTER) {
		float original = scale;
		while (scale > 0 && x + width / 2 > 636) {
			scale -= 0.001f;
			width = [dc textWidth:desc font:small2 scale:scale limit:0];
		}
		if (scale != original) {
			y += [dc textHeight:desc font:medium scale:original limit:0] - [dc textHeight:desc font:medium scale:scale limit:0];
		}
		x -= width / 2;
	} else if (menu->descAlignment == ITEM_ALIGN_RIGHT) {
		x -= width;
	}
	int descStyle = [dc is:UDMenuJASP] ? menu->descTextStyle : textStyle;
	[dc drawTextX:x y:y font:small2 scale:scale color:menu->descColor text:desc adjust:0 limit:0 style:descStyle];
}

/*
Item_Model_Paint's frames (RTCW's model_animplay): stepped as time goes
*/
- (void)wolfModelFrames:(UDMenuDisplay *)dc {
	UDMenuModel *modelPtr = self.model;
	if (modelPtr == nil || asset == nil) {
		return;
	}
	if (modelPtr->frameTime) {	// don't advance on the first frame
		modelPtr->backlerp += ((((float)(dc.realTime - modelPtr->frameTime)) / 1000.0f) * (float)modelPtr->fps);
	}

	if (modelPtr->backlerp > 1) {
		int backLerpWhole = (int)floor(modelPtr->backlerp);

		modelPtr->frame += (backLerpWhole);
		if ((modelPtr->frame - modelPtr->startframe) > modelPtr->numframes && modelPtr->numframes) {
			modelPtr->frame = modelPtr->startframe + modelPtr->frame % modelPtr->numframes;	// todo: ignoring loopframes
		}
		modelPtr->oldframe += (backLerpWhole);
		if ((modelPtr->oldframe - modelPtr->startframe) > modelPtr->numframes && modelPtr->numframes) {
			modelPtr->oldframe = modelPtr->startframe + modelPtr->oldframe % modelPtr->numframes;	// todo: ignoring loopframes
		}
		modelPtr->backlerp = modelPtr->backlerp - backLerpWhole;
	}

	modelPtr->frameTime = dc.realTime;
}

/// Item_Paint's WINDOW_INTRANSITION step of one side: @a client toward
/// @a effect by @a step; done when it is there.
static void UDTransitionStep(float *client, float effect, float step, int *done) {
	if (*client == effect) {
		(*done)++;
	} else {
		if (*client < effect) {
			*client += step;
			if (*client > effect) {
				*client = effect;
				(*done)++;
			}
		} else {
			*client -= step;
			if (*client < effect) {
				*client = effect;
				(*done)++;
			}
		}
	}
}

- (void)paint:(UDMenuDisplay *)dc {
	[self paint:dc draw:YES];
}

/// Item_Paint, which may step its effects without drawing (@a draw NO):
/// whether it would paint (it is visible).
- (BOOL)paint:(UDMenuDisplay *)dc draw:(BOOL)draw {
	UDMenu *menu = parent;
	if (menu == nil) {
		return NO;
	}

	// Jedi Academy single player's script waiting for its time
	if ([dc is:UDMenuJASP] && (flags & WINDOW_SCRIPTWAITING) && dc.realTime >= delayTime) {
		flags &= ~WINDOW_SCRIPTWAITING;
		NSString *rest = delayedScript;
		delayedScript = nil;
		[self runScript:rest display:dc];
	}

	if (flags & WINDOW_ORBITING) {
		if (dc.realTime > nextTime) {
			float rx, ry, a, c, s, w, h;

			nextTime = dc.realTime + offsetTime;
			// translate
			w = rectClient.w / 2;
			h = rectClient.h / 2;
			rx = rectClient.x + w - rectEffects.x;
			ry = rectClient.y + h - rectEffects.y;
			a = 3 * M_PI / 180;
			c = cos(a);
			s = sin(a);
			rectClient.x = (rx * c - ry * s) + rectEffects.x - w;
			rectClient.y = (rx * s + ry * c) + rectEffects.y - h;
			[self updatePosition];
		}
	}

	if (flags & WINDOW_INTRANSITION) {
		if (dc.realTime > nextTime) {
			int done = 0;
			nextTime = dc.realTime + offsetTime;
			// transition the x,y
			UDTransitionStep(&rectClient.x, rectEffects.x, rectEffects2.x, &done);
			UDTransitionStep(&rectClient.y, rectEffects.y, rectEffects2.y, &done);
			UDTransitionStep(&rectClient.w, rectEffects.w, rectEffects2.w, &done);
			UDTransitionStep(&rectClient.h, rectEffects.h, rectEffects2.h, &done);

			[self updatePosition];

			if (done == 4) {
				flags &= ~WINDOW_INTRANSITION;
			}
		}
	}

	if (ownerDrawFlags) {
		if (![dc ownerDrawVisible:ownerDrawFlags]) {
			flags &= ~WINDOW_VISIBLE;
		} else {
			flags |= WINDOW_VISIBLE;
		}
	}

	if (cvarFlags & (CVAR_SHOW | CVAR_HIDE)) {
		if (![self enableShowViaCvar:CVAR_SHOW display:dc]) {
			return NO;
		}
	}

	if (!(flags & WINDOW_VISIBLE)) {
		return NO;
	}

	if (!draw) {
		return YES;
	}

	if ([dc is:UDMenuJA]) {
		[self descriptionPaint:dc];
	}

	// paint the rect first..
	[self paint:dc fadeAmount:menu->fadeAmount fadeClamp:menu->fadeClamp fadeCycle:menu->fadeCycle];

	// the types the games add, numbered alike: RTCW's menu model and file
	// name field, Jedi Academy's text scroll
	if (type == ITEM_TYPE_TEXTSCROLL && [dc is:UDMenuJA]) {
		[self textScrollPaint:dc];
		return YES;
	}
	if (type == ITEM_TYPE_MENUMODEL && [self is:UDMenuWolf]) {
		[self modelPaint:dc];
		return YES;
	}
	if (type == ITEM_TYPE_VALIDFILEFIELD && [self is:UDMenuWolfSP]) {
		[self textFieldPaint:dc];
		return YES;
	}

	switch (type) {
		case ITEM_TYPE_OWNERDRAW:
			[self ownerDrawPaint:dc];
			break;
		case ITEM_TYPE_TEXT:
		case ITEM_TYPE_BUTTON:
			[self textPaint:dc];
			break;
		case ITEM_TYPE_RADIOBUTTON:
			break;
		case ITEM_TYPE_CHECKBOX:
			break;
		case ITEM_TYPE_EDITFIELD:
		case ITEM_TYPE_NUMERICFIELD:
			[self textFieldPaint:dc];
			break;
		case ITEM_TYPE_COMBO:
			break;
		case ITEM_TYPE_LISTBOX:
			[self listBoxPaint:dc];
			break;
		case ITEM_TYPE_MODEL:
			[self modelPaint:dc];
			break;
		case ITEM_TYPE_YESNO:
			[self yesNoPaint:dc];
			break;
		case ITEM_TYPE_MULTI:
			[self multiPaint:dc];
			break;
		case ITEM_TYPE_BIND:
			[self bindPaint:dc];
			break;
		case ITEM_TYPE_SLIDER:
			[self sliderPaint:dc];
			break;
		default:
			break;
	}
	return YES;
}

@end

@implementation UDMenu (UDMenuPainting)

- (void)paint:(UDMenuDisplay *)dc force:(BOOL)forcePaint {
	// Jedi Academy single player's menu waiting for its script
	if ([dc is:UDMenuJASP] && (flags & WINDOW_SCRIPTWAITING) && dc.realTime >= delayTime
	    && ((flags & WINDOW_VISIBLE) || forcePaint)) {
		flags &= ~WINDOW_SCRIPTWAITING;
		NSString *rest = delayedScript;
		delayedScript = nil;
		UDMenuItem *item = [[UDMenuItem alloc] init];
		item->parent = self;
		item.dialect = self.dialect;
		[item runScript:rest display:dc];
		if (item->flags & WINDOW_SCRIPTWAITING) {
			flags |= WINDOW_SCRIPTWAITING;
			delayTime = item->delayTime;
			delayedScript = item->delayedScript;
		}
	}

	if (!(flags & WINDOW_VISIBLE) && !forcePaint) {
		return;
	}

	// Jedi Academy single player's ignores the ownerdraw flags
	if (ownerDrawFlags && ![dc is:UDMenuJASP] && ![dc ownerDrawVisible:ownerDrawFlags]) {
		return;
	}

	if (forcePaint) {
		flags |= WINDOW_FORCED;
	}

	// draw the background if necessary
	if (fullScreen) {
		if ([dc is:UDMenuJASP]) {
			// its back colour over its background, or the white shader
			[dc setColor:backColor];
			[dc drawHandlePicX:0 y:0 w:SCREEN_WIDTH h:SCREEN_HEIGHT shader:([dc shaderNamed:background] ?: dc.whiteShader)];
			[dc setColor:NULL];
		} else {
			// implies a background shader
			// FIXME: make sure we have a default shader if fullscreen is set with no background
			[dc drawHandlePicX:0 y:0 w:SCREEN_WIDTH h:SCREEN_HEIGHT shader:[dc shaderNamed:background]];
		}
	}

	// paint the background and or border
	[self paint:dc fadeAmount:fadeAmount fadeClamp:fadeClamp fadeCycle:fadeCycle];

	// the items; Jedi Academy's slotted ones as their turns come up
	BOOL sp = [dc is:UDMenuJASP], mp = [dc is:UDMenuJAMP];
	int wouldPaint = 0;
	for (UDMenuItem *item in [self.items copy]) {
		if (item->appearanceSlot <= 0 || !(sp || mp)) {
			[item paint:dc];
			continue;
		}
		if (mp) {
			if (appearanceTime < dc.realTime) {
				appearanceTime = dc.realTime + (int)appearanceIncrement;
				appearanceCnt++;
			}
			[item paint:dc draw:item->appearanceSlot <= appearanceCnt];
		} else if ([item paint:dc draw:item->appearanceSlot <= appearanceCnt]) {
			wouldPaint++;
		}
	}
	if (sp && wouldPaint && appearanceTime < dc.realTime && appearanceCnt < (int)self.items.count) {
		appearanceTime = dc.realTime + (int)appearanceIncrement;
		appearanceCnt++;
	}
}

@end

NSString *UD_String_Parse( const char **p ) {
	char token[UD_MAX_TOKEN_CHARS];

	UD_COM_ParseExt( p, NO, token );
	if ( token[0] != 0 ) {
		return [[NSString alloc] initWithCString:token encoding:NSISOLatin1StringEncoding];
	}
	return nil;
}

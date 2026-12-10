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
		// Jedi Academy's player color (the UI's: the cgame has no ui_char_color)
		BOOL playerColor = [dc is:UDMenuJA] && (flags & WINDOW_PLAYERCOLOR)
			&& ([dc is:UDMenuJASP] || dc.module == UDMenuModuleUI);
		if (playerColor) {
			float color[4];
			color[0] = (int)[dc cvarValue:@"ui_char_color_red"]/255.0f;
			color[1] = (int)[dc cvarValue:@"ui_char_color_green"]/255.0f;
			color[2] = (int)[dc cvarValue:@"ui_char_color_blue"]/255.0f;
			color[3] = 1;
			[dc setColor:color];
		}
		// single player's: one or the other
		if ((flags & WINDOW_FORECOLORSET) && !(playerColor && [dc is:UDMenuJASP])) {
			[dc setColor:foreColor];
		}
		[dc drawHandlePicX:fillRect.x y:fillRect.y w:fillRect.w h:fillRect.h shader:hBackground];
		[dc setColor:NULL];
	} else if ([dc is:UDMenuJASP]) {
		// Jedi Academy single player's: no team color, no cinematic
	} else if (style == WINDOW_STYLE_TEAMCOLOR) {
		[dc getTeamColor:color];
		[dc fillRectX:fillRect.x y:fillRect.y w:fillRect.w h:fillRect.h color:color];
	} else if (style == WINDOW_STYLE_CINEMATIC) {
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
		// Jedi Academy's: the text shown (an @ reference's string)
		int originalWidth = [dc textWidth:[self is:UDMenuJA] ? textPtr : text font:font scale:textscale limit:0];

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

	BOOL sp = [self is:UDMenuJASP];
	// Jedi Academy single player's: an auto-wrapped text does not pulse, nor blink
	if (!(sp && type == ITEM_TYPE_TEXT && (flags & WINDOW_AUTOWRAPPED)) && (flags & WINDOW_HASFOCUS)) {
		UDPulse(menu->focusColor, newColor, dc);
	} else if (!sp && textStyle == ITEM_TEXTSTYLE_BLINK && !((dc.realTime/BLINK_DIVISOR) & 1)) {
		UDPulse(foreColor, newColor, dc);
	} else {
		memcpy(newColor, foreColor, sizeof(float) * 4);
		// items can be enabled and disabled based on cvars
	}

	// Jedi Academy multiplayer's: a disabled item
	if ([self is:UDMenuJAMP] && disabled) {
		memcpy(newColor, menu->disableColor, sizeof(float) * 4);
	}

	if (enableCvar.length && cvarTest.length) {
		if (cvarFlags & (CVAR_ENABLE | CVAR_DISABLE) && ![self enableShowViaCvar:CVAR_ENABLE display:dc]) {
			memcpy(newColor, menu->disableColor, sizeof(float) * 4);
		}
	}

	if (sp && (flags & WINDOW_INACTIVE)) {
		const float greyColor[4] = { .5, .5, .5, 1 };
		memcpy(newColor, greyColor, sizeof(float) * 4);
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
	// Jedi Academy's: a string reference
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
	if ([self is:UDMenuJASP]) {
		[self jaspTextAutoWrappedPaint:dc text:textPtr];
		return;
	}
	[self textColor:color display:dc];
	if ([self is:UDMenuJA]) {
		height = [dc textHeight:textPtr font:font scale:textscale limit:0];
	} else {
		[self setTextExtents:&width height:&height text:textPtr display:dc];
	}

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
		// Jedi Academy multiplayer's lines are closer
		y += height + ([self is:UDMenuJAMP] ? 2 : 5);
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

	// Jedi Academy's second line of text
	if ([self is:UDMenuJA] && text2) {
		textPtr = [dc resolvedText:text2];
		[self textColor:color display:dc];
		[dc drawTextX:textRect.x + text2alignx y:textRect.y + text2aligny font:font scale:textscale color:color text:textPtr
		       adjust:0 limit:0 style:textStyle];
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
		// Jedi Academy multiplayer's: a string reference
		if ([self is:UDMenuJAMP]) buff = [dc resolvedText:buff];
	}

	[self valueColor:newColor display:dc];

	int paintOffset = editPtr ? editPtr->paintOffset : 0;
	// Jedi Academy's: as many pixels as its rect is wide
	int maxPaintChars = [self is:UDMenuJA] ? (int)rect.w : (editPtr ? editPtr->maxPaintChars : 0);
	NSString *shown = paintOffset > 0 ? (paintOffset < (int)buff.length ? [buff substringFromIndex:paintOffset] : @"") : buff;
	offset = ([self is:UDMenuJASP] || text.length) ? 8 : 0;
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
	if ([self is:UDMenuJA]) {
		// SE_GetString( "MENUS_YES" ), its text color, inverted where asked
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
	BOOL ja = [self is:UDMenuJA];
	if (multiPtr) {
		// Jedi Academy's: only where a cvar was given
		if (multiPtr->strDef) {
			if (!ja || cvar) buff = [dc cvarString:cvar ?: @""];
		} else {
			if (!ja || cvar) value = [dc cvarValue:cvar ?: @""];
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
	return ja ? @"@MENUS_CUSTOM" : @"";
}

/*
Item_Multi_Paint
*/
- (void)multiPaint:(UDMenuDisplay *)dc {
	float newColor[4];

	NSString *setting = [self multiSetting:dc];
	float x = textRect.x;
	if ([self is:UDMenuJA]) {
		// a string reference; multiplayer's "*cvar" names the cvar it shows
		if ([setting hasPrefix:@"@"]) {
			setting = [dc resolvedText:setting];
		} else if ([self is:UDMenuJAMP] && [setting hasPrefix:@"*"]) {
			setting = [dc cvarString:[setting substringFromIndex:1]];
		}
		[self textColor:newColor display:dc];
		x += xoffset;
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
	BOOL sp = [self is:UDMenuJASP];
	[dc drawHandlePicX:x y:sp ? y + 2 : y w:SLIDER_WIDTH h:SLIDER_HEIGHT shader:dc.sliderBar];

	x = [self sliderThumbPosition:dc];
	[dc drawHandlePicX:x - (SLIDER_THUMB_WIDTH / 2) y:sp ? y + 2 : y - 2 w:SLIDER_THUMB_WIDTH h:SLIDER_THUMB_HEIGHT shader:dc.sliderThumb];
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
	} else if ([self is:UDMenuJASP]) {
		[self textColor:newColor display:dc];
	} else {
		memcpy(newColor, foreColor, sizeof(newColor));
	}

	if (text) {
		[self textPaint:dc];
		NSString *nameBind = [dc nameOfBinding:cvar ?: @""];
		if ([self is:UDMenuJA]) {
			// If the text runs past the limit bring the scale down until it fits
			// (single player's measured in the medium font)
			int measuredFont = [self is:UDMenuJASP] ? 0 : font;
			float scale = textscale;
			float textWidth = [dc textWidth:nameBind font:measuredFont scale:scale limit:0];
			int startingXPos = (int)(textRect.x + textRect.w + 8);
			while ((startingXPos + textWidth) >= SCREEN_WIDTH && scale > 0) {
				scale -= .05f;
				textWidth = [dc textWidth:nameBind font:measuredFont scale:scale limit:0];
			}
			// Try to adjust it's y placement if the scale has changed.
			int yAdj = 0;
			if (scale != textscale) {
				int textHeight = [dc textHeight:nameBind font:measuredFont scale:textscale limit:0];
				yAdj = textHeight - [dc textHeight:nameBind font:measuredFont scale:scale limit:0];
			}
			[dc drawTextX:startingXPos y:textRect.y + yAdj font:font scale:scale color:newColor text:nameBind adjust:0 limit:maxChars style:textStyle];
		} else {
			[dc drawTextX:textRect.x + textRect.w + 8 y:textRect.y font:font scale:textscale color:newColor text:nameBind adjust:0 limit:maxChars style:textStyle];
		}
	} else {
		NSString *fixme = @"FIXME";
		if ([self is:UDMenuJASP]) fixme = (cvar && [dc cvarValue:cvar] != 0) ? @"FIXME 1" : @"FIXME 0";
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

	if ([self is:UDMenuJAMP] && disabled) {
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

#pragma mark - Jedi Academy's

/*
Item_Text_AutoWrapped_Paint (Jedi Academy single player's): its lines from
the cursorPos-th (its scroll), "..." where the box ends, value the lines it
would take at its width
*/
- (void)jaspTextAutoWrappedPaint:(UDMenuDisplay *)dc text:(NSString *)textString {
	char buff[1024 + 4];
	const char *p, *newLinePtr = NULL;
	int height, len, textWidth = 0, newLine, newLineWidth;
	float y;
	float color[4];

	[self textColor:color display:dc];
	if (value == 0) {
		value = (int)(0.5 + (float)[dc textWidth:textString font:font scale:textscale limit:0] / rect.w);
	}
	height = [dc textHeight:textString font:font scale:textscale limit:0];
	special = 0;

	NSData *bytes = UDBytes(textString);
	y = textaligny;
	len = 0;
	buff[0] = '\0';
	newLine = 0;
	newLineWidth = 0;
	p = bytes.bytes;
	int line = 1;
	while (1) {
		if (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\0') {
			newLine = len;
			newLinePtr = p+1;
			newLineWidth = textWidth;
		}
		textWidth = [dc textWidth:UDLatin1(buff) font:0 scale:textscale limit:0];
		if ( (newLine && textWidth >= rect.w - textalignx) || *p == '\n' || *p == '\0') {
			if (line > cursorPos) {	// scroll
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

					if ( *p && y + height + 4 > rect.h - height) {
						special = 1;
						strcat(buff, "...");	// uhh, let's render some ellipses
					}
					[dc drawTextX:textRect.x y:textRect.y font:font scale:textscale color:color text:UDLatin1(buff) adjust:0 limit:0 style:textStyle];
				}
				y += height + 4;
				if ( y > rect.h - height) {
					// reached the bottom of the box, so stop
					break;
				}
				len = 0;
			} else {
				strcpy(buff, "...");
				len = 3;
			}
			if (*p == '\0') {
				// end of string
				break;
			}
			p = newLinePtr;
			newLine = 0;
			newLineWidth = 0;
			line++;
		}
		if (len >= 1023) {
			// the engine's buff overruns here; a line this long is cut
			break;
		}
		buff[len++] = *p++;
		buff[len] = '\0';
	}
	textRect = rect;
}

/*
Item_TextScroll_MaxScroll
*/
- (int)textScrollMaxScroll {
	UDMenuTextScroll *scrollPtr = self.textScroll;
	int count = scrollPtr->iLineCount;
	int max = count - (int)(rect.h / scrollPtr->lineHeight) + 1;
	if (max < 0) {
		return 0;
	}
	return max;
}

/*
Item_TextScroll_ThumbPosition
*/
- (int)textScrollThumbPosition {
	float max, pos, size;
	UDMenuTextScroll *scrollPtr = self.textScroll;

	max = [self textScrollMaxScroll];
	size = rect.h - (SCROLLBAR_SIZE * 2) - 2;
	if (max > 0) {
		pos = (size-SCROLLBAR_SIZE) / (float) max;
	} else {
		pos = 0;
	}
	pos *= scrollPtr->startPos;
	return rect.y + 1 + SCROLLBAR_SIZE + pos;
}

/*
Item_TextScroll_ThumbDrawPosition
*/
- (int)textScrollThumbDrawPosition:(UDMenuDisplay *)dc {
	int min, max;
	if (dc.captureItem == self) {
		min = rect.y + SCROLLBAR_SIZE + 1;
		max = rect.y + rect.h - 2*SCROLLBAR_SIZE - 1;
		if (dc.cursorY >= min + SCROLLBAR_SIZE/2 && dc.cursorY <= max + SCROLLBAR_SIZE/2) {
			return dc.cursorY - SCROLLBAR_SIZE/2;
		}
		return [self textScrollThumbPosition];
	}
	return [self textScrollThumbPosition];
}

/*
Item_TextScroll_BuildLines: @a source (its text, or its cvar's) broken into
lines as wide as the box less its scroll bar, at spaces and punctuation
*/
- (void)textScrollBuildLines:(UDMenuDisplay *)dc text:(nullable NSString *)source {
	UDMenuTextScroll *scrollPtr = self.textScroll;
	int iBoxWidth = rect.w - SCROLLBAR_SIZE - 10;
	const char *psCurrentTextReadPos;
	const char *psReadPosAtLineStart;
	const char *psBestLineBreakSrcPos;
	const char *psLastGood_s = NULL;	// needed if we get a full screen of chars with no punctuation or space
	BOOL bIsTrailingPunctuation;
	unsigned int uiLetter;

	scrollPtr->iLineCount = 0;
	scrollPtr->pLines = [NSMutableArray array];
	// single player's: no text, no lines
	if (source == nil) {
		return;
	}
	NSData *bytes = UDBytes([dc resolvedText:source]);
	const char *psText = bytes.bytes;

	psCurrentTextReadPos = psText;
	psReadPosAtLineStart = psCurrentTextReadPos;
	psBestLineBreakSrcPos = psCurrentTextReadPos;

	while (*psCurrentTextReadPos && (scrollPtr->iLineCount < UD_MAX_TEXTSCROLL_LINES)) {
		char sLineForDisplay[2048];	// ott
		NSString *lineText = nil;

		// construct a line...
		psCurrentTextReadPos = psReadPosAtLineStart;
		sLineForDisplay[0] = '\0';
		while ( *psCurrentTextReadPos ) {
			psLastGood_s = psCurrentTextReadPos;

			// read letter... (AnyLanguage_ReadCharFromString's, a Western language's)
			uiLetter = (unsigned char)*psCurrentTextReadPos;
			bIsTrailingPunctuation = (uiLetter == '!' || uiLetter == '?' || uiLetter == ',' || uiLetter == '.'
			                          || uiLetter == ';' || uiLetter == ':');
			psCurrentTextReadPos++;

			// concat onto string so far...
			if (uiLetter == 32 && sLineForDisplay[0] == '\0') {
				psReadPosAtLineStart++;
				continue;	// unless it's a space at the start of a line, in which case ignore it.
			}
			size_t n = strlen(sLineForDisplay);
			if (n + 1 < sizeof(sLineForDisplay)) {
				sLineForDisplay[n] = (char)uiLetter;
				sLineForDisplay[n + 1] = '\0';
			}

			if (uiLetter == '\n') {
				// explicit new line...
				sLineForDisplay[ strlen(sLineForDisplay)-1 ] = '\0';	// kill the CR
				psReadPosAtLineStart = psCurrentTextReadPos;
				psBestLineBreakSrcPos = psCurrentTextReadPos;
				lineText = UDLatin1(sLineForDisplay);
				break;	// print this line
			} else if ( [dc textWidth:UDLatin1(sLineForDisplay) font:font scale:textscale limit:0] >= iBoxWidth ) {
				// reached screen edge, so cap off string at bytepos after last good position...
				if (psBestLineBreakSrcPos == psReadPosAtLineStart) {
					// a garbage string, without a single space or punctuation mark across the line
					psBestLineBreakSrcPos = psLastGood_s;	// force a break after last good letter
				}
				sLineForDisplay[ psBestLineBreakSrcPos - psReadPosAtLineStart ] = '\0';
				psReadPosAtLineStart = psCurrentTextReadPos = psBestLineBreakSrcPos;
				lineText = UDLatin1(sLineForDisplay);
				break;	// print this line
			}

			// record last-good linebreak pos...  (ie if we've just concat'd a punctuation point or space)
			if (bIsTrailingPunctuation || uiLetter == ' ') {
				psBestLineBreakSrcPos = psCurrentTextReadPos;
			}
		}

		if (lineText == nil && strlen(sLineForDisplay)) {
			// then this is the last line and we've just run out of text, no CR, no overflow etc...
			lineText = UDLatin1(sLineForDisplay);
		}
		[scrollPtr->pLines addObject:lineText ?: (id)[NSNull null]];
		scrollPtr->iLineCount++;
	}
}

/*
Item_TextScroll_Paint: multiplayer's builds its lines where they come from
a cvar (its text's when its type was set); single player's builds them
each frame, its scroll bar drawn only where they run past its bottom
*/
- (void)textScrollPaint:(UDMenuDisplay *)dc {
	float x, y, size, count, thumb;
	int i;
	UDMenuTextScroll *scrollPtr = self.textScroll;
	if (scrollPtr == nil) {
		return;
	}
	BOOL sp = [self is:UDMenuJASP];

	if (sp) {
		size = rect.h - 2;
		[self textScrollBuildLines:dc text:cvar ? [dc cvarString:cvar] : text];
	} else if (scrollPtr->pLines == nil) {
		// Item_ValidateTypeData's (Item_SetupKeywordHash's ITEM_TYPE_TEXTSCROLL): its text's lines
		[self textScrollBuildLines:dc text:text];
	}

	count = scrollPtr->iLineCount;

	// draw scrollbar to right side of the window (single player's: if text goes beyond bottom)
	if (!sp || ( scrollPtr->iLineCount * scrollPtr->lineHeight ) > rect.h - 2) {
		x = rect.x + rect.w - SCROLLBAR_SIZE - 1;
		y = rect.y + 1;
		[dc drawHandlePicX:x y:y w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarArrowUp];
		y += SCROLLBAR_SIZE - 1;

		scrollPtr->endPos = scrollPtr->startPos;
		size = rect.h - (SCROLLBAR_SIZE * 2);
		[dc drawHandlePicX:x y:y w:SCROLLBAR_SIZE h:size+1 shader:dc.scrollBar];
		y += size - 1;
		[dc drawHandlePicX:x y:y w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarArrowDown];

		// thumb
		thumb = [self textScrollThumbDrawPosition:dc];
		if (thumb > y - SCROLLBAR_SIZE - 1) {
			thumb = y - SCROLLBAR_SIZE - 1;
		}
		[dc drawHandlePicX:x y:thumb w:SCROLLBAR_SIZE h:SCROLLBAR_SIZE shader:dc.scrollBarThumb];
	}

	if (!sp && cvar) {
		[self textScrollBuildLines:dc text:[dc cvarString:cvar]];
		count = scrollPtr->iLineCount;
	}

	// adjust size for item painting
	size = rect.h - 2;
	x = rect.x + textalignx + 1;
	y = rect.y + textaligny + 1;

	for (i = scrollPtr->startPos; i < count; i++) {
		id line = i < (int)scrollPtr->pLines.count ? scrollPtr->pLines[(NSUInteger)i] : nil;
		if (![line isKindOfClass:[NSString class]]) {
			continue;
		}

		[dc drawTextX:x + 4 y:y font:font scale:textscale color:foreColor text:line adjust:0 limit:0 style:textStyle];

		size -= scrollPtr->lineHeight;
		if (size < scrollPtr->lineHeight) {
			scrollPtr->drawPadding = scrollPtr->lineHeight - size;
			break;
		}

		scrollPtr->endPos++;
		y += scrollPtr->lineHeight;
	}
}

/*
Item_Paint's description (Jedi Academy's): the item the mouse is over says
what it is at its menu's desc position, in the small2 font, its scale cut
down until a centred one fits the screen
*/
- (void)descTextPaint:(UDMenuDisplay *)dc {
	UDMenu *menu = parent;
	BOOL sp = [self is:UDMenuJASP];
	if (!descText || dc.waitingForKey) {
		return;
	}
	// single player's: items can be enabled and disabled based on cvars
	if (sp && (cvarFlags & (CVAR_ENABLE | CVAR_DISABLE)) && ![self enableShowViaCvar:CVAR_ENABLE display:dc]) {
		return;
	}
	NSString *textPtr = [dc resolvedText:descText];
	float color[4] = {1, 1, 1, 1};
	[self textColor:color display:dc];

	// FONT_SMALL2, measured in the medium font (single player's
	// UI_MenuFontToReal( 4 ), qhMediumFont)
	int descFont = 4, mediumFont = sp ? 0 : 2;
	float fDescScale = menu->descScale ? menu->descScale : 1;
	float fDescScaleCopy = fDescScale;
	int iYadj = 0;
	int xPos;
	while (1) {
		int textWidth = [dc textWidth:textPtr font:descFont scale:fDescScale limit:0];

		if (menu->descAlignment == ITEM_ALIGN_RIGHT) {
			xPos = menu->descX - textWidth;	// Right justify
		} else if (menu->descAlignment == ITEM_ALIGN_CENTER) {
			xPos = menu->descX - (textWidth/2);	// Center justify
		} else {
			xPos = menu->descX;	// Left justify
		}

		if (menu->descAlignment == ITEM_ALIGN_CENTER) {
			// only this one will auto-shrink the scale until we eventually fit...
			if (xPos + textWidth > (SCREEN_WIDTH-4) && fDescScale > 0) {
				fDescScale -= 0.001f;
				continue;
			}
		}

		// Try to adjust it's y placement if the scale has changed...
		if (fDescScale != fDescScaleCopy) {
			int iOriginalTextHeight = [dc textHeight:textPtr font:mediumFont scale:fDescScaleCopy limit:0];
			iYadj = iOriginalTextHeight - [dc textHeight:textPtr font:mediumFont scale:fDescScale limit:0];
		}

		[dc drawTextX:xPos y:menu->descY + iYadj font:descFont scale:fDescScale color:menu->descColor text:textPtr adjust:0 limit:0
		        style:sp ? menu->descTextStyle : textStyle];
		break;
	}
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

/*
Item_Paint: Jedi Academy single player's says whether it would paint (with
bDraw NO, it only steps its effects)
*/
- (BOOL)paint:(UDMenuDisplay *)dc draw:(BOOL)bDraw {
	UDMenu *menu = parent;

	// single player's: a delayed script runs on once its time is up
	if ([self is:UDMenuJASP] && (flags & WINDOW_SCRIPTWAITING)) {
		if (dc.realTime > delayTime) {
			// Time has elapsed, resume running whatever script we saved
			flags &= ~WINDOW_SCRIPTWAITING;
			[self runScript:delayedScript display:dc];
		}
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

	if (!bDraw) {
		return YES;
	}

	// Jedi Academy's: the item the mouse is over described
	if ([self is:UDMenuJA] && (flags & WINDOW_MOUSEOVER)) {
		[self descTextPaint:dc];
	}

	// paint the rect first..
	[self paint:dc fadeAmount:menu->fadeAmount fadeClamp:menu->fadeClamp fadeCycle:menu->fadeCycle];

	// the types the games add, numbered alike: RTCW's menu model and file
	// name field, Jedi Academy's text scroll
	if (type == ITEM_TYPE_TEXTSCROLL && [self is:UDMenuJA]) {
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
	BOOL sp = [self is:UDMenuJASP];

	// Jedi Academy single player's: a delayed script runs on once its time is up
	if (sp && (flags & WINDOW_SCRIPTWAITING)) {
		if (dc.realTime > delayTime) {
			// Time has elapsed, resume running whatever script we saved
			UDMenuItem *item = [[UDMenuItem alloc] init];
			item->parent = self;
			item->flags = 0;	// clear before calling RunScript
			flags &= ~WINDOW_SCRIPTWAITING;
			[item runScript:delayedScript display:dc];

			// Could have hit another delay. Need to hoist from fake item
			if (item->flags & WINDOW_SCRIPTWAITING) {
				flags |= WINDOW_SCRIPTWAITING;
				delayedScript = item->delayedScript;
				delayTime = item->delayTime;
			}
		}
	}

	if (!(flags & WINDOW_VISIBLE) && !forcePaint) {
		return;
	}

	if (!sp && ownerDrawFlags && ![dc ownerDrawVisible:ownerDrawFlags]) {
		return;
	}

	if (forcePaint) {
		flags |= WINDOW_FORCED;
	}

	// draw the background if necessary
	if (fullScreen) {
		if (sp) {
			// in its back color; no background shader given? Make it blank
			[dc setColor:backColor];
			id shader = [dc shaderNamed:background] ?: dc.whiteShader;
			[dc drawHandlePicX:0 y:0 w:SCREEN_WIDTH h:SCREEN_HEIGHT shader:shader];
		} else {
			// implies a background shader
			// FIXME: make sure we have a default shader if fullscreen is set with no background
			[dc drawHandlePicX:0 y:0 w:SCREEN_WIDTH h:SCREEN_HEIGHT shader:[dc shaderNamed:background]];
		}
	}

	// paint the background and or border
	[self paint:dc fadeAmount:fadeAmount fadeClamp:fadeClamp fadeCycle:fadeCycle];

	if (![self is:UDMenuJA]) {
		for (UDMenuItem *item in self.items) {
			[item paint:dc];
		}
		return;
	}

	// Jedi Academy's: an item of an appearance slot shows once its slot has come
	int iSlotsVisible = 0;
	for (UDMenuItem *item in self.items) {
		if (!item->appearanceSlot) {
			[item paint:dc draw:YES];
		} else {
			// Timed order of appearance
			if (sp) {
				if ([item paint:dc draw:NO]) {
					iSlotsVisible++;	// It would paint
				}
			} else if (appearanceTime < dc.realTime) {
				// Time to show another item
				appearanceTime = dc.realTime + appearanceIncrement;
				appearanceCnt++;
			}
			if (item->appearanceSlot <= appearanceCnt) {
				[item paint:dc draw:YES];
			}
		}
	}
	if (sp && iSlotsVisible && appearanceTime < dc.realTime && appearanceCnt < (int)self.items.count) {
		// Time to show another item
		appearanceTime = dc.realTime + appearanceIncrement;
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

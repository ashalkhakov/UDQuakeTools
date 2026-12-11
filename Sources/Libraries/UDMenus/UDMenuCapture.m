/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuCapture.m — ioq3's ui_shared.c: Item_StartCapture and the scroll
 * functions, ported.
 */

#import "UDMenuCapture.h"
#import "UDMenuDefs.h"
#import "UDMenuItem.h"
#import "UDMenuDisplay.h"
#import "UDMenuPainting.h"
#import "UDMenuScripting.h"
#import "UDMenuKeyHandling.h"

#define SCROLL_TIME_START           500
#define SCROLL_TIME_ADJUST          150
#define SCROLL_TIME_ADJUSTOFFSET    40
#define SCROLL_TIME_FLOOR           20

#define SCROLLBAR_SIZE 16.0
#define SLIDER_WIDTH 96.0

@implementation UDMenuCapture

+ (instancetype)captureOfItem:(UDMenuItem *)item key:(int)key display:(UDMenuDisplay *)dc {
	int flags;
	switch (item->type) {
		case ITEM_TYPE_EDITFIELD:
		case ITEM_TYPE_NUMERICFIELD:

		case ITEM_TYPE_LISTBOX:
		{
			// an edit field's typeData is no list box (the engine reads its
			// editFieldDef_t as one): nothing to capture
			if (item.listBox == nil) {
				break;
			}
			flags = [item listBoxOverX:dc.cursorX y:dc.cursorY display:dc];
			if (flags & (WINDOW_LB_LEFTARROW | WINDOW_LB_RIGHTARROW)) {
				UDMenuCapture *scrollInfo = [[self alloc] initWithKind:UDMenuCaptureListBoxAuto item:item];
				scrollInfo->nextScrollTime = dc.realTime + SCROLL_TIME_START;
				scrollInfo->nextAdjustTime = dc.realTime + SCROLL_TIME_ADJUST;
				scrollInfo->adjustValue = SCROLL_TIME_START;
				scrollInfo->scrollKey = key;
				scrollInfo->scrollDir = (flags & WINDOW_LB_LEFTARROW) ? YES : NO;
				return scrollInfo;
			} else if (flags & WINDOW_LB_THUMB) {
				UDMenuCapture *scrollInfo = [[self alloc] initWithKind:UDMenuCaptureListBoxThumb item:item];
				scrollInfo->scrollKey = key;
				scrollInfo->xStart = dc.cursorX;
				scrollInfo->yStart = dc.cursorY;
				return scrollInfo;
			}
			break;
		}
		case ITEM_TYPE_SLIDER:
		{
			flags = [item sliderOverX:dc.cursorX y:dc.cursorY display:dc];
			if (flags & WINDOW_LB_THUMB) {
				UDMenuCapture *scrollInfo = [[self alloc] initWithKind:UDMenuCaptureSliderThumb item:item];
				scrollInfo->scrollKey = key;
				scrollInfo->xStart = dc.cursorX;
				scrollInfo->yStart = dc.cursorY;
				return scrollInfo;
			}
			break;
		}
	}
	return nil;
}

- (instancetype)initWithKind:(UDMenuCaptureKind)kind item:(UDMenuItem *)item {
	if ((self = [super init])) {
		_kind = kind;
		_item = item;
	}
	return self;
}

- (void)run:(UDMenuDisplay *)dc {
	switch (_kind) {
		case UDMenuCaptureListBoxAuto: [self listBoxAuto:dc]; break;
		case UDMenuCaptureListBoxThumb: [self listBoxThumb:dc]; break;
		case UDMenuCaptureSliderThumb: [self sliderThumb:dc]; break;
	}
}

/// the scroll as the arrow is held, faster and faster
- (void)scrollOn:(UDMenuDisplay *)dc {
	if (dc.realTime > nextScrollTime) {
		// need to scroll which is done by simulating a click to the item
		// this is done a bit sideways as the autoscroll "knows" that the item is a listbox
		// so it calls it directly
		[_item listBoxHandleKey:scrollKey down:YES force:NO display:dc];
		nextScrollTime = dc.realTime + adjustValue;
	}

	if (dc.realTime > nextAdjustTime) {
		nextAdjustTime = dc.realTime + SCROLL_TIME_ADJUST;
		if (adjustValue > SCROLL_TIME_FLOOR) {
			adjustValue -= SCROLL_TIME_ADJUSTOFFSET;
		}
	}
}

/// Scroll_ListBox_AutoFunc
- (void)listBoxAuto:(UDMenuDisplay *)dc {
	[self scrollOn:dc];
}

/// Scroll_ListBox_ThumbFunc
- (void)listBoxThumb:(UDMenuDisplay *)dc {
	UDMenuRect r;
	int pos, max;
	UDMenuItem *item = _item;

	UDMenuListBox *listPtr = item.listBox;
	if (item->flags & WINDOW_HORIZONTAL) {
		if (dc.cursorX == xStart) {
			return;
		}
		r.x = item->rect.x + SCROLLBAR_SIZE + 1;
		r.y = item->rect.y + item->rect.h - SCROLLBAR_SIZE - 1;
		r.h = SCROLLBAR_SIZE;
		r.w = item->rect.w - (SCROLLBAR_SIZE*2) - 2;
		max = [item listBoxMaxScroll:dc];
		//
		pos = (dc.cursorX - r.x - SCROLLBAR_SIZE/2) * max / (r.w - SCROLLBAR_SIZE);
		if (pos < 0) {
			pos = 0;
		}
		else if (pos > max) {
			pos = max;
		}
		listPtr->startPos = pos;
		xStart = dc.cursorX;
	}
	else if (dc.cursorY != yStart) {

		r.x = item->rect.x + item->rect.w - SCROLLBAR_SIZE - 1;
		r.y = item->rect.y + SCROLLBAR_SIZE + 1;
		r.h = item->rect.h - (SCROLLBAR_SIZE*2) - 2;
		r.w = SCROLLBAR_SIZE;
		max = [item listBoxMaxScroll:dc];
		//
		pos = (dc.cursorY - r.y - SCROLLBAR_SIZE/2) * max / (r.h - SCROLLBAR_SIZE);
		if (pos < 0) {
			pos = 0;
		}
		else if (pos > max) {
			pos = max;
		}
		listPtr->startPos = pos;
		yStart = dc.cursorY;
	}

	[self scrollOn:dc];
}

/// Scroll_Slider_ThumbFunc
- (void)sliderThumb:(UDMenuDisplay *)dc {
	float x, value, cursorx;
	UDMenuItem *item = _item;
	UDMenuEditField *editDef = item.editField;

	if (item->text) {
		x = item->textRect.x + item->textRect.w + 8;
	} else {
		x = item->rect.x;
	}

	cursorx = dc.cursorX;

	if (cursorx < x) {
		cursorx = x;
	} else if (cursorx > x + SLIDER_WIDTH) {
		cursorx = x + SLIDER_WIDTH;
	}
	value = cursorx - x;
	value /= SLIDER_WIDTH;
	value *= (editDef->maxVal - editDef->minVal);
	value += editDef->minVal;
	if (item->cvar) [dc setCvar:item->cvar value:[NSString stringWithFormat:@"%f", value]];
}

@end

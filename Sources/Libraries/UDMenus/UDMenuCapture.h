/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuCapture.h — the mouse held on an item (ioq3's ui_shared.c:
 * scrollInfo_t, captureFunc): a list box's arrow scrolling it as long as it
 * is held (Scroll_ListBox_AutoFunc), its thumb dragged
 * (Scroll_ListBox_ThumbFunc), a slider's thumb dragged
 * (Scroll_Slider_ThumbFunc). Item_StartCapture makes one; Menu_PaintAll runs
 * it each frame.
 */

#import <Foundation/Foundation.h>

@class UDMenuItem, UDMenuDisplay;

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, UDMenuCaptureKind) {
    UDMenuCaptureListBoxAuto,       // Scroll_ListBox_AutoFunc
    UDMenuCaptureListBoxThumb,      // Scroll_ListBox_ThumbFunc
    UDMenuCaptureSliderThumb        // Scroll_Slider_ThumbFunc
};

@interface UDMenuCapture : NSObject {
@public
    int nextScrollTime;
    int nextAdjustTime;
    int adjustValue;
    int scrollKey;
    float xStart;
    float yStart;
    BOOL scrollDir;
}

/// Item_StartCapture: the capture of @a item, by @a key, the mouse where
/// @a dc has it; nil where the mouse is not on an arrow or a thumb of it.
+ (nullable instancetype)captureOfItem:(UDMenuItem *)item key:(int)key display:(UDMenuDisplay *)dc;

- (instancetype)initWithKind:(UDMenuCaptureKind)kind item:(UDMenuItem *)item;

@property (nonatomic, readonly) UDMenuCaptureKind kind;
@property (nonatomic, readonly) UDMenuItem *item;

/// captureFunc( captureData ): the frame's scroll or drag, at @a dc's time
/// and mouse.
- (void)run:(UDMenuDisplay *)dc;

@end

NS_ASSUME_NONNULL_END

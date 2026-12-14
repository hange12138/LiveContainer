#pragma once

//
//  ResizeHandleView.h
//  LiveContainer
//
//  Created by Duy Tran on 2/6/25.
//
#import <UIKit/UIKit.h>

/// The grab area in a window's bottom-right corner, drawn as iPadOS 26.5
/// draws it (SpringBoard's SBAppResizeGrabberView): a short, thick arc along
/// the window's rounded corner, in the material the Home indicator uses.
@interface ResizeHandleView : UIView
- (instancetype)initWithFrame:(CGRect)frame;
/// Pauses the arc material's background-luminance sampling
/// while the window is dragged: the guest corner under the
/// arc travels with the window, so its colour cannot
/// change by moving, and sampling it on every move is
/// work for nothing. Resuming hands the observer back;
/// the arc keeps its last colour until the material next
/// reports. No-op where the material is unavailable.
- (void)setLuminanceSamplingSuspended:(BOOL)suspended;
@end

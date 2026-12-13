//
//  ResizeHandleView.h
//  LiveContainer
//
//  Created by Duy Tran on 2/6/25.
//
#import <UIKit/UIKit.h>

@interface ResizeHandleView : UIView
/// The arc's colour, picked by the window from the guest
/// content under the handle (dark on a light guest, white on
/// a dark one). Nil — the starting state, and whenever that
/// content cannot be sampled reliably — draws the fallback
/// instead: the white arc over a thin dark edge, readable on
/// either background.
@property(nonatomic, strong, nullable) UIColor *strokeColor;
- (instancetype)initWithFrame:(CGRect)frame;
@end

//
//  VirtualWindowsHostView.m
//  LiveContainer
//
//  Created by Duy Tran on 22/2/26.
//
#import "DecoratedAppSceneViewController.h"
#import "VirtualWindowsHostView.h"

@implementation VirtualWindowsHostView
- (instancetype)init {
    CGRect frame = ((UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject).keyWindow.bounds;
    self = [super initWithFrame:frame];
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.shouldForwardTapAction = YES;
    return self;
}

/// The frontmost visible app window's controller, if any.
- (DecoratedAppSceneViewController *)frontmostWindowVC {
    for (UIView *subview in self.subviews.reverseObjectEnumerator) {
        if (subview.hidden || subview.alpha < 0.1) continue;
        DecoratedAppSceneViewController *decoratedVC = (id)subview._viewDelegate;
        if ([decoratedVC isKindOfClass:DecoratedAppSceneViewController.class]) {
            return decoratedVC;
        }
    }
    return nil;
}

- (BOOL)handleStatusBarTapAction:(UIAction *)action {
    if (!self.shouldForwardTapAction) return NO;
    DecoratedAppSceneViewController *decoratedVC = [self frontmostWindowVC];
    if (!decoratedVC) return NO;
    // A tap on the clock area shows a full-screen window's
    // controls, and a tap while they show hides them; either way
    // it is consumed here rather than scrolling the guest.
    if ([decoratedVC handleStatusBarTapAction:action]) {
        return YES;
    }
    [decoratedVC.appSceneVC handleStatusBarTapAction:action];
    return YES;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView* hitView = [super hitTest:point withEvent:event];
    if (hitView == self) {
        self.shouldForwardTapAction = NO;
        hitView = nil;
    } else {
        self.shouldForwardTapAction = YES;
    }
    // Tell every window where the touch landed, even when it
    // falls through to the desktop or goes to a guest scene:
    // expanded window controls collapse when something else is
    // touched, revealed full-screen controls hide, and a touch
    // on the clock area reveals the frontmost one's. The touch
    // itself is never consumed or moved by this.
    if (event && event.type == UIEventTypeTouches) {
        DecoratedAppSceneViewController *frontmost = [self frontmostWindowVC];
        for (UIView *subview in self.subviews) {
            DecoratedAppSceneViewController *decoratedVC = (id)subview._viewDelegate;
            if ([decoratedVC isKindOfClass:DecoratedAppSceneViewController.class]) {
                [decoratedVC hostViewDidReceiveTouchAtPoint:point isFrontmost:decoratedVC == frontmost];
            }
        }
    }
    return hitView;
}
@end

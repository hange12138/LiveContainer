//
//  VirtualWindowsHostView.m
//  LiveContainer
//
//  Created by Duy Tran on 22/2/26.
//
#import "DecoratedAppSceneViewController.h"
#import "VirtualWindowsHostView.h"

/// How far the divider's view reaches into the windows on either
/// side of the gap, for touches around its pill.
static const CGFloat LCSplitDividerOverlap = 12;
/// The pill's length and thickness, as zContainer draws it.
static const CGFloat LCSplitDividerPillLength = 56;
static const CGFloat LCSplitDividerPillThickness = 5;
/// How far around the pill a touch still grabs it, into the windows.
static const CGFloat LCSplitDividerPillSlopAlong = 44;
static const CGFloat LCSplitDividerPillSlopAcross = 12;
/// The shares of the screen the divider settles on when let go
/// close to one, as iPadOS's Split View does.
static const CGFloat LCSplitDetents[] = {1.0 / 3.0, 0.5, 2.0 / 3.0};
static const CGFloat LCSplitDetentReach = 0.05;

@class LCSplitDividerView;

@protocol LCSplitDividerViewDelegate <NSObject>
- (void)splitDividerDidBeginMoving:(LCSplitDividerView *)divider;
/// The finger moved the divider by `delta` points along the split
/// since it took hold: down in portrait, right in landscape.
- (void)splitDivider:(LCSplitDividerView *)divider didMoveBy:(CGFloat)delta;
- (void)splitDividerDidEndMoving:(LCSplitDividerView *)divider;
- (void)splitDividerDidDoubleTap:(LCSplitDividerView *)divider;
- (void)splitDivider:(LCSplitDividerView *)divider adjustGrowingFirst:(BOOL)growsFirst;
@end

/// The divider between two snapped windows: a white pill in the
/// narrow gap between them that slides to share the screen
/// differently, and swaps the windows on a double tap. It takes
/// touches all along the gap, and a little into the windows around
/// the pill, so it's easy to grab without covering the windows'
/// top strips. Adapted from zContainer's LCSplitDividerView.
@interface LCSplitDividerView : UIView
/// Whether the windows are stacked top and bottom, so the divider
/// runs across the screen. In landscape they sit side by side.
@property(nonatomic) BOOL stacksVertically;
/// The width of the gap between the windows, inside the divider's bounds.
@property(nonatomic) CGFloat gapWidth;
@property(nonatomic, weak) id<LCSplitDividerViewDelegate> delegate;
@end

@implementation LCSplitDividerView {
    UIView *_pill;
    BOOL _isMoving;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    self.backgroundColor = UIColor.clearColor;
    _gapWidth = 4;

    _pill = [[UIView alloc] init];
    _pill.userInteractionEnabled = NO;
    _pill.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    _pill.layer.cornerCurve = kCACornerCurveContinuous;
    // A shadow keeps the pill readable over a light wallpaper.
    _pill.layer.shadowColor = UIColor.blackColor.CGColor;
    _pill.layer.shadowOpacity = 0.35;
    _pill.layer.shadowRadius = 3.0;
    _pill.layer.shadowOffset = CGSizeZero;
    [self addSubview:_pill];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dividerPanned:)];
    pan.maximumNumberOfTouches = 1;
    [self addGestureRecognizer:pan];

    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dividerDoubleTapped)];
    doubleTap.numberOfTapsRequired = 2;
    [self addGestureRecognizer:doubleTap];

    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Split";
    self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    __weak typeof(self) weakSelf = self;
    self.accessibilityCustomActions = @[
        [[UIAccessibilityCustomAction alloc] initWithName:@"Swap" actionHandler:^BOOL(UIAccessibilityCustomAction *action) {
            [weakSelf dividerDoubleTapped];
            return YES;
        }],
    ];
    return self;
}

- (void)dividerDoubleTapped {
    [self.delegate splitDividerDidDoubleTap:self];
}

- (void)setStacksVertically:(BOOL)stacksVertically {
    _stacksVertically = stacksVertically;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat scale = _isMoving ? 1.2 : 1.0;
    CGSize size = self.stacksVertically
        ? CGSizeMake(LCSplitDividerPillLength * scale, LCSplitDividerPillThickness)
        : CGSizeMake(LCSplitDividerPillThickness, LCSplitDividerPillLength * scale);
    _pill.bounds = CGRectMake(0, 0, size.width, size.height);
    _pill.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    _pill.layer.cornerRadius = LCSplitDividerPillThickness / 2;
    _pill.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_pill.bounds cornerRadius:LCSplitDividerPillThickness / 2].CGPath;
}

/// The gap between the windows, all along, and around the pill a
/// little into the windows, so the rest of their top strips and
/// content stay theirs. Everywhere else the touch falls through
/// to the window under it.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (![super pointInside:point withEvent:event]) {
        return NO;
    }
    CGRect gap = self.bounds;
    if (self.stacksVertically) {
        gap = CGRectInset(gap, 0, MAX(0, (gap.size.height - self.gapWidth) / 2));
    } else {
        gap = CGRectInset(gap, MAX(0, (gap.size.width - self.gapWidth) / 2), 0);
    }
    if (CGRectContainsPoint(gap, point)) {
        return YES;
    }
    CGRect aroundPill = self.stacksVertically
        ? CGRectInset(_pill.frame, -LCSplitDividerPillSlopAlong, -LCSplitDividerPillSlopAcross)
        : CGRectInset(_pill.frame, -LCSplitDividerPillSlopAcross, -LCSplitDividerPillSlopAlong);
    return CGRectContainsPoint(aroundPill, point);
}

- (void)dividerPanned:(UIPanGestureRecognizer *)pan {
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
            [self setMoving:YES];
            [self.delegate splitDividerDidBeginMoving:self];
            break;
        case UIGestureRecognizerStateChanged: {
            CGPoint translation = [pan translationInView:self.superview];
            [self.delegate splitDivider:self didMoveBy:self.stacksVertically ? translation.y : translation.x];
            break;
        }
        default:
            [self setMoving:NO];
            [self.delegate splitDividerDidEndMoving:self];
            break;
    }
}

/// The pill grows and turns fully white while it's held.
- (void)setMoving:(BOOL)moving {
    _isMoving = moving;
    [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_pill.backgroundColor = [UIColor colorWithWhite:1.0 alpha:moving ? 1.0 : 0.85];
        [self setNeedsLayout];
        [self layoutIfNeeded];
    } completion:nil];
}

- (void)accessibilityIncrement {
    [self.delegate splitDivider:self adjustGrowingFirst:YES];
}

- (void)accessibilityDecrement {
    [self.delegate splitDivider:self adjustGrowingFirst:NO];
}

@end

@interface VirtualWindowsHostView () <UIGestureRecognizerDelegate, LCSplitDividerViewDelegate>
@property(nonatomic) LCSplitDividerView *splitDivider;
/// The split ratio as the divider drag began, so the drag follows
/// the finger's whole travel rather than accumulating steps.
@property(nonatomic) CGFloat splitRatioAtDragStart;
@property(nonatomic) UISelectionFeedbackGenerator *splitSelectionFeedback;
/// The window-level touch observer and the window it sits on.
@property(nonatomic) UIGestureRecognizer *touchObserver;
@property(nonatomic, weak) UIWindow *touchObserverWindow;
@property(nonatomic) BOOL isRefreshingDivider;
@end

@implementation VirtualWindowsHostView
- (instancetype)init {
    CGRect frame = ((UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject).keyWindow.bounds;
    self = [super initWithFrame:frame];
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.shouldForwardTapAction = YES;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    // Rotation moves the split and the divider with it; the
    // snapped windows relayout themselves.
    [self refreshSplitDivider];
}

/// A window that opens goes under the divider between snapped
/// windows.
- (void)didAddSubview:(UIView *)subview {
    [super didAddSubview:subview];
    if (subview != self.splitDivider && self.splitDivider.superview == self) {
        [super bringSubviewToFront:self.splitDivider];
    }
}

/// The divider stays above both halves whichever window comes to
/// the front.
- (void)bringSubviewToFront:(UIView *)view {
    [super bringSubviewToFront:view];
    if (view != self.splitDivider && self.splitDivider.superview == self) {
        [super bringSubviewToFront:self.splitDivider];
    }
}

#pragma mark - Global touch observation

/// Expanded window controls collapse — and revealed full-screen
/// controls hide — when anything else is touched: the desktop, the
/// dock, another window, this window's own strip. Those touches
/// land all over the host's window, mostly outside this view
/// (which lets them fall through to the desktop), so the observer
/// sits on the window itself: a zero-duration long press that
/// begins the instant a touch lands, cancels nothing, delays
/// nothing, and recognizes alongside every other gesture, so the
/// touch reaches whatever it was for exactly as if the observer
/// weren't there. Touches inside a guest app never reach this
/// window at all — the guest reports those itself (see
/// DecoratedAppSceneViewController's guest-touch notification).
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.touchObserverWindow == self.window) return;
    if (self.touchObserver) {
        [self.touchObserverWindow removeGestureRecognizer:self.touchObserver];
        self.touchObserver = nil;
        self.touchObserverWindow = nil;
    }
    if (!self.window) return;
    UILongPressGestureRecognizer *observer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(windowTouchObserved:)];
    observer.minimumPressDuration = 0;
    observer.numberOfTouchesRequired = 1;
    observer.cancelsTouchesInView = NO;
    observer.delaysTouchesBegan = NO;
    observer.delaysTouchesEnded = NO;
    observer.delegate = self;
    [self.window addGestureRecognizer:observer];
    self.touchObserver = observer;
    self.touchObserverWindow = self.window;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}

- (void)windowTouchObserved:(UIGestureRecognizer *)observer {
    if (observer.state != UIGestureRecognizerStateBegan) return;
    CGPoint point = [observer locationInView:self];
    [self reportTouchAtPoint:point];
}

/// Tells every window where a touch landed: expanded controls
/// collapse, revealed full-screen controls hide, and a touch on
/// the clock area reveals the frontmost full-screen one's. The
/// touch itself is never consumed or moved by this.
- (void)reportTouchAtPoint:(CGPoint)point {
    DecoratedAppSceneViewController *frontmost = [self frontmostWindowVC];
    for (UIView *subview in self.subviews) {
        DecoratedAppSceneViewController *decoratedVC = (id)subview._viewDelegate;
        if ([decoratedVC isKindOfClass:DecoratedAppSceneViewController.class]) {
            [decoratedVC hostViewDidReceiveTouchAtPoint:point isFrontmost:decoratedVC == frontmost];
        }
    }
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
    DecoratedAppSceneViewController *decoratedVC = [self frontmostWindowVC];
    if (!decoratedVC) return NO;
    // shouldForwardTapAction goes NO whenever a touch hit-tests
    // to this host view itself — which a touch on a full-screen
    // guest does, since scene touches go straight to the guest
    // past the host. Gating on it therefore swallowed the clock
    // tap of a window that opened maximized (its first touches
    // are all on the guest), while a window maximized by hand
    // had just been touched on its capsule and still forwarded.
    // A maximized frontmost window always answers the status
    // bar; the gate only keeps a desktop tap from scrolling a
    // small or split guest to the top.
    if (!self.shouldForwardTapAction && !decoratedVC.isMaximized) return NO;
    // A tap on the clock area shows a full-screen window's
    // controls, and a tap while they show hides them; either way
    // it is consumed here rather than scrolling the guest. The
    // controls then stay until something else is touched — there
    // is no timed hide.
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
    // Report the touch here too, as before: this is the path that
    // sees the clock area and the windows themselves even if the
    // window-level observer is ever not installed. One touch
    // reported twice is harmless — the windows guard against
    // undoing the transition it just caused.
    if (event && event.type == UIEventTypeTouches) {
        [self reportTouchAtPoint:point];
    }
    return hitView;
}

#pragma mark - Split divider

- (BOOL)splitStacksVertically {
    return self.bounds.size.height >= self.bounds.size.width;
}

- (CGRect)splitDividerFrame {
    CGFloat gap = DecoratedAppSceneViewController.splitGap;
    CGFloat thickness = gap + LCSplitDividerOverlap * 2;
    // The same clamp the windows' frames use, so the pill stays in
    // the gap after a rotation into a shorter split.
    CGFloat length = [self splitStacksVertically] ? self.bounds.size.height : self.bounds.size.width;
    CGFloat minimum = length > 0 ? MIN(0.45, (160 + gap / 2) / length) : 0.5;
    CGFloat ratio = MAX(minimum, MIN(1 - minimum, DecoratedAppSceneViewController.splitRatio));
    if ([self splitStacksVertically]) {
        CGFloat split = round(self.bounds.size.height * ratio);
        return CGRectMake(self.bounds.origin.x, self.bounds.origin.y + split - thickness / 2,
                          self.bounds.size.width, thickness);
    }
    CGFloat split = round(self.bounds.size.width * ratio);
    return CGRectMake(self.bounds.origin.x + split - thickness / 2, self.bounds.origin.y,
                      thickness, self.bounds.size.height);
}

/// Shows the divider only while a window shows in each half, over
/// both of them, at the split's current share. The halves fill the
/// whole screen either way; the divider sits in the narrow gap
/// between them and reaches a little into each window around its
/// pill.
- (void)refreshSplitDivider {
    [self refreshSplitDividerAnimated:NO];
}

- (void)refreshSplitDividerAnimated:(BOOL)animated {
    if (self.isRefreshingDivider) return;
    self.isRefreshingDivider = YES;
    if (![DecoratedAppSceneViewController hasSplitPairInHostView:self]) {
        LCSplitDividerView *divider = self.splitDivider;
        if (divider.superview) {
            [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
                divider.alpha = 0;
            } completion:^(BOOL finished) {
                if (divider.alpha == 0) {
                    [divider removeFromSuperview];
                }
            }];
        }
        self.isRefreshingDivider = NO;
        return;
    }
    if (!self.splitDivider) {
        LCSplitDividerView *divider = [[LCSplitDividerView alloc] initWithFrame:CGRectZero];
        divider.delegate = self;
        divider.gapWidth = DecoratedAppSceneViewController.splitGap;
        self.splitDivider = divider;
    }
    LCSplitDividerView *divider = self.splitDivider;
    divider.stacksVertically = [self splitStacksVertically];
    CGRect dividerFrame = [self splitDividerFrame];
    if (animated && divider.superview == self && !CGRectEqualToRect(divider.frame, dividerFrame)) {
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
            divider.frame = dividerFrame;
        } completion:nil];
    } else {
        divider.frame = dividerFrame;
    }
    if (divider.superview != self) {
        [divider removeFromSuperview];
        divider.alpha = 0;
        [self addSubview:divider];
    } else if (self.subviews.lastObject != divider) {
        [super bringSubviewToFront:divider];
    }
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        divider.alpha = 1;
    } completion:nil];
    self.isRefreshingDivider = NO;
}

- (void)splitDividerDidBeginMoving:(LCSplitDividerView *)divider {
    self.splitRatioAtDragStart = DecoratedAppSceneViewController.splitRatio;
    if (!self.splitSelectionFeedback) {
        self.splitSelectionFeedback = [UISelectionFeedbackGenerator new];
    }
    [self.splitSelectionFeedback prepare];
}

/// Dragging the pill resizes both halves with the finger, between
/// the least room a half gets on either side.
- (void)splitDivider:(LCSplitDividerView *)divider didMoveBy:(CGFloat)delta {
    CGFloat length = [self splitStacksVertically] ? self.bounds.size.height : self.bounds.size.width;
    if (length <= 0) return;
    CGFloat previous = DecoratedAppSceneViewController.splitRatio;
    [DecoratedAppSceneViewController setSplitRatio:self.splitRatioAtDragStart + delta / length
                                      inHostView:self animated:NO updateInsets:NO];
    // A tick as the divider passes the middle.
    CGFloat ratio = DecoratedAppSceneViewController.splitRatio;
    if ((previous - 0.5) * (ratio - 0.5) < 0) {
        [self.splitSelectionFeedback selectionChanged];
    }
}

- (void)splitDividerDidEndMoving:(LCSplitDividerView *)divider {
    CGFloat ratio = DecoratedAppSceneViewController.splitRatio;
    for (size_t i = 0; i < sizeof(LCSplitDetents) / sizeof(LCSplitDetents[0]); i++) {
        if (fabs(ratio - LCSplitDetents[i]) < LCSplitDetentReach) {
            ratio = LCSplitDetents[i];
            break;
        }
    }
    // Settle on the detent, and tell the guests their safe areas
    // now the frames are final.
    [DecoratedAppSceneViewController setSplitRatio:ratio inHostView:self animated:YES updateInsets:YES];
}

/// A double tap on the pill swaps the two apps between the halves.
- (void)splitDividerDidDoubleTap:(LCSplitDividerView *)divider {
    [DecoratedAppSceneViewController swapSplitWindowsInHostView:self];
}

- (void)splitDivider:(LCSplitDividerView *)divider adjustGrowingFirst:(BOOL)growsFirst {
    CGFloat ratio = DecoratedAppSceneViewController.splitRatio + (growsFirst ? 0.1 : -0.1);
    [DecoratedAppSceneViewController setSplitRatio:ratio inHostView:self animated:YES updateInsets:YES];
}
@end

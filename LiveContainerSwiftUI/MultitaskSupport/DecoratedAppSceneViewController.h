#import "FoundationPrivate.h"
#import "AppSceneViewController.h"

API_AVAILABLE(ios(16.0))
@interface DecoratedAppSceneViewController : UIViewController<AppSceneViewControllerDelegate>
@property(nonatomic) AppSceneViewController* appSceneVC;
@property(nonatomic) UIStackView *view;
@property(nonatomic) UIView *resizeHandle;
@property(nonatomic) UIView* contentView;
@property(nonatomic) UIView *tapOutsideScrim;

@property(nonatomic) BOOL isMaximized;
@property(nonatomic) CGFloat scaleRatio;
/// The container the window's app runs in.
@property(nonatomic, readonly) NSString *dataUUID;
/// Which half of the screen the window is snapped to: 0 floating,
/// 1 first half (top in portrait, left in landscape), 2 second half.
@property(nonatomic, readonly) NSInteger snapSlot;
- (instancetype)initWindowName:(NSString*)windowName bundleId:(NSString*)bundleId dataUUID:(NSString*)dataUUID rootVC:(UIViewController*)rootVC;
- (void)closeWindow;
- (void)maximizeWindow;
- (void)minimizeWindow;
- (void)minimizeWindowPiP;
- (void)unminimizeWindowPiP;
- (void)updateVerticalConstraints;
- (void)updateVerticalConstraintsAnimated:(BOOL)animated;
/// Snaps the window into a half (1 or 2). With `showPicker`, the other
/// half offers the installed apps to open beside it, unless another
/// window already fills that half.
- (void)snapToSlot:(NSInteger)slot showPicker:(BOOL)showPicker;
/// A touch landed in the windows' host view at `point` (host
/// coordinates), called from the host's hit test so touches on the
/// guest app itself are seen too: expanded window controls collapse,
/// revealed full-screen controls hide, and a touch on the clock area
/// of the frontmost full-screen window reveals its controls.
- (void)hostViewDidReceiveTouchAtPoint:(CGPoint)point isFrontmost:(BOOL)isFrontmost;
/// A status bar tap, as UIStatusBarManager reports it. Returns YES
/// when it showed or hid this window's controls (a tap on the clock
/// area, or anywhere while they show), so the tap is not also passed
/// to the guest app as a scroll-to-top.
- (BOOL)handleStatusBarTapAction:(UIAction *)action;

// Tap-outside scrim （挡板）: a tinted view over the guest scene, below
// the window controls and resize handle. While the multitask dock is
// expanded, the first outside tap lands on it and collapses the dock.
// Lives in this container — not in the key window — because the
// window-level scrim could not claim scene-area touches (backboardd
// gives them to the scene's remote layer), while views in this
// container above the scene provably receive touches.
- (void)setTapOutsideScrimVisible:(BOOL)visible;
@property(nonatomic, copy) void (^pidAvailableHandler)(NSNumber *pid, NSError *error);
@end

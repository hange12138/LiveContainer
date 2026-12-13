//
//  LCHomeStyle.swift
//  LiveContainerSwiftUI
//
//  zContainer home-screen look, ported 2026-12-12 from
//  zContainer's old open-source Home code (HomeDesign,
//  HomePhoneLayout, HomeGlass, HomeSearchPill,
//  HomeSettingsArtwork, HomeJiggle, HomeMinusBadge,
//  WallpaperStore/Picker, HomeFolderGlass) and
//  adapted to this fork. Sizes are the old code's
//  measured iOS values, not estimates: on an iPhone 17
//  (402x874) icons are 64pt, the dock is 103.33pt tall
//  with a 17pt side inset and 39pt corners, and the
//  search pill is 30pt tall above the dock.
//

import Combine
import PhotosUI
import SwiftUI
import UIKit

extension CGRect {
    /// Whether two frames agree to within half a
    /// point on every edge: the guard for frame
    /// write-backs from layout, where storing every
    /// reported frame in @State re-rendered the
    /// whole desktop for sub-point moves.
    func lcIsApproximatelyEqual(to other: CGRect,
                                epsilon: CGFloat = 0.5) -> Bool {
        abs(minX - other.minX) <= epsilon
            && abs(minY - other.minY) <= epsilon
            && abs(width - other.width) <= epsilon
            && abs(height - other.height) <= epsilon
    }
}

// MARK: - Metrics (old zc HomeDesign / HomePhoneLayout)

enum LCHomeDesign {
    /// Icon corner radius as a fraction of its size
    /// (HomeDesign.iconCornerFraction).
    static let iconCornerFraction = 0.26
    /// Space between an icon and its name.
    static let labelSpacing = 5.0
    /// Icon name size / weight / line height.
    static let labelFontSize = 12.0
    static let labelLineHeight = 14.3
    /// Soft shadow under names over the wallpaper.
    static let labelShadow = Color.black.opacity(0.45)
    static let labelShadowRadius = 2.0
    /// Search pill (HomeDesign pill* values).
    static let pillHeight = 30.0
    static let pillPadding = 11.5
    static let pillSpacing = 3.17
    static let pillFontSize = 12.0
    static let pillGlyphSize = 9.6
    static let pillTextColor = Color(white: 0.75)
    /// Clear-glass tint in Light Mode / fallback fill.
    static let lightModeClearGlassTint = Color.white.opacity(0.12)
    static let fallbackGlassFill = Color(white: 0.067)
    /// Edit-mode minus badge (HomeDesign.minusBadgeSize).
    static let minusBadgeSize = 22.0
    /// Edit mode's top capsules (HomeDesign
    /// editCapsule* values): 66x28 glass capsules
    /// where the status bar was, as in the
    /// screenshots — the glyph inside may be a plus
    /// or a checkmark, the capsule stays.
    static let editCapsuleWidth = 66.0
    static let editCapsuleHeight = 28.0
    /// The tile a new app's place shows while it
    /// installs (HomeDesign.iconPlaceholder).
    static let iconPlaceholder = Color(white: 0.3)
    /// Page dots in the search pill (HomeDesign
    /// pageDot* / pageDotsPadding): 6.33pt dots 14pt
    /// center to center, 21pt in from the pill's ends.
    static let pageDotSize = 6.33
    static let pageDotSpacing = 7.67
    static let pageDotsPadding = 21.0
    static let pageDotOtherOpacity = 0.45
    /// Folders (HomeDesign folder* values): the mini
    /// icons on a folder tile are 13pt with 3pt gaps
    /// in a 3x3 grid, the open panel's corners are
    /// 40pt with 64pt icons, its name is 34pt bold,
    /// and the glass rim is white at 0.16, 0.75 wide.
    static let folderMiniSize = 13.0
    static let folderMiniGap = 3.0
    static let folderCornerRatio = 40.0 / 64.0
    static let folderTitleSize = 38.0
    static let folderDim = 0.3
    static let folderGlassRim = Color.white.opacity(0.16)
    static let folderGlassRimWidth = 0.75
    static let folderNameFieldCornerRadius = 22.0
    /// Making a folder by dragging (HomeDesign merge*
    /// values): a dragged icon within 0.4 of an icon's
    /// size of its center, across and down, is over
    /// that icon rather than beside it; held there
    /// 350ms the folder forms behind it — glass grown
    /// to 1.25, the icon shrunk to 0.82 inside it, a
    /// folder target grown to 1.12 instead. Neighbors
    /// only make room after a place is hovered 110ms
    /// (reflowDelay), so they do not dodge while the
    /// finger is still travelling onto an icon.
    static let mergeZone = 0.4
    static let mergeDelay = 0.35
    static let mergeTileScale = 1.25
    static let mergeIconScale = 0.82
    static let mergeFolderScale = 1.12
    static let reflowDelay = 0.11
    /// Dragging out of an open folder: the icon's
    /// centre may stray 18pt past the folder's
    /// actual content (title to grid bottom, not the
    /// whole screen) and still be over it; held
    /// further out 130ms it lets out — crossing the
    /// middle of the content's edge is enough, no
    /// long hold at the screen's edge. Moving back
    /// inside cancels the beat.
    static let folderDragMargin = 18.0
    static let folderLeaveDelay = 0.13
    /// Held over an existing folder past its merge
    /// target (mergeDelay) this long again, the
    /// folder opens under the drag so the icon can
    /// be placed inside it without letting go
    /// (zc's timing: 350ms to the target, then
    /// 650ms more to the open panel).
    static let folderHoverOpenDelay = 0.65
    // MARK: Animations (old zc HomeDesign's table)
    //
    // Old zc writes these as spring(duration:bounce:),
    // which is iOS 17+; the deployment target is 15,
    // so each is converted to response/dampingFraction
    // terms: response ~= duration, damping ~= 1-bounce
    // (modeChange has no bounce in old zc; 0.9 keeps a
    // hint of settle without a visible overshoot).
    // Every desktop animation references this table —
    // no scattered spring literals on the desktop.
    /// Icons moving to new places: neighbors making
    /// room, a drop's reflow, paging settling, the
    /// Dock's gap opening (duration 0.35 bounce 0.12).
    static let reflow = Animation.spring(response: 0.35, dampingFraction: 0.88)
    /// A picked-up icon rising under the finger, its
    /// name fading as it goes.
    static let lift = Animation.spring(response: 0.22, dampingFraction: 0.78)
    /// A dropped icon flying to its place, shrinking
    /// back to size, its name fading back in on the
    /// way. The real icon takes over from the ghost
    /// after a distance-scaled beat (0.3s for a short
    /// flight, 0.45s for a long one; see the grid's
    /// finishDrop), not on a fixed timer.
    static let drop = Animation.spring(response: 0.38, dampingFraction: 0.86)
    /// A folder zooming out of its tile or back into
    /// it; its real icons settle in at 0.42s, once
    /// the zoom has all but landed.
    static let folderZoom = Animation.spring(response: 0.40, dampingFraction: 0.88)
    static let folderZoomSettledDelay = 0.42
    /// Pages settling after a swipe (or an edge turn
    /// mid-drag): zc's page turn is 0.3s, quicker
    /// than a reflow, so it has its own spring.
    static let pageSettle = Animation.spring(response: 0.30, dampingFraction: 0.90)
    /// An icon making ready to go into another, or
    /// giving up on it (0.3 / 0.2).
    static let mergeHighlight = Animation.spring(response: 0.3, dampingFraction: 0.8)
    /// Edit mode, search and the page dots appearing
    /// or going away (duration 0.3, no bounce).
    static let modeChange = Animation.spring(response: 0.28, dampingFraction: 0.92)
    /// How an icon comes back to rest when edit mode
    /// ends (HomeDesign.jiggleSettle).
    static let jiggleSettle = Animation.easeOut(duration: 0.3)
    /// How much a dragged icon grows, and the shadow
    /// that lifts it off the others (HomeDesign
    /// liftedScale / liftedShadow*).
    static let liftedScale = 1.12
    static let liftedShadowOpacity = 0.4
    static let liftedShadowRadius = 12.0
    static let liftedShadowOffset = 6.0
    /// How small a dropped icon gets as it goes into
    /// a folder (HomeDesign.intoFolderScale).
    static let intoFolderScale = 0.3
    /// How close to a screen side a dragged icon
    /// turns the page, and how long it waits there
    /// first (HomeDesign pageTurnEdge / Delay).
    static let pageTurnEdge = 28.0
    static let pageTurnDelay = 0.55
    /// Jiggle (HomeDesign jiggle* values).
    static let jiggleTilt = 0.03
    static let jiggleShift = 0.4
    /// Resizing a folder/widget by its corner arc,
    /// old zc HomeWidgetDesign's table (iOS 26.5
    /// SBHIconResizingSettings / SBWidgetIconResize-
    /// GestureHandler): the arc's line width, radius
    /// and inset from the tile's edges, how far past
    /// its square it takes touches, the pressed
    /// scale, and the gesture's heading distance,
    /// overshoot limit, band half width, departure /
    /// arrival progress and content blur. Springs:
    /// tracking follows the finger, reflow is the
    /// neighbours making room (duration 0.67 bounce
    /// 0.15, converted), settle lands the tile.
    static let resizeHandleLineWidth = 11.0
    static let resizeHandleArcRadius = 18.0
    static let resizeHandleInset = 1.0
    static let resizeHandleHitOutset = 18.0
    static let resizeHandlePressedScale = 1.1
    static let resizeStretchDistance = 20.0
    static let resizeOvershootLimit = 20.0
    static let resizeBandHalfWidth = 10.0
    static let resizeDeparture = 0.03
    static let resizeArrival = 0.95
    static let resizeBlur = 15.0
    static let resizeTracking = Animation.spring(response: 0.15, dampingFraction: 0.86)
    static let resizeReflow = Animation.spring(response: 0.67, dampingFraction: 0.85)
    static let resizeSettle = Animation.spring(response: 0.531, dampingFraction: 0.845)
    static let jiggleTiltDuration = 0.128
    static let jiggleShiftXDuration = 0.134
    static let jiggleShiftYDuration = 0.142

    /// Icon size for a screen width, from
    /// HomePhoneLayout's measured table (60 on SE,
    /// 64 on 375-414pt phones, 68 on 420pt+), scaled
    /// a little between sizes.
    static func iconSize(screenWidth: CGFloat) -> CGFloat {
        switch screenWidth {
        case ..<380: return 60
        case ..<418: return 64
        default: return 68
        }
    }

    /// Dock side inset (HomePhoneLayout.dockInset:
    /// 17 on 402/420/440pt phones, 12-14 elsewhere).
    static func dockInset(screenWidth: CGFloat) -> CGFloat {
        screenWidth >= 400 ? 17 : 12
    }

    /// Dock height (HomePhoneLayout.dockHeight:
    /// 103.33 on iPhone 17, 104.67-117.33 on the
    /// larger phones, 93.33-106 on smaller ones).
    static func dockHeight(screenWidth: CGFloat) -> CGFloat {
        // 402pt (iPhone 17) is 103.33; the width-only
        // table follows HomePhoneLayout's measured rows.
        switch screenWidth {
        case ..<380: return 93.33
        case ..<391: return 96
        case ..<400: return 109.33
        case ..<410: return 103.33
        case ..<418: return 106
        case ..<428: return 108.67
        case ..<440: return 106
        default: return 117.33
        }
    }

    /// Dock corner radius: concentric with the icons
    /// / screen corners as in HomePhoneLayout
    /// .dockCornerRadius — 39 on iPhone 17.
    static func dockCornerRadius(screenWidth: CGFloat) -> CGFloat {
        screenWidth >= 400 ? 39 : 34
    }

    /// Distance between dock icon centers
    /// (HomePhoneLayout.dockPitch: 88 on iPhone 17).
    static func dockPitch(screenWidth: CGFloat) -> CGFloat {
        screenWidth >= 428 ? 98.33 : 88
    }

    /// Row pitch of the icon grid
    /// (HomePhoneLayout.rowPitch: 100.33 on iPhone 17).
    static func rowPitch(screenWidth: CGFloat) -> CGFloat {
        switch screenWidth {
        case ..<380: return 95
        case ..<393: return 98
        case ..<400: return 98.67
        case ..<418: return 100.33
        case ..<428: return 104.67
        case ..<440: return 106.67
        default: return 108.67
        }
    }

    /// The measured layout for a whole screen size
    /// (old zc HomePhoneLayout.portrait): the nearest
    /// measured iPhone, scaled when the size is not one
    /// of them. The desktop's paging, Dock and pill all
    /// place themselves from this one table so they
    /// agree with each other — on an iPhone 17
    /// (402x874) firstRowTop is 90, the Dock sits 17pt
    /// off the bottom and the pill's center 35pt above
    /// the Dock's top.
    static func layout(screenSize: CGSize) -> LCHomePhoneLayout {
        LCHomePhoneLayout.portrait(screenSize)
    }

    /// How many icon rows fit a page: rows start at
    /// firstRowTop and pitch by rowPitch, and the last
    /// row's label must clear the search pill. Six on
    /// an iPhone 17, fewer on shorter screens.
    static func rows(screenSize: CGSize) -> Int {
        let layout = layout(screenSize: screenSize)
        let pillTop = screenSize.height - layout.dockInset - layout.dockHeight
            - layout.pillAboveDock - pillHeight / 2
        let cellHeight = layout.iconSize + labelSpacing + labelLineHeight
        let fit = Int((pillTop - layout.firstRowTop - cellHeight) / layout.rowPitch) + 1
        return min(max(fit, 4), 8)
    }
}

/// One measured iPhone home-screen layout (old zc
/// HomePhoneLayout, values measured from iOS itself).
struct LCHomePhoneLayout: Equatable {
    let iconSize: CGFloat
    /// Screen side to the first/last columns' icons.
    let sideInset: CGFloat
    /// Screen top to the first row's icons.
    let firstRowTop: CGFloat
    let rowPitch: CGFloat
    /// The Dock's distance from the screen's sides and
    /// from its bottom.
    let dockInset: CGFloat
    let dockHeight: CGFloat
    let dockPitch: CGFloat
    /// Dock top up to the search pill's center.
    let pillAboveDock: CGFloat

    /// Distance between neighboring columns' centers'
    /// cells: the grid's cell width.
    func columnPitch(screenWidth: CGFloat) -> CGFloat {
        (screenWidth - sideInset * 2 - iconSize) / 3
    }

    /// The Dock panel's frame on a screen of this
    /// size: dockInset off the sides and the bottom.
    func dockRect(screenSize: CGSize) -> CGRect {
        CGRect(x: dockInset,
               y: screenSize.height - dockInset - dockHeight,
               width: screenSize.width - dockInset * 2,
               height: dockHeight)
    }

    /// Centers of `count` Dock icons: one centered
    /// group at dockPitch, as iOS and old zc's
    /// HomeDock place them (three icons sit centered
    /// in the full-width panel, not spread to its
    /// edges). The Dock's rendering and a drag's
    /// hover math share this, so the gap a drag opens
    /// is the slot it lands in.
    func dockSlotCenters(screenSize: CGSize, count: Int) -> [CGPoint] {
        guard count > 0 else { return [] }
        let rect = dockRect(screenSize: screenSize)
        let firstX = screenSize.width / 2 - CGFloat(count - 1) / 2 * dockPitch
        return (0..<count).map { CGPoint(x: firstX + CGFloat($0) * dockPitch, y: rect.midY) }
    }

    static func portrait(_ size: CGSize) -> LCHomePhoneLayout {
        let width = min(size.width, size.height)
        let height = max(size.width, size.height)
        if let measured = measured.first(where: { abs($0.width - width) < 0.5 && abs($0.height - height) < 0.5 }) {
            return measured.layout
        }
        let nearest = measured.min { abs($0.width - width) < abs($1.width - width) }!
        let across = width / nearest.width
        let down = height / nearest.height
        let layout = nearest.layout
        return LCHomePhoneLayout(
            iconSize: layout.iconSize * min(across, down),
            sideInset: layout.sideInset * across,
            firstRowTop: layout.firstRowTop * down,
            rowPitch: layout.rowPitch * down,
            dockInset: layout.dockInset * across,
            dockHeight: layout.dockHeight * min(across, down),
            dockPitch: layout.dockPitch * across,
            pillAboveDock: layout.pillAboveDock * down
        )
    }

    private static let measured: [(width: CGFloat, height: CGFloat, layout: LCHomePhoneLayout)] = [
        // iPhone SE (Home button): the dock runs edge to edge.
        (375, 667, LCHomePhoneLayout(iconSize: 60, sideInset: 28, firstRowTop: 30, rowPitch: 86,
                                     dockInset: 0, dockHeight: 92, dockPitch: 86, pillAboveDock: 14)),
        // iPhone 11 Pro, 12/13 mini.
        (375, 812, LCHomePhoneLayout(iconSize: 64, sideInset: 24.67, firstRowTop: 67, rowPitch: 95,
                                     dockInset: 10, dockHeight: 93.33, dockPitch: 87, pillAboveDock: 27.5)),
        // iPhone 12, 13, 14, 16e, 17e.
        (390, 844, LCHomePhoneLayout(iconSize: 64, sideInset: 28, firstRowTop: 67, rowPitch: 98,
                                     dockInset: 12, dockHeight: 96, dockPitch: 90, pillAboveDock: 32.83)),
        // iPhone 14 Pro, 15, 15 Pro, 16.
        (393, 852, LCHomePhoneLayout(iconSize: 64, sideInset: 28.17, firstRowTop: 80, rowPitch: 98.67,
                                     dockInset: 12, dockHeight: 109.33, dockPitch: 86.33, pillAboveDock: 33)),
        // iPhone 16 Pro, 17, 17 Pro.
        (402, 874, LCHomePhoneLayout(iconSize: 64, sideInset: 30.17, firstRowTop: 90, rowPitch: 100.33,
                                     dockInset: 17, dockHeight: 103.33, dockPitch: 88, pillAboveDock: 35)),
        // iPhone 11, 11 Pro Max.
        (414, 896, LCHomePhoneLayout(iconSize: 64, sideInset: 33, firstRowTop: 70, rowPitch: 102.5,
                                     dockInset: 12, dockHeight: 106, dockPitch: 94.5, pillAboveDock: 33.75)),
        // iPhone Air.
        (420, 912, LCHomePhoneLayout(iconSize: 68, sideInset: 30.67, firstRowTop: 96, rowPitch: 104.67,
                                     dockInset: 17, dockHeight: 108.67, dockPitch: 92.33, pillAboveDock: 35)),
        // iPhone 12/13 Pro Max, 14 Plus.
        (428, 926, LCHomePhoneLayout(iconSize: 68, sideInset: 32.17, firstRowTop: 72, rowPitch: 106.33,
                                     dockInset: 14, dockHeight: 104.67, dockPitch: 98.33, pillAboveDock: 40.17)),
        // iPhone 14 Pro Max, 15/16 Plus, 15 Pro Max.
        (430, 932, LCHomePhoneLayout(iconSize: 68, sideInset: 33, firstRowTop: 84, rowPitch: 106.67,
                                     dockInset: 14, dockHeight: 106, dockPitch: 98.67, pillAboveDock: 40.17)),
        // iPhone 16/17 Pro Max.
        (440, 956, LCHomePhoneLayout(iconSize: 68, sideInset: 35, firstRowTop: 94, rowPitch: 108.67,
                                     dockInset: 17, dockHeight: 117.33, dockPitch: 96, pillAboveDock: 43)),
    ]
}

// MARK: - Glass (old zc HomeGlass, style .dock)

/// Clear Liquid Glass for the dock and search pill:
/// the wallpaper shows through, lit a little in Light
/// Mode. Before iOS 26, a dark fill with a light rim,
/// as old zc falls back.
/// Which glass: clear for the Dock and pill (the
/// wallpaper shows through), regular for edit mode's
/// capsules, whose glyph must stay readable over a
/// light wallpaper — clear glass there washed the
/// white glyph out and the menu platter it morphs
/// into showed white icons on white.
enum LCHomeGlassStyle {
    case clear, regular
}

struct LCHomeGlassBackground: ViewModifier {
    let cornerRadius: CGFloat
    var isCapsule = false
    var style: LCHomeGlassStyle = .clear
    /// Whether the glass reacts to touches, as a
    /// button's does (old zc HomeGlass isInteractive:
    /// clear glass made interactive, so a press
    /// deforms and lights it like iOS's own pill).
    /// Only works on a view that takes the touch
    /// itself — the search pill is a Button for this.
    var isInteractive = false
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), SharedModel.isLiquidGlassEnabled {
            // Regular glass carries its own adaptive
            // fill: no white tint over it in Light Mode
            // (that tint is clear glass's lightening,
            // and over regular it only washed the
            // capsule toward the wallpaper).
            let glass: Glass = style == .regular
                ? .regular
                : colorScheme == .dark
                    ? .clear
                    : .clear.tint(LCHomeDesign.lightModeClearGlassTint)
            let resolved = isInteractive ? glass.interactive() : glass
            if isCapsule {
                content.glassEffect(resolved, in: Capsule())
            } else {
                content.glassEffect(resolved, in: RoundedRectangle(cornerRadius: cornerRadius))
            }
        } else if style == .regular {
            // Before iOS 26 regular glass is a material:
            // frosted and adaptive, so the capsule reads
            // over light and dark wallpapers alike.
            content.background {
                let shape = RoundedRectangle(cornerRadius: isCapsule ? 999 : cornerRadius)
                shape
                    .fill(.regularMaterial)
                    .overlay {
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.35), Color.white.opacity(0.08)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                    }
            }
        } else {
            content.background {
                let shape = RoundedRectangle(cornerRadius: isCapsule ? 999 : cornerRadius)
                shape
                    .fill(LCHomeDesign.fallbackGlassFill.opacity(0.55))
                    .overlay {
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.35), Color.white.opacity(0.08)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                    }
            }
        }
    }
}

extension View {
    func lcHomeGlass(cornerRadius: CGFloat, isCapsule: Bool = false, isInteractive: Bool = false,
                     style: LCHomeGlassStyle = .clear) -> some View {
        modifier(LCHomeGlassBackground(cornerRadius: cornerRadius, isCapsule: isCapsule,
                                       style: style, isInteractive: isInteractive))
    }
}

// MARK: - Folder glass (old zc HomeFolderGlass)

/// The glass of a folder's tile, of the folder
/// previewed while an icon is held over another, of
/// an open folder's panel and of its name field:
/// clear Liquid Glass on iOS 26, as iOS draws
/// folders, and before that the desktop blurred
/// under a thin material with a light rim.
///
/// On iOS 26 it is UIKit's glass, as SpringBoard's
/// is, so it tilts as one with the tile as it
/// jiggles: SwiftUI's glassEffect is drawn as the
/// upright box around a tilted shape, so it grows
/// and shrinks as the icon tilts (old zc's reason
/// for the same choice).
struct LCHomeFolderGlass: ViewModifier, Animatable {
    var cornerRadius: CGFloat
    // The modifier itself must be Animatable or the
    // radius jumps to its target while the panel
    // frame is still travelling (corners balloon
    // on folder close); interpolating here keeps
    // radius proportional to size all the way.
    var animatableData: CGFloat {
        get { cornerRadius }
        set { cornerRadius = newValue }
    }
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), SharedModel.isLiquidGlassEnabled {
            content.background {
                LCHomeFolderGlassView(cornerRadius: cornerRadius, isDark: colorScheme == .dark)
            }
        } else {
            content
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(LCHomeDesign.folderGlassRim, lineWidth: LCHomeDesign.folderGlassRimWidth)
                }
        }
    }
}

@available(iOS 26.0, *)
private struct LCHomeFolderGlassView: UIViewRepresentable, Animatable {
    var cornerRadius: CGFloat
    let isDark: Bool
    // Interpolated by SwiftUI under withAnimation:
    // a plain representable value jumped straight
    // to the target radius while the panel frame
    // was still travelling, so a large folder's
    // corners ballooned then recovered on close.
    var animatableData: CGFloat {
        get { cornerRadius }
        set { cornerRadius = newValue }
    }

    /// What updateUIView last applied, so an update
    /// that changes neither value touches the view
    /// not at all: re-setting the corner
    /// configuration on every SwiftUI update made
    /// every folder tile's glass re-lay-out on
    /// every desktop frame.
    final class Coordinator {
        var cornerRadius: CGFloat?
        var isDark: Bool?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIVisualEffectView {
        let view = UIVisualEffectView(effect: UIGlassEffect(style: .clear))
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIVisualEffectView, context: Context) {
        if context.coordinator.cornerRadius != cornerRadius {
            context.coordinator.cornerRadius = cornerRadius
            view.cornerConfiguration = .corners(radius: .fixed(cornerRadius))
        }
        if context.coordinator.isDark != isDark {
            context.coordinator.isDark = isDark
            view.overrideUserInterfaceStyle = isDark ? .dark : .light
        }
    }
}

extension View {
    func lcFolderGlass(cornerRadius: CGFloat) -> some View {
        modifier(LCHomeFolderGlass(cornerRadius: cornerRadius))
    }
}

// MARK: - Dragging an icon out of its menu

/// The drag an icon offers from its long-press menu,
/// as on iOS: once the menu is open it has the
/// touch, and only a UIKit drag session can carry
/// the finger on from there, so the icon offers
/// this drag and the desktop takes it as a drop
/// target and feeds the finger to edit mode's drag
/// (old zc's HomeIconMenuDrag + HomeIconDropDelegate).
/// The data never leaves the app; which icon it is
/// travels through the drag coordinator, not the
/// provider.
enum LCHomeMenuDrag {
    static let typeIdentifier = "app.livecontainer.home-icon"

    static func provider() -> NSItemProvider {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: typeIdentifier, visibility: .ownProcess) { completion in
            completion(Data(), nil)
            return nil
        }
        return provider
    }
}

/// Window frames reported by layout, held where
/// writing them publishes nothing: the desktop and
/// search report icon frames on every layout pass,
/// and @State storage re-rendered the whole tree
/// for each sub-point move while jiggling or
/// dragging. The frames are read at tap/drag time,
/// never rendered from, so a plain box is enough.
final class LCHomeFrameBox: ObservableObject {
    var frames: [String: CGRect] = [:]
    var settingsFrame: CGRect?
}

// MARK: - Settings icon (old zc HomeSettingsArtwork)

/// The iOS Settings app's own icon, light and dark,
/// drawn by IconServices from the Settings app on the
/// device (old zc's HomeSystemSettingsIcon): the
/// desktop's Settings wears the system's current
/// artwork, following the appearance setting, and no
/// Apple artwork is carried. Kept in Caches per iOS
/// version, so later launches show it at once; until
/// it is ready, or where no route yields it, the
/// drawn stand-in below shows. Before iOS 18 the
/// generator forces the light style, so the dark
/// version is not taken from it there — the
/// stand-in's dark drawing is the dark icon instead
/// of a light icon mislabelled dark.
///
/// The bundle is resolved through LaunchServices and
/// drawn by the daemon (UIImage.systemAppIcon), never
/// read from here: the first version gated on reading
/// /Applications/Preferences.app/Info.plist, which the
/// sandbox refuses, so on device the system icon
/// never arrived and the stand-in stayed up.
final class LCHomeSystemSettingsIcon: ObservableObject {
    static let shared = LCHomeSystemSettingsIcon()

    @Published private(set) var light: UIImage?
    @Published private(set) var dark: UIImage?
    /// A load is in flight; a second artwork appearing
    /// must not start another.
    private var isLoading = false
    /// When each appearance's last load finished
    /// empty-handed, so a failure is retried on a
    /// later appearance (the first attempt can race
    /// the daemon at launch) without hammering it on
    /// every cell that scrolls into view. Per
    /// appearance: the guard used to read only the
    /// light icon, so once light landed a missing
    /// dark icon was never retried and the drawn
    /// stand-in stayed up in dark mode for good.
    private var lastLightFailureAt: Date?
    private var lastDarkFailureAt: Date?

    func image(isDark: Bool) -> UIImage? {
        isDark ? dark : light
    }

    func load() {
        guard !isLoading else { return }
        let wantsLight = light == nil
            && !Self.recentlyFailed(lastLightFailureAt)
        var wantsDark = false
        if #available(iOS 18.0, *) {
            wantsDark = dark == nil
                && !Self.recentlyFailed(lastDarkFailureAt)
        }
        guard wantsLight || wantsDark else { return }
        isLoading = true
        Task.detached(priority: .userInitiated) {
            let light = wantsLight ? Self.icon(isDark: false) : nil
            let dark = wantsDark ? Self.icon(isDark: true) : nil
            await MainActor.run {
                let shared = LCHomeSystemSettingsIcon.shared
                if wantsLight {
                    shared.light = light
                    shared.lastLightFailureAt = light == nil ? Date() : nil
                }
                if wantsDark {
                    shared.dark = dark
                    shared.lastDarkFailureAt = dark == nil ? Date() : nil
                }
                shared.isLoading = false
            }
        }
    }

    private static func recentlyFailed(_ date: Date?) -> Bool {
        guard let date else { return false }
        return Date().timeIntervalSince(date) < 15
    }

    private static func icon(isDark: Bool) -> UIImage? {
        let saved = cacheURL(isDark: isDark)
        if let image = UIImage(contentsOfFile: saved.path) {
            if isUsable(image) {
                return image
            }
            // A cached tile that fails the content
            // check (the black square an earlier route
            // handed back) is deleted, not served and
            // not left to be re-read every launch:
            // regeneration below starts clean.
            try? FileManager.default.removeItem(at: saved)
        }
        guard let image = UIImage.systemAppIcon(
                forBundleIdentifier: "com.apple.Preferences",
                dark: isDark),
              isUsable(image), let png = image.pngData() else {
            return nil
        }
        try? FileManager.default.createDirectory(
            at: saved.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        try? png.write(to: saved, options: .atomic)
        return image
    }

    /// Big enough to be the Home Screen icon (60pt at
    /// the screen's scale) rather than a placeholder
    /// speck a route handed back, and actually
    /// carrying artwork by the one shared content
    /// check (UIImage.lcHasIconContent) — the same
    /// bar every systemAppIcon route applies,
    /// repeated here so a cached black tile is
    /// regenerated, not served.
    private static func isUsable(_ image: UIImage) -> Bool {
        guard let cgImage = image.cgImage else { return false }
        return cgImage.width >= 40 && cgImage.height >= 40
            && UIImage.lcHasIconContent(image)
    }

    private static func cacheURL(isDark: Bool) -> URL {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let version = "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"
        let caches = FileManager.default.urls(for: .cachesDirectory,
                                              in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return caches
            .appendingPathComponent("HomeScreen", isDirectory: true)
            .appendingPathComponent(
                // v4: earlier caches are not read
                // again — v1 saved behind its sandbox-
                // refused gate, v2 could save the black
                // tile a borderless generation handed
                // back, and v3 could save the older /
                // monochrome variant the daemon and
                // UIKit routes returned ahead of
                // generation. Generation from the
                // literal system path stands first now;
                // the cache starts clean behind it.
                "SettingsIcon-v4-\(version)-\(isDark ? "dark" : "light").png")
    }
}

/// The iOS Settings icon: the system's own where
/// it can be drawn (above), and a drawn stand-in in
/// the same style where it can't. On iOS 26 that is
/// the current system's grey tile with a white
/// double gear (measured from zc's icon on device:
/// tile white 0.46, outer gear 0.9, inner gear
/// 0.65, spokes to the right and the two left
/// diagonals); before iOS 26, old zc's silver tile
/// (near black in dark mode) with a dark, finely
/// toothed gear, a light ring and a three-spoke
/// wheel. Every entry point — desktop, Dock, drag
/// ghost and the Settings morph's gear — draws this
/// one view, so they cannot disagree.
struct LCHomeSettingsArtwork: View {
    let size: CGFloat
    var isDark = false


    private static let teeth = 36

    /// The artwork as one image, for the UIKit icon
    /// host Settings now shares with the apps (the
    /// same long-press menu glass and lift): the
    /// system's icon where it has arrived, else the
    /// drawn stand-in rendered once. Cached by size
    /// and appearance; the system image's arrival
    /// changes the key, so the stand-in never sticks
    /// past it.
    @MainActor
    static func uiImage(size: CGFloat, isDark: Bool) -> UIImage {
        // Drawn artwork wins outright: the private
        // generation routes hand back wrong variants
        // (old silver / monochrome) that pass content
        // checks and cover the measured zc/iOS grey
        // tile + white double gear. Deterministic
        // drawn art is the icon, not a stand-in.
        let key = "\(size)-\(isDark)-drawn"
        if let cached = imageCache[key] {
            return cached
        }
        let image: UIImage
        if #available(iOS 16.0, *) {
            let renderer = ImageRenderer(
                content: LCHomeSettingsArtwork(size: size, isDark: isDark))
            renderer.scale = UIScreen.main.scale
            image = renderer.uiImage ?? drawnFallback(size: size,
                                                      isDark: isDark)
        } else {
            image = drawnFallback(size: size, isDark: isDark)
        }
        imageCache[key] = image
        return image
    }

    private static var imageCache: [String: UIImage] = [:]

    /// Before iOS 16's ImageRenderer: the grey tile
    /// and a white gear glyph, close enough for the
    /// beat until the system's icon arrives.
    private static func drawnFallback(size: CGFloat,
                                      isDark: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreen.main.scale
        format.opaque = false
        return UIGraphicsImageRenderer(
            size: CGSize(width: size, height: size),
            format: format).image { context in
            let rect = CGRect(x: 0, y: 0, width: size, height: size)
            let radius = size * LCHomeDesign.iconCornerFraction
            UIBezierPath(roundedRect: rect, cornerRadius: radius).addClip()
            UIColor(white: isDark ? 0.16 : 0.46, alpha: 1).setFill()
            context.fill(rect)
            let config = UIImage.SymbolConfiguration(
                pointSize: size * 0.62, weight: .regular)
            if let gear = UIImage(systemName: "gearshape.fill",
                                  withConfiguration: config)?
                .withTintColor(.white, renderingMode: .alwaysOriginal) {
                let gearSize = gear.size
                gear.draw(in: CGRect(
                    x: (size - gearSize.width) / 2,
                    y: (size - gearSize.height) / 2,
                    width: gearSize.width, height: gearSize.height))
                let innerConfig = UIImage.SymbolConfiguration(
                    pointSize: size * 0.38, weight: .regular)
                if let inner = UIImage(systemName: "gearshape.fill",
                                       withConfiguration: innerConfig)?
                    .withTintColor(UIColor(white: isDark ? 0.42 : 0.58,
                                           alpha: 1),
                                   renderingMode: .alwaysOriginal) {
                    let innerSize = inner.size
                    inner.draw(in: CGRect(
                        x: (size - innerSize.width) / 2,
                        y: (size - innerSize.height) / 2,
                        width: innerSize.width,
                        height: innerSize.height))
                }
            }
        }
    }

    var body: some View {
        // Drawn only (see uiImage): no system image
        // ever covers the measured double gear.
        drawnArtwork
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * LCHomeDesign.iconCornerFraction))
        .overlay {
            // The hairline every icon wears against the
            // wallpaper, drawn or system-drawn alike.
            RoundedRectangle(cornerRadius: size * LCHomeDesign.iconCornerFraction)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }

    /// Whether this system wears the iOS 26 icon: a
    /// grey tile and white gear, in light and dark
    /// alike (the dark tile only goes darker).
    private var isCurrentSystemStyle: Bool {
        if #available(iOS 26.0, *) {
            return true
        }
        return false
    }

    /// The stand-in where the system's icon can't be
    /// drawn. The iOS 26 drawing follows the measured
    /// frame: tile 0.50 over 0.42 (dark 0.20 over
    /// 0.12), outer gear and spokes near white, the
    /// smaller gear behind them at 0.65, the field
    /// between the spokes a shade under the tile.
    /// Before iOS 26 its dark colours are the measured
    /// ones: tile 0.42, gear 0.84, inner ring 0.55,
    /// hub 0.43 — the earlier, paler set read washed
    /// out beside the real dark icons.
    @ViewBuilder
    private var drawnArtwork: some View {
        if isCurrentSystemStyle {
            currentDrawnArtwork
        } else {
            legacyDrawnArtwork
        }
    }

    private var currentDrawnArtwork: some View {
        Canvas { context, canvasSize in
            let side = canvasSize.width
            let center = CGPoint(x: side / 2, y: side / 2)
            let gear = isDark
                ? Gradient(colors: [Color(white: 0.92), Color(white: 0.76)])
                : Gradient(colors: [Color(white: 0.97), Color(white: 0.85)])
            let innerGear = isDark
                ? Gradient(colors: [Color(white: 0.55), Color(white: 0.42)])
                : Gradient(colors: [Color(white: 0.68), Color(white: 0.55)])
            let field = isDark
                ? Gradient(colors: [Color(white: 0.16), Color(white: 0.1)])
                : Gradient(colors: [Color(white: 0.44), Color(white: 0.37)])
            let top = CGPoint(x: side / 2, y: side * 0.08)
            let bottom = CGPoint(x: side / 2, y: side * 0.92)

            // The outer gear, then the field cut back
            // inside it so only its toothed ring stands.
            context.fill(
                Self.gear(center: center, outerRadius: side * 0.380,
                          innerRadius: side * 0.340, teeth: Self.teeth),
                with: .linearGradient(gear, startPoint: top, endPoint: bottom)
            )
            context.fill(Self.circle(center: center, radius: side * 0.300),
                         with: .linearGradient(field, startPoint: top, endPoint: bottom))
            // The smaller gear behind the spokes, its
            // centre cut back the same way.
            context.fill(
                Self.gear(center: center, outerRadius: side * 0.252,
                          innerRadius: side * 0.224, teeth: 28),
                with: .linearGradient(innerGear, startPoint: top, endPoint: bottom)
            )
            context.fill(Self.circle(center: center, radius: side * 0.200),
                         with: .linearGradient(field, startPoint: top, endPoint: bottom))
            // Three spokes, to the right and the two
            // left diagonals, joining hub to outer ring.
            for angle in [0.0, 120.0, -120.0] {
                context.fill(
                    Self.spoke(center: center, angle: angle, length: side * 0.315, width: side * 0.064),
                    with: .linearGradient(gear, startPoint: top, endPoint: bottom)
                )
            }
            context.fill(Self.circle(center: center, radius: side * 0.072),
                         with: .linearGradient(gear, startPoint: top, endPoint: bottom))
            context.fill(Self.circle(center: center, radius: side * 0.027),
                         with: .color(Color(white: isDark ? 0.14 : 0.4)))
        }
        .background(
            LinearGradient(
                colors: isDark ? [Color(white: 0.2), Color(white: 0.12)] : [Color(white: 0.5), Color(white: 0.42)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var legacyDrawnArtwork: some View {
        Canvas { context, canvasSize in
            let side = canvasSize.width
            let center = CGPoint(x: side / 2, y: side / 2)
            let dark = isDark
                ? Gradient(colors: [Color(white: 0.84), Color(white: 0.62)])
                : Gradient(colors: [Color(white: 0.36), Color(white: 0.17)])
            let light = isDark
                ? Gradient(colors: [Color(white: 0.55), Color(white: 0.38)])
                : Gradient(colors: [Color(white: 0.93), Color(white: 0.7)])
            let top = CGPoint(x: side / 2, y: side * 0.08)
            let bottom = CGPoint(x: side / 2, y: side * 0.92)

            context.fill(
                Self.gear(center: center, outerRadius: side * 0.390, innerRadius: side * 0.352),
                with: .linearGradient(dark, startPoint: top, endPoint: bottom)
            )
            context.fill(Self.circle(center: center, radius: side * 0.335), with: .linearGradient(light, startPoint: top, endPoint: bottom))
            context.fill(Self.circle(center: center, radius: side * 0.3), with: .linearGradient(dark, startPoint: top, endPoint: bottom))
            context.fill(Self.circle(center: center, radius: side * 0.258), with: .linearGradient(light, startPoint: bottom, endPoint: top))
            for angle in [-90.0, 30.0, 150.0] {
                context.fill(
                    Self.spoke(center: center, angle: angle, length: side * 0.27, width: side * 0.08),
                    with: .linearGradient(dark, startPoint: top, endPoint: bottom)
                )
            }
            context.fill(Self.circle(center: center, radius: side * 0.1), with: .linearGradient(dark, startPoint: top, endPoint: bottom))
            context.fill(Self.circle(center: center, radius: side * 0.04), with: .color(Color(white: isDark ? 0.43 : 0.78)))
        }
        .background(
            LinearGradient(
                colors: isDark ? [Color(white: 0.42), Color(white: 0.28)] : [Color(white: 0.87), Color(white: 0.6)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private static func circle(center: CGPoint, radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private static func gear(center: CGPoint, outerRadius: CGFloat, innerRadius: CGFloat,
                             teeth: Int = 36) -> Path {
        let step = 2 * Double.pi / Double(teeth)
        func point(_ angle: Double, _ radius: CGFloat) -> CGPoint {
            CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        }
        var path = Path()
        for tooth in 0..<teeth {
            let middle = Double(tooth) * step - Double.pi / 2
            let corners = [
                point(middle - step * 0.3, innerRadius),
                point(middle - step * 0.18, outerRadius),
                point(middle + step * 0.18, outerRadius),
                point(middle + step * 0.3, innerRadius),
            ]
            if tooth == 0 {
                path.move(to: corners[0])
            } else {
                path.addLine(to: corners[0])
            }
            for corner in corners.dropFirst() {
                path.addLine(to: corner)
            }
        }
        path.closeSubpath()
        return path
    }

    private static func spoke(center: CGPoint, angle: Double, length: CGFloat, width: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: 0, y: -width / 2, width: length, height: width), cornerRadius: width / 2)
            .applying(CGAffineTransform(rotationAngle: angle * .pi / 180))
            .applying(CGAffineTransform(translationX: center.x, y: center.y))
    }
}

// MARK: - Jiggle (old zc HomeJiggle)

/// The jiggle's tilt and shift as a modifier of
/// their own, for the pre-iOS 17 scoping above.
private struct LCHomeJigglePose: ViewModifier {
    let tilt: Double
    let x: Double
    let y: Double
    let anchor: UnitPoint

    func body(content: Content) -> some View {
        content
            .rotationEffect(.radians(tilt), anchor: anchor)
            .offset(x: x, y: y)
    }
}

/// Edit-mode wobble as SpringBoard makes it: a tilt
/// and two shifts at once, each at its own pace, each
/// icon starting at its own point in the swing.
struct LCHomeJiggle: ViewModifier {
    let isActive: Bool
    let seed: Int
    /// Where the tilt pivots: the icon's centre, not
    /// the whole cell's (icon over label) — pivoting
    /// on the cell centre swung the icon itself in a
    /// small arc around a point below it, which read
    /// as the make-way neighbours wobbling off their
    /// places. Callers whose view is the icon alone
    /// keep the default centre.
    var anchor: UnitPoint = .center
    /// When the jiggle started, so its amplitude can
    /// ramp in from nothing. Without the ramp an icon
    /// jumps straight to whatever point in its swing
    /// the clock says — and under edit mode's spring
    /// transaction that jump overshot into a few big
    /// wobbles before settling into the normal jiggle.
    @State private var activatedAt: Date?
    /// Edit mode just ended: the swing's pose at that
    /// moment and when it was caught, so the icon
    /// eases back to rest from where it stood
    /// (HomeDesign.jiggleSettle, easeOut 0.3) instead
    /// of stopping dead mid-tilt.
    @State private var settleStart: Date?
    @State private var settleTilt = 0.0
    @State private var settleX = 0.0
    @State private var settleY = 0.0

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: nil,
                                paused: !isActive && settleStart == nil)) { timeline in
            let pose = pose(at: timeline.date)
            // The swing is driven by the clock, a new
            // value every frame; no implicit animation
            // may chase it, or edit mode's entry spring
            // turns the first frames into a large
            // overshoot. Scoped to the tilt/shift alone
            // (old zc's way): a transaction nil-ing the
            // animation killed every animation in the
            // subtree — the make-way neighbours and
            // the resize arc under this modifier stood
            // dead while the icon swung. The scoped
            // animation modifier is iOS 17; before it,
            // the pose as its own modifier wearing
            // animation(nil) scopes the same way —
            // a ViewModifier's animation applies to
            // its modifications only, not the subtree.
            Group {
                if #available(iOS 17.0, *) {
                    content.animation(nil) { icon in
                        icon.rotationEffect(.radians(pose.tilt),
                                            anchor: anchor)
                            .offset(x: pose.x, y: pose.y)
                    }
                } else {
                    content.modifier(
                        LCHomeJigglePose(tilt: pose.tilt, x: pose.x,
                                         y: pose.y, anchor: anchor)
                            .animation(nil))
                }
            }
        }
        .onAppear {
            if isActive, activatedAt == nil {
                activatedAt = Date()
            }
        }
        .onChange(of: isActive) { active in
            if active {
                settleStart = nil
                activatedAt = Date()
            } else {
                // Catch the pose before the amplitude
                // goes: it is what settles to rest.
                let caught = swingPose(at: Date(),
                                       amplitude: amplitude(at: Date(), active: true))
                settleTilt = caught.tilt
                settleX = caught.x
                settleY = caught.y
                settleStart = Date()
                activatedAt = nil
            }
        }
        // The settle is over: stop the clock. Keyed
        // on isActive so re-entering edit mode mid-
        // settle cancels the clearing.
        .task(id: isActive) {
            guard !isActive, settleStart != nil else { return }
            try? await Task.sleep(nanoseconds: 320_000_000)
            if !Task.isCancelled {
                settleStart = nil
            }
        }
    }

    /// The icon's pose now: swinging while active,
    /// easing out of the caught pose for jiggleSettle's
    /// 0.3s after, at rest otherwise. The settle's
    /// remaining fraction is easeOut's complement,
    /// (1-t)^3, sampled off the same clock.
    private func pose(at date: Date) -> (tilt: Double, x: Double, y: Double) {
        if isActive {
            return swingPose(at: date, amplitude: amplitude(at: date, active: true))
        }
        guard let settleStart else { return (0, 0, 0) }
        let t = min(max(date.timeIntervalSince(settleStart) / 0.3, 0), 1)
        let remaining = (1 - t) * (1 - t) * (1 - t)
        return (settleTilt * remaining,
                settleX * remaining,
                settleY * remaining)
    }

    private func swingPose(at date: Date,
                           amplitude: Double) -> (tilt: Double, x: Double, y: Double) {
        let time = date.timeIntervalSinceReferenceDate
        return (
            tilt: -LCHomeDesign.jiggleTilt * amplitude
                * swing(time + start(0), oneWay: LCHomeDesign.jiggleTiltDuration),
            x: LCHomeDesign.jiggleShift * amplitude
                * swing(time + start(1), oneWay: LCHomeDesign.jiggleShiftXDuration),
            y: LCHomeDesign.jiggleShift * amplitude
                * swing(time + start(2), oneWay: LCHomeDesign.jiggleShiftYDuration))
    }

    /// 0 at the moment the jiggle starts, easing to
    /// the full swing over a third of a second.
    private func amplitude(at date: Date, active: Bool) -> Double {
        guard active, let activatedAt else { return 0 }
        let t = min(max(date.timeIntervalSince(activatedAt) / 0.35, 0), 1)
        return t * t * (3 - 2 * t)
    }

    private func swing(_ time: Double, oneWay: Double) -> Double {
        let cycle = (time / oneWay).truncatingRemainder(dividingBy: 2)
        // Ease in and out at each end (old zc's bezier
        // 0.36,0 -> 0.63,1, approximated with cosine).
        func ease(_ t: Double) -> Double { (1 - cos(t * .pi)) / 2 }
        if cycle < 1 {
            return 1 - 2 * ease(cycle)
        }
        return -1 + 2 * ease(cycle - 1)
    }

    private func start(_ motion: UInt64) -> Double {
        var hash = UInt64(truncatingIfNeeded: seed) &* 0x9E37_79B9_7F4A_7C15 &+ (motion &+ 1) &* 0xBF58_476D_1CE4_E5B9
        hash ^= hash >> 31
        hash = hash &* 0x94D0_49BB_1331_11EB
        hash ^= hash >> 29
        return Double(hash % 100) / 100
    }
}

/// A jiggle seed that is the same for the same icon
/// every time: String.hashValue is salted per
/// process and, worse, a slot-identified cell handed
/// a new icon changed phase mid-swing — one of the
/// reorder flickers. FNV-1a over the id, as old zc
/// seeds from the item id.
func lcHomeStableSeed(_ id: String) -> Int {
    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in id.utf8 {
        hash ^= UInt64(byte)
        hash = hash &* 0x0000_0100_0000_01b3
    }
    return Int(truncatingIfNeeded: hash)
}

extension View {
    func lcHomeJiggle(isActive: Bool, seed: Int, anchor: UnitPoint = .center) -> some View {
        modifier(LCHomeJiggle(isActive: isActive, seed: seed, anchor: anchor))
    }

    /// The jiggle anchor for a cell whose tile of
    /// `tileHeight` stands over its label: the tile's
    /// centre as a fraction of the cell's height.
    func lcHomeJiggle(isActive: Bool, seed: Int, tileHeight: CGFloat) -> some View {
        let cellHeight = tileHeight + LCHomeDesign.labelSpacing
            + LCHomeDesign.labelLineHeight
        return lcHomeJiggle(isActive: isActive, seed: seed,
                            anchor: UnitPoint(x: 0.5,
                                              y: (tileHeight / 2) / cellHeight))
    }
}

// MARK: - Minus badge (old zc HomeMinusBadge)

/// The minus badge on an icon's top-left corner in
/// edit mode, desktop and Dock alike, which asks
/// whether to uninstall the app. The badge drawn is
/// 22pt; its touch area is the full 44pt around it
/// (old zc HomeMinusBadge), so a tap aimed at the
/// corner lands even while the icon jiggles. Callers
/// offset it so the drawn circle's center sits 3pt
/// in from the icon's corner (HomeDesign
/// minusBadgeInset): with the 44pt frame that is an
/// offset of -19 from the icon's top-left, plus
/// whatever the cell adds before the icon.
struct LCHomeMinusBadge: View {
    /// The app's name, for VoiceOver.
    let title: String
    /// Asks whether to uninstall the app.
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "minus")
                .font(.system(size: LCHomeDesign.minusBadgeSize * 0.5, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: LCHomeDesign.minusBadgeSize,
                       height: LCHomeDesign.minusBadgeSize)
                // Circle(), not .circle: the Shape
                // static members are iOS 16+ and the
                // deployment target is 15.
                .background(Color(white: 0.85), in: Circle())
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .transition(.scale(scale: 0.4).combined(with: .opacity))
        .accessibilityLabel(Text("卸载 \(title)"))
    }
}

// MARK: - Install progress pie (old zc HomeProgressPie)

/// The progress iOS draws over an app that is
/// downloading or installing: the icon dims, and a
/// clear ring in its middle fills with a clear
/// wedge as the work goes on, letting the icon (or
/// the placeholder tile) show through the cut-out.
struct LCHomeProgressPie: View {
    /// How far the work has come, from 0 to 1.
    let progress: Double
    /// The icon's corner radius, so the dimming
    /// follows its shape.
    let cornerRadius: CGFloat

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            context.fill(Path(roundedRect: bounds, cornerRadius: cornerRadius),
                         with: .color(.black.opacity(0.55)))

            // The ring and the wedge are cut out of
            // the dimming.
            context.blendMode = .clear
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            let ringRadius = size.width * 0.27
            let ringWidth = max(size.width * 0.035, 1.5)
            var ring = Path()
            ring.addArc(center: center, radius: ringRadius,
                        startAngle: .zero, endAngle: .degrees(360),
                        clockwise: false)
            context.stroke(ring, with: .color(.black), lineWidth: ringWidth)

            let wedgeRadius = ringRadius - ringWidth / 2 - size.width * 0.03
            let fraction = min(max(progress, 0), 1)
            if fraction > 0 {
                var wedge = Path()
                wedge.move(to: center)
                wedge.addArc(center: center, radius: wedgeRadius,
                             startAngle: .degrees(-90),
                             endAngle: .degrees(-90 + 360 * fraction),
                             clockwise: false)
                wedge.closeSubpath()
                context.fill(wedge, with: .color(.black))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Status bar visibility

/// Makes edit mode's (and an open folder's) hidden
/// status bar actually hide, every time. SwiftUI's
/// .statusBarHidden alone was unreliable here: it
/// sat inside the NavigationView, whose navigation
/// controller is what UIKit asks for the status bar
/// appearance, and the multitask window host can
/// also pin the status bar visible through
/// LCStatusBarManager's overriding setter when a
/// guest window leaves the front — after that the
/// SwiftUI preference never showed again, and edit
/// mode's capsules sat under a live status bar and
/// took no taps. So the caller also puts
/// .statusBarHidden on the outermost view, and this
/// probe re-asks UIKit for the appearance and, while
/// hidden, applies the same overriding setter the
/// window host uses; leaving edit mode clears only
/// an override this probe itself set, so a guest
/// window's own status-bar fix is never stomped.
///
/// The SwiftUI preference itself, for the outermost
/// view: statusBarHidden is iOS 16+, so before that
/// the older statusBar(hidden:) carries it (the
/// deployment target is 15).
struct LCHomeStatusBarHiddenPreference: ViewModifier {
    let isHidden: Bool

    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.statusBarHidden(isHidden)
        } else {
            content.statusBar(hidden: isHidden)
        }
    }
}

struct LCHomeStatusBarVisibility: UIViewRepresentable {
    let isHidden: Bool

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.statusBarHiddenWanted = isHidden
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.statusBarHiddenWanted = isHidden
    }

    static func dismantleUIView(_ view: ProbeView, coordinator: ()) {
        view.clearOverride()
    }

    final class ProbeView: UIView {
        var statusBarHiddenWanted = false {
            didSet {
                if statusBarHiddenWanted != oldValue {
                    apply()
                }
            }
        }
        /// Whether this probe set the overriding
        /// hidden state, and so owns clearing it.
        private var appliedOverride = false
        /// Bumped on every apply so a delayed
        /// re-apply from an earlier state cannot
        /// resurrect it.
        private var generation = 0

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                apply()
            }
        }

        func clearOverride() {
            generation += 1
            if appliedOverride {
                appliedOverride = false
                if #available(iOS 16.0, *) {
                    _ = LCStatusBarManager.lc_setOverridingStatusBarHidden(false)
                }
            }
        }

        private func apply() {
            generation += 1
            let appliedGeneration = generation
            applyNow()
            // Once more after the entry animation and
            // any menu dismissal settle: both can
            // re-ask UIKit for the appearance in
            // between and land back on visible.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self, self.generation == appliedGeneration else { return }
                self.applyNow()
            }
        }

        private func applyNow() {
            // The overriding setter exists on iOS 16+;
            // before that the outermost SwiftUI
            // preference below is the whole mechanism.
            if #available(iOS 16.0, *) {
                if statusBarHiddenWanted {
                    if LCStatusBarManager.lc_setOverridingStatusBarHidden(true) {
                        appliedOverride = true
                    }
                } else if appliedOverride {
                    appliedOverride = false
                    _ = LCStatusBarManager.lc_setOverridingStatusBarHidden(false)
                }
            }
            // The SwiftUI preference lives on the
            // outermost view; make UIKit re-read it
            // through the whole controller chain
            // (hosting -> navigation -> content),
            // which is the chain that decides.
            var controller = window?.rootViewController
            while let current = controller {
                current.setNeedsStatusBarAppearanceUpdate()
                controller = current.children.first
            }
            window?.rootViewController?.setNeedsStatusBarAppearanceUpdate()
        }
    }
}

// MARK: - Wallpaper (old zc WallpaperStore / Picker)

/// The home-screen wallpaper: a photo the user chose
/// (kept as a JPEG in Documents, shown scaledToFill
/// full screen), or the default drawn halo. One
/// shared store so Settings and the home screen's
/// edit-mode menu change the same wallpaper.
final class LCHomeWallpaperStore: ObservableObject {
    static let shared = LCHomeWallpaperStore()

    @Published private(set) var image: UIImage?
    @Published private(set) var isCustom = false
    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LCHomeWallpaper.jpg")
    }

    private init() {
        load()
    }

    func load() {
        let url = fileURL
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return }
            DispatchQueue.main.async {
                self?.image = image
                self?.isCustom = true
            }
        }
    }

    /// Makes photo data the wallpaper: decoded,
    /// downscaled to at most 1600pt on the long side
    /// and saved as JPEG, as old zc keeps a file the
    /// size of the largest screens.
    func set(data: Data) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self, let original = UIImage(data: data) else { return }
            let maxSide: CGFloat = 1600
            let scale = min(1, maxSide / max(original.size.width, original.size.height))
            let size = CGSize(width: original.size.width * scale, height: original.size.height * scale)
            let renderer = UIGraphicsImageRenderer(size: size)
            let resized = renderer.image { _ in
                original.draw(in: CGRect(origin: .zero, size: size))
            }
            if let jpeg = resized.jpegData(compressionQuality: 0.85) {
                try? jpeg.write(to: self.fileURL, options: .atomic)
            }
            DispatchQueue.main.async {
                self.image = resized
                self.isCustom = true
            }
        }
    }

    func useDefault() {
        try? FileManager.default.removeItem(at: fileURL)
        image = nil
        isCustom = false
    }

}

/// Full-screen wallpaper behind the home screen: the
/// chosen photo scaledToFill (dimmed a little in
/// Dark Mode, HomeDesign.wallpaperDimming 0.22), or
/// the default halo — a soft warm glow on near
/// black, as zContainer ships — never a flat blue
/// gradient.
struct LCHomeWallpaperView: View {
    @ObservedObject var store = LCHomeWallpaperStore.shared
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Color.black
            .overlay {
                if let image = store.image {
                    ZStack {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                        Color.black
                            .opacity(colorScheme == .dark ? 0.22 : 0)
                    }
                } else {
                    ZStack {
                        LinearGradient(
                            colors: [
                                Color(red: 0.16, green: 0.12, blue: 0.20),
                                Color(red: 0.05, green: 0.05, blue: 0.10),
                                Color(red: 0.02, green: 0.02, blue: 0.04),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        RadialGradient(
                            colors: [
                                Color(red: 0.85, green: 0.55, blue: 0.35).opacity(0.55),
                                Color(red: 0.45, green: 0.30, blue: 0.55).opacity(0.25),
                                Color.clear,
                            ],
                            center: UnitPoint(x: 0.5, y: 0.28),
                            startRadius: 10,
                            endRadius: 420
                        )
                        RadialGradient(
                            colors: [
                                Color(red: 0.25, green: 0.45, blue: 0.65).opacity(0.35),
                                Color.clear,
                            ],
                            center: UnitPoint(x: 0.85, y: 0.85),
                            startRadius: 10,
                            endRadius: 380
                        )
                    }
                }
            }
            .clipped()
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// Photo picker that makes the chosen photo the
/// wallpaper (old zc WallpaperPicker, via PHPicker
/// so it also works before iOS 16).
struct LCHomeWallpaperPicker: ViewModifier {
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented) {
            LCHomePhotoPickerView(isPresented: $isPresented)
                .ignoresSafeArea()
        }
    }
}

private struct LCHomePhotoPickerView: UIViewControllerRepresentable {
    @Binding var isPresented: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(isPresented: $isPresented)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        @Binding var isPresented: Bool
        init(isPresented: Binding<Bool>) {
            _isPresented = isPresented
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            isPresented = false
            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else { return }
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                guard let image = object as? UIImage,
                      let data = image.jpegData(compressionQuality: 0.95) else { return }
                LCHomeWallpaperStore.shared.set(data: data)
            }
        }
    }
}

extension View {
    func lcWallpaperPicker(isPresented: Binding<Bool>) -> some View {
        modifier(LCHomeWallpaperPicker(isPresented: isPresented))
    }
}

// MARK: - Search pill (old zc HomeSearchPill)

/// The small glass "Search" pill above the dock
/// (old zc HomeSearchPill + HomePillRow): 30pt tall,
/// magnifying glass + "搜索", clear glass. It is a
/// Button wearing interactive glass, as old zc makes
/// it, so a press deforms and lights the glass the
/// way iOS's own pill does — a plain view with a drag
/// gesture on it never engages the interactive
/// glass, which is why pressing it used to do
/// nothing visible. Tapping opens Spotlight-style
/// search (LCHomeSearchView). With more than one
/// page, the page dots take its place while the
/// pages move, in edit mode, and while it is held;
/// dragging sideways while holding scrubs the pages
/// (old zc HomePillRow's scrub, a high-priority drag
/// over the button: a tap still reaches the button,
/// once the finger moves the scrub takes over).
/// Holding it still past a second is the hidden
/// apps' unlock.
struct LCHomeSearchPill: View {
    /// Text, glyph and dots colour: black over a
    /// bright wallpaper, white over a dark one,
    /// sampled from the wallpaper behind the pill by
    /// the caller (the clear glass lets it through,
    /// so the old fixed light grey vanished on a
    /// light photo). The same colour in and out of
    /// edit mode — one capsule, one rule.
    var foregroundColor: Color = LCHomeDesign.pillTextColor
    /// How many desktop pages there are, and which is
    /// showing — the dots a held pill displays.
    var pageCount: Int = 1
    var currentPage: Int = 0
    /// Where the pages stand between pages while a
    /// swipe is in flight (1.5 = halfway from page 1
    /// to page 2), so the dots cross-fade with the
    /// finger and the brighter dot switches as the
    /// swipe passes halfway. Nil rests on currentPage.
    var pageProgress: Double? = nil
    /// The pages are moving or edit mode is on: the
    /// dots show in place of "搜索", as on iOS.
    var showsDots: Bool = false
    /// Whether a tap opens search: not in edit mode,
    /// where the pill is only the page indicator. The
    /// dots lingering after a page turn do not block
    /// the tap.
    var tapOpensSearch: Bool = true
    /// A quick tap: open search.
    let action: () -> Void
    /// Held past a second and released: the hidden
    /// apps' unlock, which used to hide behind a triple
    /// tap on the app counter. The dots show meanwhile,
    /// so the hold still reads as the page indicator.
    var onLongHold: (() -> Void)? = nil
    /// Dragging sideways while holding scrubs through
    /// the pages: the page the finger has scrubbed to.
    var onScrubPage: ((Int) -> Void)? = nil

    @State private var isPressing = false
    @State private var isScrubbing = false
    @State private var scrubStartPage = 0
    @State private var suppressNextTap = false

    private var showsPageDots: Bool {
        pageCount > 1 && (isPressing || isScrubbing || showsDots)
    }

    /// A dot's brightness from the pages' fractional
    /// place: full on the page showing, fading to the
    /// other dots' opacity a page away, so mid-swipe
    /// the two dots trade brightness continuously and
    /// the brighter one is the page past halfway.
    private func dotOpacity(_ page: Int) -> Double {
        let progress = pageProgress ?? Double(currentPage)
        let nearness = max(0, 1 - abs(progress - Double(page)))
        return LCHomeDesign.pageDotOtherOpacity
            + (1 - LCHomeDesign.pageDotOtherOpacity) * nearness
    }

    var body: some View {
        Button {
            if suppressNextTap {
                suppressNextTap = false
            } else if tapOpensSearch {
                action()
            }
        } label: {
            Group {
                if showsPageDots {
                    HStack(spacing: LCHomeDesign.pageDotSpacing) {
                        ForEach(0..<pageCount, id: \.self) { page in
                            Circle()
                                .fill(foregroundColor.opacity(dotOpacity(page)))
                                .frame(width: LCHomeDesign.pageDotSize, height: LCHomeDesign.pageDotSize)
                        }
                    }
                    .frame(height: LCHomeDesign.pillHeight)
                    .padding(.horizontal, LCHomeDesign.pageDotsPadding)
                } else {
                    HStack(spacing: LCHomeDesign.pillSpacing) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: LCHomeDesign.pillGlyphSize, weight: .semibold))
                        Text("搜索")
                            .font(.system(size: LCHomeDesign.pillFontSize, weight: .medium))
                    }
                    .foregroundStyle(foregroundColor)
                    .frame(height: LCHomeDesign.pillHeight)
                    .padding(.horizontal, LCHomeDesign.pillPadding)
                }
            }
            .lcHomeGlass(cornerRadius: LCHomeDesign.pillHeight / 2, isCapsule: true, isInteractive: true)
            // The press highlight over the glass: on
            // iOS 26 the interactive glass lights
            // itself; this keeps the same read on the
            // fallback glass and under the dots.
            .overlay {
                Capsule()
                    .fill(Color.white.opacity(isPressing || isScrubbing ? 0.16 : 0))
                    .allowsHitTesting(false)
            }
            // A taller touch area than the pill, which
            // is only 30 points high (old zc pads it to
            // the minimum touch size the same way).
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // No scale of our own on a press, as in old
        // zc's HomeSearchPill: the interactive glass
        // deforms and lights under the finger by
        // itself, and that is the whole press effect.
        // A scaleEffect on top of it (1.22 pressing,
        // 1.55 scrubbing) swelled the pill far past
        // iOS's. The highlight overlay above keeps a
        // press readable on the fallback glass.
        .animation(LCHomeDesign.modeChange, value: showsPageDots)
        // Press state and the long hold, without
        // stealing the tap: the pressing callback
        // fires the moment the finger lands, and the
        // hold completing suppresses the tap the
        // button would otherwise fire on release.
        .onLongPressGesture(minimumDuration: 1.2, maximumDistance: 24, pressing: { pressing in
            isPressing = pressing
            if pressing {
                suppressNextTap = false
            }
        }, perform: {
            suppressNextTap = true
            onLongHold?()
        })
        // The scrub, over the button as in old zc: it
        // needs 8 points of travel, so taps and holds
        // are untouched, and it outranks the page
        // swipe behind the pill.
        .highPriorityGesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    if !isScrubbing {
                        isScrubbing = true
                        scrubStartPage = currentPage
                    }
                    if pageCount > 1 {
                        // 20pt of travel per page, old
                        // zc's pageScrubStep.
                        let scrubbed = scrubStartPage + Int((value.translation.width / 20).rounded())
                        onScrubPage?(min(max(scrubbed, 0), pageCount - 1))
                    }
                }
                .onEnded { _ in
                    isScrubbing = false
                },
            including: pageCount > 1 ? .all : .subviews
        )
        .accessibilityLabel(Text("搜索"))
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(Text("第 \(currentPage + 1) 页，共 \(max(pageCount, 1)) 页"))
    }
}

/// Spotlight-style search over the home screen (old
/// zc HomeSearchView, iPhone layout): the wallpaper
/// blurred (24) and dimmed (0.35) behind, sections
/// from the top — recent apps as suggestions before
/// anything is typed, then matching apps in a
/// 4-column grid — and the glass field capsule
/// (48pt) at the bottom above the keyboard. A tap
/// beside the results, or the field's clear/close,
/// returns to the desktop.
struct LCHomeSearchView: View {
    @Binding var query: String
    /// Recent apps, most recent first (suggestions).
    let suggestions: [LCAppModel]
    /// Apps matching the query.
    let results: [LCAppModel]
    let darkModeIcon: Bool
    let onLaunch: (LCAppModel, CGRect?) -> Void
    let onClose: () -> Void
    @FocusState private var fieldFocused: Bool
    /// Icon frames by bundle path, in a box nothing
    /// observes: layout reports them every pass, and
    /// storing each report in @State re-rendered the
    /// search grid for sub-point moves. Read only
    /// when an icon is tapped.
    @StateObject private var iconFrames = LCHomeFrameBox()
    /// The keyboard's overlap, tracked here because
    /// the desktop no longer lets the keyboard shrink
    /// it (a folder rename used to scale the whole
    /// desktop up): the field rides above the
    /// keyboard by this much instead.
    @State private var keyboardHeight: CGFloat = 0

    var body: some View {
        ZStack {
            LCHomeWallpaperView()
                .scaleEffect(1.25)
                .blur(radius: 30)
                .overlay(Color.black.opacity(0.28))
                .ignoresSafeArea()
                .onTapGesture(perform: close)

            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        if query.isEmpty {
                            if !suggestions.isEmpty {
                                searchHeader("建议")
                                searchGrid(apps: Array(suggestions.prefix(8)))
                            }
                        } else if results.isEmpty {
                            Text("无结果")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.64))
                                .frame(maxWidth: .infinity)
                                .padding(.top, 60)
                        } else {
                            searchGrid(apps: results)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 54)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                fieldBar
                    .padding(.horizontal, 8)
                    .padding(.bottom, 3 + keyboardHeight)
            }
        }
        .onReceive(NotificationCenter.default.publisher(
            for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = note.userInfo?[
                UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
            else { return }
            let overlap = max(UIScreen.main.bounds.height - frame.minY, 0)
            withAnimation(.easeOut(duration: 0.25)) {
                keyboardHeight = overlap
            }
        }
        .onReceive(NotificationCenter.default.publisher(
            for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.25)) {
                keyboardHeight = 0
            }
        }
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .bottom))
                .combined(with: .offset(y: 28)),
            removal: .opacity.combined(with: .offset(y: 16))))
        .onAppear {
            // Old zc waits a beat for the keyboard.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                fieldFocused = true
            }
        }
    }

    private func close() {
        query = ""
        fieldFocused = false
        onClose()
    }

    /// Epsilon-guarded frame write-back, as on the
    /// desktop: layout reports every pass, and
    /// storing each report re-rendered the search
    /// grid for sub-point moves.
    private func storeSearchIconFrame(_ frame: CGRect, for key: String) {
        if let existing = iconFrames.frames[key],
           existing.lcIsApproximatelyEqual(to: frame) {
            return
        }
        iconFrames.frames[key] = frame
    }

    /// An app's frame key: its bundle path, not its
    /// display name — two apps can share a name, and
    /// the second one's frame overwrote the first's,
    /// so a launch flew from the wrong icon.
    private func frameKey(_ app: LCAppModel) -> String {
        app.appInfo.relativeBundlePath ?? app.displayName
    }

    private func searchHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.64))
            .frame(height: 36, alignment: .leading)
    }

    private func searchGrid(apps: [LCAppModel]) -> some View {
        let iconSize = min(LCHomeDesign.iconSize(screenWidth: UIScreen.main.bounds.width), 56)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 16) {
            ForEach(apps, id: \.self) { app in
                Button {
                    let frame = iconFrames.frames[frameKey(app)]
                    close()
                    onLaunch(app, frame)
                } label: {
                    VStack(spacing: LCHomeDesign.labelSpacing) {
                        Group {
                            if let icon = app.appInfo.iconIsDarkIcon(darkModeIcon) {
                                Image(uiImage: icon).resizable().scaledToFit()
                            } else {
                                RoundedRectangle(cornerRadius: iconSize * LCHomeDesign.iconCornerFraction)
                                    .fill(Color.white.opacity(0.25))
                            }
                        }
                        .frame(width: iconSize, height: iconSize)
                        .clipShape(RoundedRectangle(cornerRadius: iconSize * LCHomeDesign.iconCornerFraction))
                        .background {
                            // The icon's window frame, for
                            // a launch that brings a
                            // running window forward.
                            GeometryReader { geo in
                                Color.clear
                                    .onAppear {
                                        storeSearchIconFrame(
                                            geo.frame(in: .global),
                                            for: frameKey(app))
                                    }
                                    .onChange(of: geo.frame(in: .global)) { frame in
                                        storeSearchIconFrame(frame,
                                                             for: frameKey(app))
                                    }
                            }
                        }
                        Text(app.displayName)
                            .font(.system(size: LCHomeDesign.labelFontSize, weight: .medium))
                            .foregroundStyle(.white)
                            .shadow(color: LCHomeDesign.labelShadow, radius: LCHomeDesign.labelShadowRadius, y: 1)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
        .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 24))
    }

    /// The bottom glass field capsule (old zc
    /// HomeSearchField): 48pt tall, magnifying glass
    /// 12pt in, 17pt medium white text, placeholder
    /// white at 25%, clear button while typing.
    private var fieldBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white)
            // foregroundColor, not foregroundStyle: the
            // Text-returning foregroundStyle is iOS 17+,
            // and prompt needs a Text (deployment is 15).
            TextField("", text: $query, prompt: Text("搜索").foregroundColor(Color.white.opacity(0.25)))
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white)
                .tint(.white)
                .focused($fieldFocused)
                .submitLabel(.search)
                .onSubmit {
                    // Filtered on the spot, not from
                    // `results`: those ride the query's
                    // 200ms debounce, so a fast Return
                    // launched the previous query's
                    // first app. The suggestions carry
                    // every app (Dock first, then the
                    // rest), so the instant filter over
                    // them is the same set, current.
                    let typed = query.trimmingCharacters(
                        in: .whitespacesAndNewlines)
                    let first = typed.isEmpty ? results.first
                        : suggestions.first { app in
                            app.appInfo.displayName()
                                .localizedCaseInsensitiveContains(typed)
                                || (app.appInfo.bundleIdentifier() ?? "")
                                .localizedCaseInsensitiveContains(typed)
                        }
                    if let first {
                        let frame = iconFrames.frames[frameKey(first)]
                        close()
                        onLaunch(first, frame)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .symbolRenderingMode(.monochrome)
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            } else {
                Button(action: close) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .symbolRenderingMode(.monochrome)
                        .foregroundStyle(Color.white.opacity(0.6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("取消"))
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, query.isEmpty ? 12 : 5.5)
        .frame(height: 48)
        .lcHomeGlass(cornerRadius: 24, isCapsule: true)
    }
}

// MARK: - Presentation helpers

/// Hides the navigation bar on the home screen so
/// the wallpaper runs through the status bar with no
/// material strip (iOS 16+; before that the bar
/// stays, inline and empty).
struct LCHomeNavBarHidden: ViewModifier {
    let hidden: Bool
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.toolbar(hidden ? .hidden : .visible, for: .navigationBar)
        } else {
            content
        }
    }
}

// MARK: - Settings zoom presentation

/// Settings opening from its icon and shrinking back
/// into it, as an app opens. This used to be the
/// system zoom transition (navigationTransition
/// .zoom), but that scales the whole presenting
/// screen — wallpaper and all — and the presented
/// screen's square corners stuck out past the
/// shrinking frame, four obvious corners over the
/// desktop. So the morph is drawn here instead: a
/// clear full-screen host whose one panel grows
/// from the icon's frame to the screen and shrinks
/// back into it, clipped to a rounded rect whose
/// radius follows the frame (the icon's own radius
/// at the icon, flattening only as it reaches the
/// screen's edges, so at rest it fills the display
/// with no corner slivers). The desktop behind is
/// untouched by the morph: the wallpaper stays
/// completely still (no scale, blur or dimming —
/// animating a full-screen blur stuttered on
/// device) and the caller scales only the icon
/// layer a little, driven by `backdropProgress`.
///
/// Settings' own close button calls the explicit
/// close handed down through the environment
/// (`lcSettingsClose`), which runs the same shrink
/// back into the desktop Settings icon as every
/// other way out, then actually dismisses. It must
/// not call SwiftUI's dismiss(): that dismissal is
/// performed by the presenting controller and
/// bypasses the host's dismiss override entirely,
/// so the panel vanished at once and only the
/// desktop's un-sinking animated afterwards — the
/// X felt laggier than the swipe and animated
/// differently from it. A left-edge swipe on
/// Settings' root page also goes back to the
/// desktop, as in zContainer: the panel follows
/// the finger right, and letting go past a
/// threshold (or flicking) shrinks it back into
/// its icon, while letting go short of it springs
/// the panel back. On a pushed page the same edge
/// swipe stays the navigation pop, and there is
/// no swipe-down dismissal.
/// The one way Settings closes: shrink back into
/// its desktop icon, exactly as the left-edge swipe
/// return does. Handed to Settings through the
/// environment by the presentation below; nil
/// anywhere Settings is not in the morph, where
/// the close button falls back to dismiss().
private struct LCSettingsCloseKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var lcSettingsClose: (() -> Void)? {
        get { self[LCSettingsCloseKey.self] }
        set { self[LCSettingsCloseKey.self] = newValue }
    }
}

struct LCSettingsZoomPresentation<SettingsContent: View>: ViewModifier {
    @Binding var isPresented: Bool
    /// The Settings icon's frame in window
    /// coordinates, wherever it stands (Dock or
    /// desktop), read at the moment it is tapped.
    let iconFrame: () -> CGRect?
    /// Whether the icon wears its dark artwork, so
    /// the morph starts from the icon as drawn.
    let isDarkIcon: Bool
    /// 0 on the desktop, 1 with Settings fully open:
    /// the caller scales the icon layer by this, in
    /// step with the morph and with an edge swipe.
    /// The wallpaper is not driven by it at all.
    @Binding var backdropProgress: Double
    /// The desktop/Dock Settings icon hidden while
    /// the morph stands in its place: set when the
    /// morph takes over (only where it has an icon
    /// frame to land in), cleared as the shrink
    /// lands, a beat before the host goes, so the
    /// gear hands over to the real icon instead of
    /// doubling it through the whole flight.
    @Binding var iconHidden: Bool
    let onDismiss: () -> Void
    @ViewBuilder let settingsContent: () -> SettingsContent

    // StateObject, not State: the presenter is a
    // reference type whose identity must survive
    // this modifier being recreated.
    @StateObject private var presenter = LCSettingsZoomPresenter()

    func body(content: Content) -> some View {
        content.onChange(of: isPresented) { presented in
            if presented {
                present()
            } else {
                presenter.close()
            }
        }
    }

    private func present() {
        let model = LCSettingsZoomModel(iconFrame: iconFrame(), isDarkIcon: isDarkIcon)
        // Re-read at close: the icon may have moved
        // (page turned, Dock edited) while Settings
        // stood open, and the shrink must land where
        // the icon stands now, not where it stood
        // when tapped.
        model.iconFrameProvider = iconFrame
        model.onProgress = { progress in
            // Gate the edge swipe's per-frame values:
            // the desktop layer re-renders on each
            // write, so only real movement lands.
            // The endpoints always land.
            if abs(progress - backdropProgress) > 0.0015
                || progress == 0 || progress == 1 {
                backdropProgress = progress
            }
        }
        model.onIconHiddenChange = { hidden in
            iconHidden = hidden
        }
        model.onClosed = {
            isPresented = false
            onDismiss()
        }
        presenter.present(
            model: model,
            content: settingsContent()
                .environment(\.lcSettingsClose) { [weak model] in
                    model?.close()
                })
    }
}

/// The morph's state: one progress value, 0 at the
/// icon and 1 full screen, animated with a spring
/// both ways. Closing waits for the shrink before
/// the host is dismissed, so the panel lands in the
/// icon instead of vanishing mid-flight.
private final class LCSettingsZoomModel: ObservableObject {
    @Published var progress: Double = 0
    /// How far a left-edge swipe has pulled the open
    /// panel right, in points. While the finger is
    /// down the host moves the panel with a UIKit
    /// transform and this stays 0: publishing it per
    /// frame re-rendered the whole Settings list and
    /// the desktop behind it on every move, which is
    /// what made the swipe stutter. It is set once,
    /// at the moment a swipe earns the close, to the
    /// finger's travel — the host clears its
    /// transform in the same turn — so the shrink
    /// starts from under the finger; the content
    /// view weights it by progress, so as the shrink
    /// runs the offset melts away and the panel
    /// still lands exactly in its icon.
    @Published var dragOffset: CGFloat = 0
    /// The same, for a swipe down: how far the panel
    /// has been pulled down when the swipe earns the
    /// close, handed over in the turn the host clears
    /// its transform, weighted by progress in the
    /// content so the panel still lands in its icon.
    @Published var dragOffsetY: CGFloat = 0
    /// The finger's current travel during an edge
    /// swipe, kept unpublished for the reason above;
    /// only the release decision reads it.
    private var edgeDragTranslation: CGFloat = 0
    private var downDragTranslation: CGFloat = 0
    var iconFrame: CGRect?
    /// Where the icon stands now, re-read at close.
    var iconFrameProvider: (() -> CGRect?)?
    /// The icon frame moved at close: the host's
    /// swipe shrink aims at the same place.
    var onIconFrameChanged: ((CGRect?) -> Void)?
    /// The Settings artwork variant as it stands NOW,
    /// not as captured when the panel opened: changing
    /// the appearance inside Settings flips the desktop
    /// icon behind the panel, and the gear shrinking
    /// back into it must wear the new variant. The
    /// close spring publishes progress, so the content
    /// re-reads this as the shrink runs.
    var isDarkIcon: Bool { LCAppearance.isDarkIcon }
    var onProgress: ((Double) -> Void)?
    /// Hide/show the desktop Settings icon the morph
    /// stands in for (the presentation's iconHidden
    /// binding, handed over as a closure like the
    /// backdrop's progress).
    var onIconHiddenChange: ((Bool) -> Void)?
    /// This opening actually hid the icon, so the
    /// close knows to bring it back — an opening
    /// with no icon frame never hid it and must not
    /// toggle it either.
    private var didHideIcon = false
    /// The shrink finished: dismiss the host.
    var onFinish: (() -> Void)?
    /// The host is gone: sync the binding back.
    var onClosed: (() -> Void)?

    private var wantsOpen = false
    private var isClosing = false
    private var isEdgeDragging = false
    private var isDownDragging = false
    /// The open spring has landed. An edge swipe
    /// grabbed mid-growth would offset a panel that
    /// is still flying out of its icon, so the
    /// gesture only arms once Settings is at rest.
    private var isSettledOpen = false
    private var finishWorkItem: DispatchWorkItem?
    private var iconUnhideWorkItem: DispatchWorkItem?
    private var settleWorkItem: DispatchWorkItem?

    /// Whether a left-edge swipe may start now:
    /// Settings fully open and at rest, not already
    /// shrinking away. The host also checks the
    /// navigation depth before letting it begin.
    var canEdgeDrag: Bool {
        wantsOpen && isSettledOpen && !isClosing
    }

    /// Whether a swipe down may start now: the same
    /// settled-open state the edge swipe needs.
    var canDownDrag: Bool { canEdgeDrag }

    init(iconFrame: CGRect?, isDarkIcon: Bool) {
        self.iconFrame = iconFrame
        // isDarkIcon is read live (above); the argument
        // stays so the presentation keeps handing over
        // the variant the icon wore when tapped.
        _ = isDarkIcon
    }

    func requestOpen() {
        wantsOpen = true
        isClosing = false
        isEdgeDragging = false
        isDownDragging = false
        isSettledOpen = false
        finishWorkItem?.cancel()
        finishWorkItem = nil
        // Reopened mid-shrink: the close's unhide must
        // not land under the new flight.
        iconUnhideWorkItem?.cancel()
        iconUnhideWorkItem = nil
        settleWorkItem?.cancel()
        // The morph stands where the icon stands, so
        // the icon itself goes — from this same turn,
        // on both ways in (a fresh present and a
        // shrink turned around, which both land
        // here). No icon frame, no hiding: the morph
        // grows from its stand-in spot and the real
        // icon is not under it.
        if iconFrame != nil {
            didHideIcon = true
            onIconHiddenChange?(true)
        }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.76)) {
            progress = 1
            dragOffset = 0
            dragOffsetY = 0
            onProgress?(1)
        }
        let settle = DispatchWorkItem { [weak self] in
            self?.isSettledOpen = true
        }
        settleWorkItem = settle
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: settle)
    }

    func close() {
        guard wantsOpen || progress > 0, !isClosing else { return }
        wantsOpen = false
        isClosing = true
        isEdgeDragging = false
        isDownDragging = false
        // No frame refresh on close: while Settings
        // is open the icon layer stands scaled 0.90,
        // so the reported frame is the scaled one —
        // refreshing shrank the panel to a place
        // offset toward screen centre, then the
        // layer unscaled and the icon jumped. The
        // opening frame (unscaled, or the folder
        // slot it grew from) is where it lands.
        isSettledOpen = false
        settleWorkItem?.cancel()
        settleWorkItem = nil
        // One continuous spring home, underdamped
        // enough to overshoot past the icon a touch
        // (progress < 0: the gear swells a little
        // where it stands — see the content) and
        // settle as a normal icon. There is no
        // second rebound stage after it lands, as
        // zc's close has none. The left-edge swipe
        // release lands here too, so both ways out
        // share the one spring.
        withAnimation(.spring(response: 0.44, dampingFraction: 0.62)) {
            progress = 0
            // An edge swipe that earned the close
            // leaves the panel pulled right; the
            // offset springs away with the shrink
            // (the content weights it by progress),
            // so the panel glides from under the
            // finger back into its icon.
            dragOffset = 0
            dragOffsetY = 0
            onProgress?(0)
        }
        if didHideIcon {
            // The real icon returns at 0.60s, as the
            // gear lands on its frame, and the host
            // goes at 0.68s: the last beat of the
            // overshoot plays over the icon itself,
            // handing over instead of vanishing to
            // reveal it.
            let unhide = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.didHideIcon = false
                self.onIconHiddenChange?(false)
            }
            iconUnhideWorkItem = unhide
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.66,
                                          execute: unhide)
        }
        let work = DispatchWorkItem { [weak self] in
            self?.onFinish?()
        }
        finishWorkItem = work
        // The spring (response 0.40, damping 0.72)
        // is still visibly settling at 0.58s; the
        // host goes at 0.68s, once the gear has
        // landed and the overshoot has played out.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.68, execute: work)
    }

    // MARK: Left-edge swipe back to the desktop

    func beginEdgeDrag() {
        guard canEdgeDrag else { return }
        isEdgeDragging = true
        edgeDragTranslation = 0
    }

    /// The panel follows the finger under the host's
    /// UIKit transform; here the travel is remembered,
    /// unpublished, for the release decision, and the
    /// shrink's progress drives the desktop icon
    /// layer's scale 1:1 with the finger, as the
    /// system zoom's interactive return does in
    /// zContainer. The Settings list itself never
    /// re-renders per frame — that was the stutter —
    /// and the backdrop write is gated where it lands.
    func updateEdgeDrag(translation: CGFloat, width: CGFloat,
                        shrinkProgress: Double) {
        guard isEdgeDragging else { return }
        edgeDragTranslation = max(translation, 0)
        onProgress?(min(max(shrinkProgress, 0), 1))
    }

    /// Let go: past roughly a quarter of the screen
    /// (capped, so wide screens do not demand a
    /// long pull), or flicked right, the swipe has
    /// earned the close and the panel shrinks into
    /// its icon from where the finger left it.
    /// Short of that it springs back to full screen.
    /// Returns whether it is closing, so the host
    /// knows to hand its transform over to the
    /// shrink (closing) or spring it back itself.
    func endEdgeDrag(translation: CGFloat, velocity: CGFloat, width: CGFloat,
                     shrinkProgress: Double, shrinkDragOffset: CGFloat) -> Bool {
        guard isEdgeDragging else { return false }
        isEdgeDragging = false
        let travel = max(translation, 0)
        edgeDragTranslation = 0
        let threshold = min(110, width * 0.28)
        let flicked = travel > 36 && velocity > 650
        if travel > threshold || flicked {
            // Hand the swipe's shrink to the morph:
            // progress and dragOffset take the values
            // the host's transform had reached, in
            // this same turn the host clears that
            // transform, so the panel does not jump
            // and close() springs it the rest of the
            // way into its icon (see close()).
            progress = min(max(shrinkProgress, 0), 1)
            dragOffset = shrinkDragOffset
            close()
            return true
        }
        springBackFromEdgeDrag()
        return false
    }

    /// The system took the gesture away (a call, a
    /// sheet, another recognizer winning): the
    /// panel springs back rather than sticking
    /// pulled sideways.
    func cancelEdgeDrag() {
        guard isEdgeDragging else { return }
        isEdgeDragging = false
        edgeDragTranslation = 0
        springBackFromEdgeDrag()
    }

    private func springBackFromEdgeDrag() {
        // The host springs its transform back; here
        // only the icon layer returns, in step.
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            dragOffset = 0
            dragOffsetY = 0
            onProgress?(1)
        }
    }

    // MARK: Swipe down to close

    func beginDownDrag() {
        guard canDownDrag else { return }
        isDownDragging = true
        downDragTranslation = 0
    }

    /// The panel follows the finger down under the
    /// host's transform; the desktop icon layer
    /// un-sinks with the shrink's progress, exactly
    /// as the edge swipe drives it.
    func updateDownDrag(translation: CGFloat, shrinkProgress: Double) {
        guard isDownDragging else { return }
        downDragTranslation = max(translation, 0)
        onProgress?(min(max(shrinkProgress, 0), 1))
    }

    /// Let go: past the threshold, or flicked down,
    /// the panel shrinks into its icon from where
    /// the finger left it — progress and dragOffsetY
    /// take the transform's values in this same
    /// turn, the host clears its transform, and
    /// close() springs the rest, with no transform
    /// decay of its own to double the motion. Short
    /// of it, the panel springs back. Returns
    /// whether it is closing.
    func endDragClose(progress: Double, offsetY: CGFloat,
                      velocity: CGFloat, height: CGFloat) -> Bool {
        guard isDownDragging else { return false }
        isDownDragging = false
        let travel = downDragTranslation
        downDragTranslation = 0
        let threshold = min(140, height * 0.18)
        let flicked = travel > 36 && velocity > 650
        if travel > threshold || flicked {
            self.progress = min(max(progress, 0), 1)
            dragOffsetY = offsetY
            close()
            return true
        }
        springBackFromEdgeDrag()
        return false
    }

    func cancelDownDrag() {
        guard isDownDragging else { return }
        isDownDragging = false
        downDragTranslation = 0
        springBackFromEdgeDrag()
    }
}

/// Presents and dismisses the morph's host without
/// any system transition of its own: the panel's
/// growth is the whole animation, and the desktop
/// behind the clear host is never transformed.
private final class LCSettingsZoomPresenter: ObservableObject {
    private var host: LCSettingsZoomHostController?
    private var model: LCSettingsZoomModel?

    func present<Content: View>(model: LCSettingsZoomModel, content: Content) {
        if let existing = self.model, host != nil {
            // Reopened while it was shrinking away:
            // turn the same morph around, aiming at
            // where the icon stands for this opening.
            existing.iconFrameProvider = model.iconFrameProvider
            if let frame = model.iconFrame {
                existing.iconFrame = frame
                host?.settingsIconFrame = frame
            }
            existing.requestOpen()
            return
        }
        guard let presenter = LCIconExportHelper.topViewController(),
              presenter.presentedViewController == nil else {
            model.onClosed?()
            return
        }
        self.model = model
        let host = LCSettingsZoomHostController(
            rootView: AnyView(LCSettingsZoomContent(model: model) { content }))
        host.modalPresentationStyle = .overFullScreen
        host.view.backgroundColor = .clear
        host.onDismissRequest = { [weak model] in
            model?.close()
        }
        host.onEdgeDragShouldBegin = { [weak model] in
            model?.canEdgeDrag ?? false
        }
        host.onEdgeDragBegan = { [weak model] in
            model?.beginEdgeDrag()
        }
        host.onEdgeDragChanged = { [weak model] translation, width, shrinkProgress in
            model?.updateEdgeDrag(translation: translation, width: width,
                                  shrinkProgress: shrinkProgress)
        }
        host.settingsIconFrame = model.iconFrame
        host.onEdgeDragEnded = { [weak model] translation, velocity, width, shrinkProgress, shrinkDragOffset in
            model?.endEdgeDrag(translation: translation, velocity: velocity, width: width,
                               shrinkProgress: shrinkProgress,
                               shrinkDragOffset: shrinkDragOffset) ?? false
        }
        host.onEdgeDragCancelled = { [weak model] in
            model?.cancelEdgeDrag()
        }
        host.onDownDragShouldBegin = { [weak model] in
            model?.canDownDrag ?? false
        }
        host.onDownDragBegan = { [weak model] in
            model?.beginDownDrag()
        }
        host.onDownDragChanged = { [weak model] translation, shrinkProgress in
            model?.updateDownDrag(translation: translation,
                                  shrinkProgress: shrinkProgress)
        }
        host.onDownDragEnded = { [weak model] progress, offsetY, velocity, height in
            model?.endDragClose(progress: progress, offsetY: offsetY,
                                velocity: velocity, height: height) ?? false
        }
        host.onDownDragCancelled = { [weak model] in
            model?.cancelDownDrag()
        }
        model.onIconFrameChanged = { [weak host] frame in
            host?.settingsIconFrame = frame
        }
        model.onFinish = { [weak self] in
            self?.finish()
        }
        self.host = host
        presenter.present(host, animated: false) {
            model.requestOpen()
        }
    }

    func close() {
        model?.close()
    }

    private func finish() {
        let host = self.host
        let model = self.model
        self.host = nil
        self.model = nil
        guard let host else {
            model?.onClosed?()
            return
        }
        host.dismissBypassingRequest(animated: false) {
            model?.onClosed?()
        }
    }
}

/// The clear host. Settings' close button calls
/// the explicit environment close, which shrinks
/// the panel into its icon first; only the
/// presenter's own dismissal, after the shrink,
/// goes through here. (SwiftUI's dismiss() would
/// bypass this override via the presenting
/// controller, vanishing the panel at once — that
/// was the X button's different, laggier
/// animation.)
///
/// It also owns the left-edge swipe back to the
/// desktop. A UIScreenEdgePanGestureRecognizer
/// (the system's ~20pt edge) rather than a SwiftUI
/// DragGesture strip: it never blocks taps along
/// the edge, it cancels the touches under it once
/// it begins like the navigation pop does, and
/// `gestureRecognizerShouldBegin` can look at
/// Settings' navigation stack — on the root page
/// the swipe is ours (back to the desktop), on a
/// pushed page it refuses and the system's
/// interactive pop keeps the edge, so returning
/// to Settings' root works exactly as before.
/// Sheets Settings presents (Sources, Tweaks, the
/// wallpaper picker) cover this view, so their
/// touches never reach the recognizer at all.
private final class LCSettingsZoomHostController: UIHostingController<AnyView>,
    UIGestureRecognizerDelegate {
    var onDismissRequest: (() -> Void)?
    var onEdgeDragShouldBegin: (() -> Bool)?
    var onEdgeDragBegan: (() -> Void)?
    /// Finger travel right, the host's width, and
    /// the shrink progress the swipe has reached,
    /// so the desktop icon layer un-sinks with the
    /// finger.
    var onEdgeDragChanged: ((CGFloat, CGFloat, Double) -> Void)?
    /// Finger travel right, its velocity right in
    /// points per second, the host's width, and the
    /// morph progress / drag offset the swipe's
    /// shrink had reached; returns whether the
    /// release earned the close.
    var onEdgeDragEnded: ((CGFloat, CGFloat, CGFloat, Double, CGFloat) -> Bool)?
    /// The desktop Settings icon's frame in window
    /// coordinates: the swipe shrinks the panel
    /// toward it, top edge coming down, as the
    /// system zoom's interactive return does in
    /// zContainer.
    var settingsIconFrame: CGRect?
    var onEdgeDragCancelled: (() -> Void)?
    /// The swipe down: same contract as the edge
    /// swipe, mirrored — the panel shrinks toward
    /// its icon as the finger pulls it down.
    var onDownDragShouldBegin: (() -> Bool)?
    var onDownDragBegan: (() -> Void)?
    var onDownDragChanged: ((CGFloat, Double) -> Void)?
    var onDownDragEnded: ((Double, CGFloat, CGFloat, CGFloat) -> Bool)?
    var onDownDragCancelled: (() -> Void)?
    private var bypassesRequest = false
    /// The Settings list's scroll view, held still
    /// while a swipe down owns the finger.
    private weak var heldScrollView: UIScrollView?

    override func viewDidLoad() {
        super.viewDidLoad()
        let edgePan = UIScreenEdgePanGestureRecognizer(
            target: self, action: #selector(handleEdgePan(_:)))
        edgePan.edges = .left
        edgePan.delegate = self
        view.addGestureRecognizer(edgePan)
        // The swipe down. It only begins where it
        // cannot steal a scroll: from the top band
        // (the title area), or with the Settings list
        // already at its top and the finger clearly
        // heading down — see gestureRecognizerShouldBegin.
        let downPan = UIPanGestureRecognizer(
            target: self, action: #selector(handleDownPan(_:)))
        downPan.delegate = self
        downPan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(downPan)
    }

    @objc private func handleEdgePan(_ recognizer: UIScreenEdgePanGestureRecognizer) {
        // Window coordinates, not the view's: once
        // the shrink transform scales the view, its
        // own coordinates divide the travel by the
        // scale and the release threshold would
        // trigger early.
        let translation = recognizer.translation(in: view.window).x
        switch recognizer.state {
        case .began:
            // Re-grabbing mid spring-back: stop that
            // animation so the transform follows the
            // finger from where it is.
            view.layer.removeAllAnimations()
            onEdgeDragBegan?()
            applyEdgeDragTransform(translation)
            onEdgeDragChanged?(translation, view.bounds.width,
                               edgeDragShrinkState(max(translation, 0)).progress)
        case .changed:
            // The panel follows the finger by UIKit
            // transform alone. Publishing the offset
            // to SwiftUI per frame re-rendered the
            // whole Settings list and the desktop
            // behind it on every move — the swipe's
            // stutter. The model only remembers the
            // travel for the release decision.
            applyEdgeDragTransform(translation)
            onEdgeDragChanged?(translation, view.bounds.width,
                               edgeDragShrinkState(max(translation, 0)).progress)
        case .ended:
            let shrink = edgeDragShrinkState(max(translation, 0))
            let closing = onEdgeDragEnded?(translation,
                                           recognizer.velocity(in: view.window).x,
                                           view.bounds.width,
                                           shrink.progress,
                                           shrink.dragOffset) ?? false
            if closing {
                // The model took the travel into its
                // dragOffset in this same turn; clear
                // the transform before the next render
                // so the shrink starts exactly where
                // the finger left the panel, with the
                // morph's own rounded mask back in
                // charge of the corners.
                clearEdgeDragTransform()
            } else {
                springBackEdgeDragTransform()
            }
        case .cancelled, .failed:
            onEdgeDragCancelled?()
            springBackEdgeDragTransform()
        default:
            break
        }
    }

    @objc private func handleDownPan(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: view.window).y
        switch recognizer.state {
        case .began:
            view.layer.removeAllAnimations()
            holdSettingsScroll()
            onDownDragBegan?()
            applyDownDragTransform(translation)
            onDownDragChanged?(max(translation, 0),
                               downDragShrinkState(max(translation, 0)).progress)
        case .changed:
            applyDownDragTransform(translation)
            onDownDragChanged?(max(translation, 0),
                               downDragShrinkState(max(translation, 0)).progress)
        case .ended:
            let shrink = downDragShrinkState(max(translation, 0))
            let closing = onDownDragEnded?(
                shrink.progress, shrink.dragOffsetY,
                recognizer.velocity(in: view.window).y,
                view.bounds.height) ?? false
            releaseSettingsScroll()
            if closing {
                // Same-frame handover: the model took
                // progress and dragOffsetY, the
                // transform goes now, and the morph's
                // spring is the only motion left.
                clearEdgeDragTransform()
            } else {
                springBackEdgeDragTransform()
            }
        case .cancelled, .failed:
            onDownDragCancelled?()
            releaseSettingsScroll()
            springBackEdgeDragTransform()
        default:
            break
        }
    }

    /// The swipe-down shrink, the edge swipe's
    /// mirror: scale from the downward travel, the
    /// morph progress that scale means, and the
    /// dragOffsetY that puts the morph's centre
    /// where the transform left it.
    private func downDragShrinkState(_ travel: CGFloat)
        -> (progress: Double, scale: CGFloat, dragOffsetY: CGFloat) {
        let width = view.bounds.width
        let height = view.bounds.height
        guard width > 0, height > 0 else { return (1, 1, 0) }
        let icon = settingsIconFrame
            ?? CGRect(x: width / 2 - 32, y: height - 140, width: 64, height: 64)
        let scale = 1 - 0.38 * min(travel / height, 1)
        let progress = Double(min(max((scale * width - icon.width)
                                      / max(width - icon.width, 1), 0), 1))
        let beta = min(max(1 - (icon.midY - 32) * 0.55 / height, 0.35), 1)
        return (progress, scale, beta * travel)
    }

    private func applyDownDragTransform(_ translation: CGFloat) {
        let travel = max(translation, 0)
        let width = view.bounds.width
        let height = view.bounds.height
        guard width > 0, height > 0 else { return }
        let icon = settingsIconFrame
            ?? CGRect(x: width / 2 - 32, y: height - 140, width: 64, height: 64)
        let shrink = downDragShrinkState(travel)
        let progress = CGFloat(shrink.progress)
        let beta = min(max(1 - (icon.midY - 32) * 0.55 / height, 0.35), 1)
        // The shrink aims at the sunk icon, as the
        // morph's own rect does: the desktop layer
        // is scaled by the same sink at this
        // progress, so the target centre is carried
        // toward the screen centre by it — else the
        // handover at release would jump sideways
        // onto the morph's sunk centre.
        let sink = 1 - 0.10 * min(max(progress, 0), 1)
        let targetX = width / 2 + (icon.midX - width / 2) * sink
        let targetY = height / 2 + (icon.midY - height / 2) * sink
        let shiftX = (targetX - width / 2) * (1 - progress)
        let shiftY = (targetY - height / 2) * (1 - progress)
            + travel * progress * beta
        view.transform = CGAffineTransform(a: shrink.scale, b: 0, c: 0,
                                           d: shrink.scale,
                                           tx: shiftX, ty: shiftY)
        let flattenT = min(max((shrink.progress - 0.70) / 0.30, 0), 1)
        let flatten = flattenT * flattenT * (3 - 2 * flattenT)
        let panelWidth = icon.width + (width - icon.width) * progress
        let morphRadius = max(
            min(panelWidth * LCHomeDesign.iconCornerFraction, 50)
                * CGFloat(1 - flatten),
            min(shrink.dragOffsetY / 3, 28))
        view.layer.cornerRadius = morphRadius / shrink.scale
        view.layer.cornerCurve = .continuous
        view.layer.masksToBounds = travel > 0
    }

    /// The Settings list under the panel, found the
    /// way the navigation controller is.
    private func settingsScrollView() -> UIScrollView? {
        var queue: [UIView] = [view]
        while !queue.isEmpty {
            let current = queue.removeFirst()
            if let scroll = current as? UIScrollView {
                return scroll
            }
            queue.append(contentsOf: current.subviews)
        }
        return nil
    }

    private func holdSettingsScroll() {
        guard let scroll = settingsScrollView() else { return }
        heldScrollView = scroll
        scroll.isScrollEnabled = false
        // Whatever the list scrolled in the beat
        // before this pan won goes back: the swipe
        // starts from the list as it stood.
        let top = -scroll.adjustedContentInset.top
        if scroll.contentOffset.y < top + 1 {
            scroll.contentOffset.y = top
        }
    }

    private func releaseSettingsScroll() {
        heldScrollView?.isScrollEnabled = true
        heldScrollView = nil
    }

    /// The swipe's shrink, as values the morph can
    /// take over: how far the panel has shrunk
    /// toward its icon (progress 1 = full screen),
    /// the uniform scale that shows, and the drag
    /// offset that puts the morph's panel centre
    /// where the transform left it.
    private func edgeDragShrinkState(_ travel: CGFloat)
        -> (progress: Double, scale: CGFloat, dragOffset: CGFloat) {
        let width = view.bounds.width
        let height = view.bounds.height
        guard width > 0, height > 0 else { return (1, 1, 0) }
        let icon = settingsIconFrame
            ?? CGRect(x: width / 2 - 32, y: height - 140, width: 64, height: 64)
        // The panel shrinks as the finger travels:
        // at the 110pt release threshold on a phone
        // it is at about 0.90 scale, its top edge
        // some 90pt down — the zContainer zoom
        // return's feel, without publishing a single
        // SwiftUI update per frame.
        let scale = 1 - 0.38 * min(travel / width, 1)
        let progress = Double(min(max((scale * width - icon.width)
                                      / max(width - icon.width, 1), 0), 1))
        // The transform's centre shift (see
        // applyEdgeDragTransform), expressed as the
        // morph's drag offset so the handover at
        // release lands the panel in the same place.
        // The morph centre formula makes the
        // handover drag offset exactly beta * travel
        // (see applyEdgeDragTransform); beta adapts
        // to where the icon stands so the panel's
        // leading edge tracks the finger about 1:1
        // wherever Settings sits.
        let beta = min(max(1 - (icon.midX - 32) * 0.55 / width, 0.35), 1)
        return (progress, scale, beta * travel)
    }

    /// Shrinks the whole host toward the Settings
    /// icon under the finger — top edge coming
    /// down, centre gathering toward the icon, a
    /// little of the finger's rightward travel kept
    /// — by UIKit transform alone. Publishing the
    /// offset to SwiftUI per frame re-rendered the
    /// whole Settings list and the desktop behind
    /// it on every move, which is what made the
    /// swipe stutter; the plain sideways slide that
    /// replaced it tracked smoothly but read as a
    /// page sliding off, not the panel shrinking
    /// back into its icon as in zContainer. The
    /// host is clear and full-screen, so shrinking
    /// it reveals the desktop around the panel
    /// exactly as the morph's own shrink does.
    private func applyEdgeDragTransform(_ translation: CGFloat) {
        let travel = max(translation, 0)
        let width = view.bounds.width
        let height = view.bounds.height
        guard width > 0, height > 0 else { return }
        let icon = settingsIconFrame
            ?? CGRect(x: width / 2 - 32, y: height - 140, width: 64, height: 64)
        let shrink = edgeDragShrinkState(travel)
        let progress = CGFloat(shrink.progress)
        let beta = min(max(1 - (icon.midX - 32) * 0.55 / width, 0.35), 1)
        // Aim at the sunk icon, as in the swipe
        // down above and the morph itself.
        let sink = 1 - 0.10 * min(max(progress, 0), 1)
        let targetX = width / 2 + (icon.midX - width / 2) * sink
        let targetY = height / 2 + (icon.midY - height / 2) * sink
        let shiftX = (targetX - width / 2) * (1 - progress)
            + travel * progress * beta
        let shiftY = (targetY - height / 2) * (1 - progress)
        view.transform = CGAffineTransform(a: shrink.scale, b: 0, c: 0,
                                           d: shrink.scale,
                                           tx: shiftX, ty: shiftY)
        // The morph's own radius at this progress,
        // divided by the scale so the visible radius
        // matches what the shrink takes over with.
        let flattenT = min(max((shrink.progress - 0.70) / 0.30, 0), 1)
        let flatten = flattenT * flattenT * (3 - 2 * flattenT)
        let panelWidth = icon.width + (width - icon.width) * progress
        let morphRadius = max(
            min(panelWidth * LCHomeDesign.iconCornerFraction, 50)
                * CGFloat(1 - flatten),
            min(shrink.dragOffset / 3, 28))
        view.layer.cornerRadius = morphRadius / shrink.scale
        view.layer.cornerCurve = .continuous
        view.layer.masksToBounds = travel > 0
    }

    private func clearEdgeDragTransform() {
        view.transform = .identity
        view.layer.cornerRadius = 0
        view.layer.masksToBounds = false
    }

    /// Let go short of the threshold: the panel
    /// springs back to full screen, corners
    /// flattening as it lands, in step with the icon
    /// layer's return (the model animates that).
    private func springBackEdgeDragTransform() {
        UIView.animate(withDuration: 0.34, delay: 0,
                       usingSpringWithDamping: 0.86,
                       initialSpringVelocity: 0,
                       options: [.beginFromCurrentState, .allowUserInteraction],
                       animations: {
                           self.clearEdgeDragTransform()
                       })
    }

    func gestureRecognizerShouldBegin(
        _ gestureRecognizer: UIGestureRecognizer) -> Bool {
        // Something presented over Settings (a sheet
        // or alert) owns the screen; and a pushed
        // Settings page keeps the edge for the
        // navigation pop back to the root.
        guard !hasPresentedViewController else { return false }
        if let navigation = settingsNavigationController(),
           navigation.viewControllers.count > 1 {
            return false
        }
        if gestureRecognizer is UIScreenEdgePanGestureRecognizer {
            return onEdgeDragShouldBegin?() ?? false
        }
        // The swipe down: settled open, clearly
        // downward, and either starting in the top
        // band or with the list already at its top —
        // anywhere else the finger is scrolling
        // Settings and the list keeps it.
        guard onDownDragShouldBegin?() ?? false,
              let pan = gestureRecognizer as? UIPanGestureRecognizer else {
            return false
        }
        let velocity = pan.velocity(in: view)
        guard velocity.y > 0, velocity.y > abs(velocity.x) * 1.4 else {
            return false
        }
        if pan.location(in: view).y < 150 {
            return true
        }
        if let scroll = settingsScrollView() {
            return scroll.contentOffset.y
                <= -scroll.adjustedContentInset.top + 1
        }
        return false
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        // The swipe down and the list's own pan may
        // both track until shouldBegin has sorted
        // them; once the swipe owns the finger the
        // list is held (holdSettingsScroll). Nothing
        // else recognises alongside either swipe.
        !(gestureRecognizer is UIScreenEdgePanGestureRecognizer)
            && other.view is UIScrollView
    }

    /// Settings' own navigation controller, found
    /// under the hosting controller. If it cannot
    /// be found the swipe is allowed as if on the
    /// root page — the close button and the pop
    /// gesture's own behaviour are unaffected
    /// either way, but a pushed page would then
    /// swipe all the way to the desktop.
    private func settingsNavigationController() -> UINavigationController? {
        var queue = children
        while !queue.isEmpty {
            let controller = queue.removeFirst()
            if let navigation = controller as? UINavigationController {
                return navigation
            }
            queue.append(contentsOf: controller.children)
        }
        return nil
    }

    /// Whether anything is presented over Settings,
    /// by this host or by a child of it (a sheet
    /// SwiftUI presents from inside the settings
    /// content reports on the child, not here, so
    /// checking only this controller's
    /// presentedViewController missed it and the
    /// edge swipe could start over a sheet).
    private var hasPresentedViewController: Bool {
        var queue: [UIViewController] = [self]
        while !queue.isEmpty {
            let controller = queue.removeFirst()
            if controller.presentedViewController != nil {
                return true
            }
            queue.append(contentsOf: controller.children)
        }
        return false
    }

    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        if bypassesRequest {
            super.dismiss(animated: flag, completion: completion)
        } else {
            onDismissRequest?()
            completion?()
        }
    }

    func dismissBypassingRequest(animated: Bool, completion: @escaping () -> Void) {
        bypassesRequest = true
        // Dismissing a controller that itself
        // presents something only dismisses that
        // something, leaving this clear host on
        // screen over the desktop swallowing every
        // touch — the freeze after swiping inside a
        // sheet. Clear anything presented over
        // Settings first, then dismiss the host
        // through its presenter.
        if presentedViewController != nil {
            dismiss(animated: false) { [weak self] in
                guard let self else {
                    completion()
                    return
                }
                self.dismissBypassingRequest(animated: animated,
                                             completion: completion)
            }
            return
        }
        if let presentingViewController {
            presentingViewController.dismiss(animated: animated,
                                             completion: completion)
        } else {
            dismiss(animated: animated, completion: completion)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Dismissed around the intercept somehow (the
        // presenting controller dismissed directly):
        // still run the close bookkeeping so the
        // binding and the backdrop do not stick open.
        if isBeingDismissed, !bypassesRequest {
            onDismissRequest?()
        }
    }
}

/// The morph itself: Settings at full size, scaled
/// uniformly and clipped by a rounded rect that
/// grows from the icon's frame to the screen. The
/// gear artwork covers the panel at the icon and
/// fades as it grows, and Settings fades in over
/// its grouped background, so the icon reads as
/// becoming the screen rather than a window
/// sliding over it.
private struct LCSettingsZoomContent<SettingsContent: View>: View {
    @ObservedObject var model: LCSettingsZoomModel
    @ViewBuilder let settingsContent: () -> SettingsContent

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let safe = geo.safeAreaInsets
            let origin = geo.frame(in: .global).origin
            let rawIcon = model.iconFrame.map {
                CGRect(x: $0.minX - origin.x, y: $0.minY - origin.y,
                       width: $0.width, height: $0.height)
            } ?? CGRect(x: size.width / 2 - 32, y: size.height - 140, width: 64, height: 64)
            // Progress is NOT clamped for geometry:
            // the close spring overshoots below 0 and
            // the open spring a touch above 1, and
            // the panel follows it through. Only
            // opacities (and the caller's backdrop)
            // clamp, below.
            let p: Double = model.progress
            // The desktop icon layer sinks toward the
            // screen centre as Settings opens (the
            // caller scales it by backdropProgress):
            // the icon the morph grows from and lands
            // back in is that sunk icon, not the one
            // at rest, so its rect is carried through
            // the same sink — centre and size alike —
            // and everything below (panel, gear,
            // scale) reads the transformed rect. At
            // rest (p <= 0, overshoot included) the
            // sink is 1 and the rect is the icon's own.
            let sink: CGFloat = 1 - 0.10 * min(max(p, 0), 1)
            let icon = CGRect(
                x: size.width / 2 + (rawIcon.midX - size.width / 2) * sink
                    - rawIcon.width * sink / 2,
                y: size.height / 2 + (rawIcon.midY - size.height / 2) * sink
                    - rawIcon.height * sink / 2,
                width: rawIcon.width * sink,
                height: rawIcon.height * sink)
            let width: CGFloat = icon.width + (size.width - icon.width) * p
            let height: CGFloat = icon.height + (size.height - icon.height) * p
            // A left-edge swipe pulls the open panel
            // right under the finger. The offset is
            // weighted by progress, so as the shrink
            // back into the icon runs it melts to
            // nothing and the panel lands in the icon
            // instead of beside it.
            let drag: CGFloat = p > 0 ? max(model.dragOffset, 0) * p : 0
            let dragY: CGFloat = p > 0 ? max(model.dragOffsetY, 0) * p : 0
            let dragFraction: Double = size.width > 0
                ? min(max(Double(drag / size.width), 0), 1) : 0
            // Below 0 the centre stays pinned to the
            // icon's: the overshoot swells the gear
            // where it stands instead of sliding the
            // panel past its home.
            let center = p < 0
                ? CGPoint(x: icon.midX, y: icon.midY)
                : CGPoint(
                    x: icon.midX + (size.width / 2 - icon.midX) * p + drag,
                    y: icon.midY + (size.height / 2 - icon.midY) * p + dragY)
            // The icon's radius at the icon, rounder
            // as the panel grows, flattening only in
            // the last stretch so the open screen
            // fills the display edge to edge. An edge
            // swipe rounds the corners again as the
            // panel lifts off the desktop, so the
            // revealed edge is not a square slab.
            let flatten: Double = smoothstep(from: 0.70, to: 1, p)
            let morphRadius: CGFloat = min(width * LCHomeDesign.iconCornerFraction, 50) * (1 - flatten)
            let radius: CGFloat = max(morphRadius, min(max(drag, dragY) / 3, 28))
            let scale: CGFloat = icon.width / size.width + (1 - icon.width / size.width) * p
            // The panel plate's fade (gone at the
            // icon, only the gear standing) and the
            // gear's size through the overshoot.
            let panelOpacity: Double = min(max((p - 0.02) / 0.08, 0), 1)
            // The gear never grows past a modest swell of
            // the icon and is gone early in the morph:
            // panel-sized at panel width it stood as a
            // translucent second image over the settings
            // content (the double image on device).
            let gearSize: CGFloat = p < 0
                ? icon.width * (1 + min(abs(p) * 7.0, 0.18))
                : min(width, icon.width * 1.5)

            ZStack {
                // The panel's shadow, on a plate the
                // mask's own shape: a shadow on the
                // masked content would be clipped by
                // the mask that makes the corners.
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color(UIColor.systemGroupedBackground))
                    .frame(width: width, height: height)
                    .position(center)
                    // At the icon (p <= 0.02) the panel
                    // is gone and only the gear stands,
                    // as zc's close ends on the plain
                    // icon; it fades in just past there.
                    .opacity(panelOpacity)
                    // The shadow deepens as an edge
                    // swipe lifts the panel off the
                    // desktop, not only mid-morph.
                    .shadow(color: .black.opacity(
                                min(max(0.3 * (1 - p) + 0.05 + 0.2 * dragFraction, 0), 1)),
                            radius: max(24 * (1 - p) + 4 + 16 * dragFraction, 0),
                            y: 8 * (1 - p))

                ZStack {
                    Color(UIColor.systemGroupedBackground)

                    settingsContent()
                        .padding(.top, safe.top)
                        .padding(.bottom, safe.bottom)
                        // Zero while the gear still
                        // stands (p <= 0.18): the content
                        // fades in only as the gear
                        // finishes fading out, so the two
                        // never double-image.
                        .opacity(min(max((p - 0.18) / 0.30, 0), 1))
                        .allowsHitTesting(p > 0.9)

                }
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale)
                .position(center)
                .mask {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .frame(width: width, height: height)
                        .position(center)
                }

                // Outside the scaled content, sized to
                // the panel itself: at the icon it is
                // the icon, and it fades as the panel
                // outgrows it.
                // The gear: panel-sized while it grows
                // out of the icon, and in the close
                // spring's overshoot (p < 0) a normal
                // icon swollen by up to 12% around the
                // pinned centre, settling back to 1 —
                // the whole rebound, in the one spring.
                LCHomeSettingsArtwork(size: gearSize,
                                      isDark: model.isDarkIcon)
                    .position(center)
                    .opacity(min(max(1 - p / 0.18, 0), 1))
                    .allowsHitTesting(false)
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
    }

    private func smoothstep(from: Double, to: Double, _ value: Double) -> Double {
        let t = min(max((value - from) / (to - from), 0), 1)
        return t * t * (3 - 2 * t)
    }
}

// MARK: - Widgets (clock / calendar faces, resize arc)

/// A folder or widget being resized by its corner
/// arc in edit mode, old zc's HomeWidgetResize
/// generalised over levels (folder 1/2, widget
/// 2/3/4): its top-left corner stays put while the
/// other corner follows the finger, kept within the
/// shape the levels' corner points make (the convex
/// hull, or a band 10pt either side for two levels)
/// and pulled at most 20pt past it. Once the finger
/// has moved 20pt, the tile heads for the level
/// whose corner is nearest; past halfway along, the
/// neighbours make room for that level (the room
/// level), at 95% the tile takes it and heads on
/// from its corner — so one drag can cross levels
/// and reverse. Progress between levels maps the
/// 0.03...0.95 stretch. Let go, it settles at the
/// room level and only then is that level written;
/// cancelling writes nothing.
struct LCHomeTileResize: Equatable {
    let itemID: String
    /// The level when the arc was picked up.
    let originalLevel: Int
    /// The tile's top-left corner on the page, fixed
    /// for the whole drag.
    let origin: CGPoint
    /// The levels it can take, smallest first, and
    /// their tile sizes.
    let levels: [Int]
    let frameSizes: [Int: CGSize]
    let cornerRadius: Double
    /// Where the corner may go.
    let path: [CGPoint]

    /// Progress is measured from here: the picked-up
    /// level's corner, then each arrived level's.
    var anchor: CGPoint
    /// Corner minus first touch: the finger may land
    /// anywhere in the arc's hit square, and the
    /// corner follows it one to one from where it
    /// stands instead of jumping to the fingertip.
    let grabOffset: CGPoint
    var isHeadingForLevel = false
    /// The level whose content shows in front.
    var fromLevel: Int
    /// The level it heads for, behind, or nil.
    var toLevel: Int?
    var progress = 0.0
    /// The live tile frame on the page.
    var frame: CGRect
    /// The level the neighbours make room for.
    var roomLevel: Int
    var isSettling = false

    init?(itemID: String, level: Int, levels: [Int],
          frameSizes: [Int: CGSize], frame: CGRect,
          start: CGPoint, cornerRadius: Double) {
        let sorted = levels.sorted()
        guard sorted.count > 1, sorted.contains(level) else { return nil }
        self.itemID = itemID
        originalLevel = level
        origin = frame.origin
        self.levels = sorted
        self.frameSizes = frameSizes
        self.cornerRadius = cornerRadius
        self.frame = frame
        let corner = Self.cornerPoint(
            of: frameSizes[level] ?? .zero,
            at: frame.origin, cornerRadius: cornerRadius)
        anchor = corner
        grabOffset = CGPoint(x: corner.x - start.x,
                             y: corner.y - start.y)
        fromLevel = level
        roomLevel = level
        path = Self.path(around: sorted.map {
            Self.cornerPoint(of: frameSizes[$0] ?? .zero,
                             at: frame.origin, cornerRadius: cornerRadius)
        })
    }

    func cornerPoint(of level: Int) -> CGPoint {
        Self.cornerPoint(of: frameSizes[level] ?? .zero,
                         at: origin, cornerRadius: cornerRadius)
    }

    private static func cornerPoint(of frameSize: CGSize, at origin: CGPoint,
                                    cornerRadius: Double) -> CGPoint {
        let reach = cornerRadius * (1 - 0.5.squareRoot())
        return CGPoint(x: origin.x + frameSize.width - reach,
                       y: origin.y + frameSize.height - reach)
    }

    mutating func follow(_ finger: CGPoint) {
        let corner = CGPoint(x: finger.x + grabOffset.x,
                             y: finger.y + grabOffset.y)
        frame = frame(following: corner)
        if !isHeadingForLevel,
           Self.distance(corner, anchor) >= LCHomeDesign.resizeStretchDistance {
            isHeadingForLevel = true
        }
        if isHeadingForLevel {
            headForLevel(corner)
        }
    }

    /// Let go: settle into `frame` at the room level,
    /// content coming into focus there.
    mutating func settle(into frame: CGRect) {
        self.frame = frame
        progress = roomLevel == toLevel ? 1 : 0
        isSettling = true
    }

    private func frame(following finger: CGPoint) -> CGRect {
        var corner = finger
        if !Self.contains(path, finger) {
            let nearest = Self.nearestPoint(on: path, to: finger)
            let distance = Self.distance(finger, nearest)
            if distance > 0 {
                let limit = LCHomeDesign.resizeOvershootLimit
                let pull = limit * (1 - 1 / (0.55 * distance / limit + 1))
                corner = CGPoint(
                    x: nearest.x + (finger.x - nearest.x) * pull / distance,
                    y: nearest.y + (finger.y - nearest.y) * pull / distance)
            } else {
                corner = nearest
            }
        }
        let local = CGPoint(x: corner.x - origin.x, y: corner.y - origin.y)
        let reach = CGSize(width: max(1, local.x + 1) - min(0, local.x),
                           height: max(1, local.y + 1) - min(0, local.y))
        var shown = reach
        if levels.count >= 3, let smallest = frameSizes[levels[0]],
           smallest.width >= reach.width, smallest.height >= reach.height {
            shown.height = smallest.width / smallest.height * reach.width
        }
        return CGRect(x: origin.x + (reach.width - shown.width) / 2,
                      y: origin.y + (reach.height - shown.height) / 2,
                      width: shown.width, height: shown.height)
    }

    private mutating func headForLevel(_ finger: CGPoint) {
        let near = Self.contains(path, finger)
            ? finger : Self.nearestPoint(on: path, to: finger)
        var best: (level: Int, distance: Double)?
        for candidate in levels where candidate != fromLevel {
            let distance = Self.distance(near, cornerPoint(of: candidate))
            if best == nil || distance < best!.distance {
                best = (candidate, distance)
            }
        }
        guard let best else {
            toLevel = nil
            progress = 0
            return
        }
        let target = cornerPoint(of: best.level)
        let toward = CGPoint(x: target.x - anchor.x, y: target.y - anchor.y)
        let length = toward.x * toward.x + toward.y * toward.y
        let along = length > 0
            ? min(max(((near.x - anchor.x) * toward.x
                       + (near.y - anchor.y) * toward.y) / length, 0), 1)
            : 1
        toLevel = best.level
        roomLevel = along > 0.5 ? best.level : fromLevel
        if along >= LCHomeDesign.resizeArrival {
            // Arrived: this level is the new from, and
            // the drag heads on (or back) from its
            // corner without letting go.
            fromLevel = best.level
            toLevel = nil
            progress = 0
            anchor = target
        } else if along < LCHomeDesign.resizeDeparture {
            toLevel = nil
            progress = 0
        } else {
            progress = min(max(
                (along - LCHomeDesign.resizeDeparture)
                    / (LCHomeDesign.resizeArrival
                       - LCHomeDesign.resizeDeparture), 0), 1)
        }
    }

    // MARK: Geometry (old zc's, unchanged)

    private static func path(around points: [CGPoint]) -> [CGPoint] {
        if points.count >= 3 {
            return convexHull(points)
        }
        guard points.count == 2 else { return points }
        let (start, end) = (points[0], points[1])
        let dx = end.x - start.x
        let dy = end.y - start.y
        let half = LCHomeDesign.resizeBandHalfWidth
        let offset: CGPoint
        if dx == 0 {
            offset = CGPoint(x: half, y: 0)
        } else if dy == 0 {
            offset = CGPoint(x: 0, y: half)
        } else {
            let angle = atan(dy / dx)
            offset = CGPoint(x: half * cos(angle), y: half * sin(angle))
        }
        return [
            CGPoint(x: start.x + offset.x, y: start.y - offset.y),
            CGPoint(x: end.x + offset.x, y: end.y - offset.y),
            CGPoint(x: end.x - offset.x, y: end.y + offset.y),
            CGPoint(x: start.x - offset.x, y: start.y + offset.y),
        ]
    }

    private static func convexHull(_ points: [CGPoint]) -> [CGPoint] {
        let sorted = points.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
        func cross(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Double {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }
        var lower: [CGPoint] = []
        for point in sorted {
            while lower.count >= 2,
                  cross(lower[lower.count - 2], lower[lower.count - 1], point) <= 0 {
                lower.removeLast()
            }
            lower.append(point)
        }
        var upper: [CGPoint] = []
        for point in sorted.reversed() {
            while upper.count >= 2,
                  cross(upper[upper.count - 2], upper[upper.count - 1], point) <= 0 {
                upper.removeLast()
            }
            upper.append(point)
        }
        return Array(lower.dropLast() + upper.dropLast())
    }

    private static func contains(_ polygon: [CGPoint], _ point: CGPoint) -> Bool {
        guard polygon.count >= 3 else { return false }
        var inside = false
        var previous = polygon[polygon.count - 1]
        for current in polygon {
            if (current.y > point.y) != (previous.y > point.y),
               point.x < (previous.x - current.x)
                   * (point.y - current.y) / (previous.y - current.y)
                   + current.x {
                inside.toggle()
            }
            previous = current
        }
        return inside
    }

    private static func nearestPoint(on polygon: [CGPoint],
                                     to point: CGPoint) -> CGPoint {
        guard var previous = polygon.last else { return point }
        var best = previous
        var bestDistance = Double.infinity
        for current in polygon {
            let dx = current.x - previous.x
            let dy = current.y - previous.y
            let length = dx * dx + dy * dy
            let along = length > 0
                ? min(max(((point.x - previous.x) * dx
                           + (point.y - previous.y) * dy) / length, 0), 1)
                : 0
            let candidate = CGPoint(x: previous.x + along * dx,
                                    y: previous.y + along * dy)
            let distance = distance(point, candidate)
            if distance < bestDistance {
                best = candidate
                bestDistance = distance
            }
            previous = current
        }
        return best
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
        hypot(a.x - b.x, a.y - b.y)
    }
}

/// Edit mode's corner resize grabber: a quarter
/// circle of clear Liquid Glass hugging the tile's
/// bottom-right corner — radius 18, line 13, round
/// ends, its middle line 1pt inside the tile's
/// edges so the arc's centre sits 19pt from each
/// edge (old zc's HomeWidgetResizeHandle). No solid
/// white fill, no dark outline. The glass lives in
/// a hosting view of its own so it tilts as one
/// with the tile as it jiggles, instead of SwiftUI
/// drawing the upright box around a tilted shape.
/// A finger on it swells it to 1.1; dragging pulls
/// the corner; a plain tap does nothing.
struct LCHomeResizeArc: View {
    /// The tile's shown size and corner radius: the
    /// arc stands at its bottom-right corner.
    let tileSize: CGSize
    let cornerRadius: CGFloat
    let onChange: (_ finger: CGPoint, _ start: CGPoint) -> Void
    let onEnd: () -> Void
    let onCancel: () -> Void
    /// The arc was touched at all, moved or not: a
    /// plain tap on it must do nothing, including
    /// not opening the folder under it.
    var onTouch: () -> Void = {}

    @GestureState private var isTouched = false
    @State private var didEnd = false
    @Environment(\.colorScheme) private var colorScheme

    /// The handle view's side: the corner's square
    /// grown by half the line width each side, but
    /// never smaller than the arc's own extent —
    /// on a small folder (corner radius under the
    /// arc's 19pt stand-off) the stroked round ends
    /// reached past the view and were cut flat.
    private var side: CGFloat {
        max(cornerRadius, arcRadius + 1)
            + LCHomeDesign.resizeHandleLineWidth
    }
    private var arcRadius: CGFloat {
        LCHomeDesign.resizeHandleArcRadius
    }

    var body: some View {
        // The glass host has interaction disabled (it
        // is pure artwork in its own controller), so
        // the touch layer is a transparent SwiftUI
        // square over it: a gesture hung on the
        // representable itself never received the
        // touch on device, and the drag fell through
        // to the cell's move drag.
        ZStack {
            LCHomeResizeArcHost(isHighlighted: isTouched,
                                isDark: colorScheme == .dark,
                                arcRadius: arcRadius)
                .allowsHitTesting(false)
            Color.clear
                .contentShape(Rectangle().inset(
                    by: LCHomeDesign.resizeHandleLineWidth / 2
                        - LCHomeDesign.resizeHandleHitOutset))
        }
            .frame(width: side, height: side)
            .scaleEffect(isTouched
                         ? LCHomeDesign.resizeHandlePressedScale : 1)
            .animation(isTouched
                       ? .spring(response: 0.2, dampingFraction: 1)
                       : .spring(response: 0.7, dampingFraction: 0.5),
                       value: isTouched)
            // Simultaneous, not high priority: the
            // cell ancestor carries its own high
            // priority move drag, and nested high
            // priority let the ancestor win. The move
            // drag itself refuses touches that start
            // in this square, so the arc owns them.
            .simultaneousGesture(drag)
            // Placed so the arc's centre stands 19pt
            // from each tile edge, hugging the corner
            // itself (old zc), whatever the tile's
            // corner radius: tying it to the corner
            // centre pulled the arc inside large
            // tiles, whose radius outgrows 19pt.
            .position(x: tileSize.width
                      + LCHomeDesign.resizeHandleLineWidth / 2
                      - side / 2,
                      y: tileSize.height
                      + LCHomeDesign.resizeHandleLineWidth / 2
                      - side / 2)
            .frame(width: tileSize.width, height: tileSize.height,
                   alignment: .topLeading)
            .background(cancelWatch)
            .accessibilityHidden(true)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0,
                        coordinateSpace: .named("LCHomeDesktop"))
            .updating($isTouched) { _, isTouched, _ in
                isTouched = true
            }
            .onChanged { value in
                if didEnd { didEnd = false }
                onTouch()
                // From the first touch, not the first
                // movement: the session stands at once,
                // disabling the move drag and page
                // swipe under this finger, and the tile
                // answers the moment the finger moves.
                onChange(value.location, value.startLocation)
            }
            .onEnded { _ in
                didEnd = true
                onEnd()
            }
    }

    // A cancelled drag never reaches onEnded: the
    // touch state resetting without an end is the
    // cancel, and it writes nothing.
    private var cancelWatch: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onChange(of: isTouched) { touched in
                if !touched, !didEnd {
                    onCancel()
                }
            }
    }
}

/// The arc's outline: a quarter circle of radius
/// 18 around the tile's corner, stroked 11 thick
/// (the hit square is unchanged: it is the corner
/// radius plus the outset, either way)
/// with round ends, its ends 1pt inside the tile's
/// edges. The rect is the handle's view, reaching
/// half the line width past the corner's square.
struct LCHomeResizeArcShape: Shape {
    var radius: CGFloat = LCHomeDesign.resizeHandleArcRadius
    func path(in rect: CGRect) -> Path {
        let edge = LCHomeDesign.resizeHandleLineWidth / 2
        let inset = radius + 1
        var arc = Path()
        arc.addArc(center: CGPoint(x: rect.maxX - edge - inset,
                                   y: rect.maxY - edge - inset),
                   radius: radius,
                   startAngle: .zero,
                   endAngle: .degrees(90),
                   clockwise: false)
        return arc.strokedPath(StrokeStyle(
            lineWidth: LCHomeDesign.resizeHandleLineWidth,
            lineCap: .round))
    }
}

/// The arc's non-glass face, where Liquid Glass
/// does not stand (before iOS 26, or switched
/// off): the silver gradient the handle wore
/// before, highlighted by brightness.
private struct LCHomeResizeArcGlass: View {
    let isHighlighted: Bool
    let isDark: Bool
    var arcRadius: CGFloat = LCHomeDesign.resizeHandleArcRadius

    var body: some View {
        LCHomeResizeArcShape(radius: arcRadius)
            .fill(LinearGradient(
                colors: [Color(white: 0.84), Color(white: 0.5)],
                startPoint: .top, endPoint: .bottom))
            .overlay {
                LCHomeResizeArcShape(radius: arcRadius)
                    .stroke(.white.opacity(0.35), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
            .brightness(isHighlighted ? 0.1 : 0)
            .saturation(isHighlighted && isDark ? 1.6 : 1)
            .environment(\.colorScheme, isDark ? .dark : .light)
    }
}

/// The arc in clear Liquid Glass, drawn in UIKit:
/// a UIVisualEffectView wearing UIGlassEffect
/// (.clear), masked by a CAShapeLayer cut to the
/// arc's own stroked path (LCHomeResizeArcShape's
/// geometry — radius 18, line 11, round ends).
/// SwiftUI's glassEffect in that shape re-rendered
/// and re-cut the glass on every jiggle frame; the
/// UIKit view is cut once per bounds and only its
/// tint answers a touch. Highlight is the effect's
/// tintColor (a white wash, stronger in the dark
/// where the clear glass reads thinner), and the
/// interface style follows the desktop's, as the
/// SwiftUI face's colorScheme did.
private final class LCHomeResizeArcGlassEffectView: UIView {
    private let effectView = UIVisualEffectView(effect: nil)
    private let maskLayer = CAShapeLayer()
    private var lastBounds = CGRect.zero
    var arcRadius: CGFloat = LCHomeDesign.resizeHandleArcRadius {
        didSet {
            if arcRadius != oldValue { lastBounds = .zero; setNeedsLayout() }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        effectView.isUserInteractionEnabled = false
        addSubview(effectView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func apply(isHighlighted: Bool, isDark: Bool) {
        overrideUserInterfaceStyle = isDark ? .dark : .light
        // The clear glass at full strength read as a
        // solid white band over the tile's corner;
        // held at 0.65 it stays a glass arc, rising
        // to 0.85 under the finger with a lighter
        // tint than it first wore.
        effectView.alpha = isHighlighted ? 0.85 : 0.65
        if #available(iOS 26.0, *) {
            let glass = UIGlassEffect(style: .clear)
            glass.tintColor = isHighlighted
                ? UIColor.white.withAlphaComponent(isDark ? 0.18 : 0.12)
                : nil
            effectView.effect = glass
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // The mask is cut once per bounds: layout
        // runs on every jiggle frame, and re-cutting
        // the same path there is the cost this view
        // exists to avoid.
        guard bounds != lastBounds else { return }
        lastBounds = bounds
        effectView.frame = bounds
        maskLayer.frame = bounds
        maskLayer.path = LCHomeResizeArcShape(radius: arcRadius).path(in: bounds).cgPath
        // On this view's layer, not the effect
        // view's: the whole rendered glass, backdrop
        // included, is cut to the arc.
        layer.mask = maskLayer
    }
}

/// The arc's face in its own hosting controller,
/// so the jiggle tilts it as one piece. On iOS 26
/// with Liquid Glass the controller carries the
/// UIKit glass view above; before that, the
/// SwiftUI gradient face. The touch layer and
/// positioning live in LCHomeResizeArc and are
/// untouched by which face stands here. The
/// coordinator remembers what it last applied —
/// highlight, darkness, bounds — and an update
/// that changes none of them does nothing, so the
/// jiggle's per-frame SwiftUI updates never reach
/// the glass.
private struct LCHomeResizeArcHost: UIViewControllerRepresentable {
    let isHighlighted: Bool
    let isDark: Bool
    var arcRadius: CGFloat = LCHomeDesign.resizeHandleArcRadius

    final class Coordinator {
        weak var glassView: LCHomeResizeArcGlassEffectView?
        weak var gradientHost: UIHostingController<LCHomeResizeArcGlass>?
        private var applied: (isHighlighted: Bool, isDark: Bool,
                              bounds: CGRect, arcRadius: CGFloat)?

        func apply(isHighlighted: Bool, isDark: Bool, bounds: CGRect,
                   arcRadius: CGFloat) {
            if let applied,
               applied.isHighlighted == isHighlighted,
               applied.isDark == isDark,
               applied.bounds == bounds,
               applied.arcRadius == arcRadius {
                return
            }
            applied = (isHighlighted, isDark, bounds, arcRadius)
            glassView?.arcRadius = arcRadius
            glassView?.apply(isHighlighted: isHighlighted, isDark: isDark)
            gradientHost?.rootView = LCHomeResizeArcGlass(
                isHighlighted: isHighlighted, isDark: isDark,
                arcRadius: arcRadius)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        controller.view.isUserInteractionEnabled = false
        if #available(iOS 26.0, *), SharedModel.isLiquidGlassEnabled {
            let glassView = LCHomeResizeArcGlassEffectView()
            glassView.translatesAutoresizingMaskIntoConstraints = false
            controller.view.addSubview(glassView)
            NSLayoutConstraint.activate([
                glassView.leadingAnchor.constraint(
                    equalTo: controller.view.leadingAnchor),
                glassView.trailingAnchor.constraint(
                    equalTo: controller.view.trailingAnchor),
                glassView.topAnchor.constraint(
                    equalTo: controller.view.topAnchor),
                glassView.bottomAnchor.constraint(
                    equalTo: controller.view.bottomAnchor),
            ])
            context.coordinator.glassView = glassView
        } else {
            let host = UIHostingController(
                rootView: LCHomeResizeArcGlass(
                    isHighlighted: isHighlighted, isDark: isDark,
                    arcRadius: arcRadius))
            host.view.backgroundColor = .clear
            host.view.isUserInteractionEnabled = false
            if #available(iOS 16.0, *) {
                host.sizingOptions = []
            }
            if #available(iOS 16.4, *) {
                host.safeAreaRegions = []
            }
            controller.addChild(host)
            host.view.translatesAutoresizingMaskIntoConstraints = false
            controller.view.addSubview(host.view)
            NSLayoutConstraint.activate([
                host.view.leadingAnchor.constraint(
                    equalTo: controller.view.leadingAnchor),
                host.view.trailingAnchor.constraint(
                    equalTo: controller.view.trailingAnchor),
                host.view.topAnchor.constraint(
                    equalTo: controller.view.topAnchor),
                host.view.bottomAnchor.constraint(
                    equalTo: controller.view.bottomAnchor),
            ])
            host.didMove(toParent: controller)
            context.coordinator.gradientHost = host
        }
        context.coordinator.apply(isHighlighted: isHighlighted,
                                  isDark: isDark,
                                  bounds: controller.view.bounds,
                                  arcRadius: arcRadius)
        return controller
    }

    func updateUIViewController(
        _ controller: UIViewController,
        context: Context) {
        context.coordinator.apply(isHighlighted: isHighlighted,
                                  isDark: isDark,
                                  bounds: controller.view.bounds,
                                  arcRadius: arcRadius)
    }
}

/// The clock widget's face: black tile, white
/// dial, black hands and the orange second hand,
/// as the reference screenshot stands. Ticks once
/// a second; the second hand steps like iOS's
/// clock icon.
struct LCHomeClockFace: View {
    let size: CGSize

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            content(date: timeline.date)
        }
        .frame(width: size.width, height: size.height)
        .background(Color.black)
        .clipShape(RoundedRectangle(
            cornerRadius: min(size.width, size.height, 180) * 0.17))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func content(date: Date) -> some View {
        if size.width > size.height * 1.4 {
            // Medium: dial left, digital time right.
            HStack(spacing: 0) {
                dial(date: date)
                    .frame(width: size.height, height: size.height)
                digital(date: date)
                    .frame(maxWidth: .infinity)
            }
        } else if size.height > 260 {
            // Large: the dial alone, filling the
            // tile — no digital time or date under
            // it, as the large clock stands.
            dial(date: date)
        } else {
            dial(date: date)
        }
    }

    private func digital(date: Date) -> some View {
        let time = DateFormatter()
        time.dateFormat = "HH:mm"
        let day = DateFormatter()
        day.dateFormat = "M月d日 EEEE"
        return VStack(spacing: 4) {
            Text(time.string(from: date))
                .font(.system(size: min(size.height, 180) * 0.3,
                              weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            Text(day.string(from: date))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color(white: 0.75))
        }
    }

    private func dial(date: Date) -> some View {
        let calendar = Calendar.current
        let second = Double(calendar.component(.second, from: date))
        let minute = Double(calendar.component(.minute, from: date))
            + second / 60
        let hour = Double(calendar.component(.hour, from: date) % 12)
            + minute / 60
        return Canvas { context, canvasSize in
            let side = min(canvasSize.width, canvasSize.height)
            let center = CGPoint(x: canvasSize.width / 2,
                                 y: canvasSize.height / 2)
            let dialRadius = side * 0.44
            context.fill(
                Path(ellipseIn: CGRect(
                    x: center.x - dialRadius, y: center.y - dialRadius,
                    width: dialRadius * 2, height: dialRadius * 2)),
                with: .color(.white))
            // Minute ticks and hour numerals.
            for tick in 0..<60 {
                let angle = Double(tick) / 60 * 2 * .pi
                let outer = dialRadius * 0.97
                let inner = dialRadius * (tick % 5 == 0 ? 0.88 : 0.92)
                var path = Path()
                path.move(to: CGPoint(
                    x: center.x + CGFloat(sin(angle)) * inner,
                    y: center.y - CGFloat(cos(angle)) * inner))
                path.addLine(to: CGPoint(
                    x: center.x + CGFloat(sin(angle)) * outer,
                    y: center.y - CGFloat(cos(angle)) * outer))
                context.stroke(path, with: .color(.black),
                               lineWidth: tick % 5 == 0 ? 1.6 : 0.8)
            }
            if side > 90 {
                for numeral in 1...12 {
                    let angle = Double(numeral) / 12 * 2 * .pi
                    let radius = dialRadius * 0.74
                    let text = Text("\(numeral)")
                        .font(.system(size: side * 0.11, weight: .semibold))
                        .foregroundColor(.black)
                    context.draw(text, at: CGPoint(
                        x: center.x + CGFloat(sin(angle)) * radius,
                        y: center.y - CGFloat(cos(angle)) * radius))
                }
            }
            func hand(fraction: Double, length: CGFloat,
                      width: CGFloat, color: Color) {
                let angle = fraction * 2 * .pi
                var path = Path()
                path.move(to: center)
                path.addLine(to: CGPoint(
                    x: center.x + CGFloat(sin(angle)) * length,
                    y: center.y - CGFloat(cos(angle)) * length))
                context.stroke(path, with: .color(color),
                               style: StrokeStyle(lineWidth: width,
                                                  lineCap: .round))
            }
            hand(fraction: hour / 12, length: dialRadius * 0.52,
                 width: max(side * 0.035, 2.5), color: .black)
            hand(fraction: minute / 60, length: dialRadius * 0.78,
                 width: max(side * 0.028, 2), color: .black)
            hand(fraction: second / 60, length: dialRadius * 0.86,
                 width: max(side * 0.012, 1.2),
                 color: Color(red: 0.98, green: 0.55, blue: 0.1))
            let hub = max(side * 0.035, 3)
            context.fill(
                Path(ellipseIn: CGRect(x: center.x - hub / 2,
                                       y: center.y - hub / 2,
                                       width: hub, height: hub)),
                with: .color(Color(red: 0.98, green: 0.55, blue: 0.1)))
        }
    }
}

/// The calendar widget's face: white tile, red
/// weekday over the day number, as iOS's calendar
/// icon and widget stand. Redraws at midnight via
/// the minute timeline.
struct LCHomeCalendarFace: View {
    let size: CGSize
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            face(date: timeline.date)
        }
        .frame(width: size.width, height: size.height)
        .background(colorScheme == .dark
                    ? Color(red: 0.2, green: 0.2, blue: 0.21)
                    : Color.white)
        .clipShape(RoundedRectangle(
            cornerRadius: min(size.width, size.height, 180) * 0.17))
        .accessibilityHidden(true)
    }

    private var primary: Color {
        colorScheme == .dark ? .white : .black
    }

    @ViewBuilder
    private func face(date: Date) -> some View {
        if size.width > size.height * 1.4 {
            HStack(spacing: 0) {
                dateBlock(date: date, side: size.height)
                    .frame(width: size.width * 0.38)
                LCHomeMonthGrid(date: date, primary: primary)
                    .padding(.vertical, 14)
                    .padding(.trailing, 16)
            }
        } else if size.height > 260 {
            VStack(spacing: 0) {
                dateBlock(date: date, side: 170)
                    .frame(maxWidth: .infinity, alignment: .leading)
                LCHomeMonthGrid(date: date, primary: primary)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
            }
        } else {
            dateBlock(date: date, side: min(size.width, size.height))
        }
    }

    private func dateBlock(date: Date, side: CGFloat) -> some View {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: date)
        let day = calendar.component(.day, from: date)
        let names = ["星期日", "星期一", "星期二", "星期三",
                     "星期四", "星期五", "星期六"]
        // The small tile alone carries the year and
        // month, at its foot where the events line
        // stood; the wider faces show the month over
        // their grid. Nothing stands between the
        // weekday and the day number.
        let isSmall = size.width <= size.height * 1.4
            && size.height <= 260
        return VStack(alignment: .leading, spacing: 2) {
            Text(names[max(min(weekday - 1, 6), 0)])
                .font(.system(size: side * 0.09, weight: .semibold))
                .foregroundStyle(Color(red: 0.9, green: 0.2, blue: 0.2))
            Text("\(day)")
                .font(.system(size: side * 0.34, weight: .light))
                .foregroundStyle(primary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if isSmall {
                Text(String(calendar.component(.year, from: date)) + "年" + String(calendar.component(.month, from: date)) + "月")
                    .font(.system(size: 14))
                    .foregroundStyle(Color(white: 0.55))
            }
        }
        .padding(side * 0.11)
        .frame(maxWidth: .infinity, maxHeight: .infinity,
               alignment: .topLeading)
    }
}

/// The month grid a medium/large calendar widget
/// shows beside/under the date (old zc's fallback
/// when the week ahead is empty): weekday letters,
/// day numbers, today in a red circle.
struct LCHomeMonthGrid: View {
    let date: Date
    let primary: Color

    var body: some View {
        let calendar = Calendar.current
        let month = calendar.component(.month, from: date)
        let today = calendar.component(.day, from: date)
        let first = calendar.date(
            from: calendar.dateComponents([.year, .month], from: date))
            ?? date
        let lead = calendar.component(.weekday, from: first) - 1
        let days = calendar.range(of: .day, in: .month, for: date)?.count ?? 30
        let cells = lead + days
        let rows = (cells + 6) / 7
        let letters = ["日", "一", "二", "三", "四", "五", "六"]
        return VStack(alignment: .leading, spacing: 6) {
            Text("\(month)月")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(red: 0.9, green: 0.2, blue: 0.2))
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { column in
                    Text(letters[column])
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color(white: 0.55))
                        .frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        let day = row * 7 + column - lead + 1
                        Text(day >= 1 && day <= days ? "\(day)" : " ")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(day == today ? Color.white : primary)
                            .frame(maxWidth: .infinity)
                            .background(
                                Circle()
                                    .fill(day == today
                                          ? Color(red: 0.9, green: 0.2, blue: 0.2)
                                          : Color.clear)
                                    .frame(width: 22, height: 22))
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

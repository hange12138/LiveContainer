//
//  LCAppGridView.swift
//  LiveContainerSwiftUI
//
//  The home screen itself (2026-12-12, after
//  zContainer / iOS): icons in a 4-column grid on
//  pages you swipe sideways between, in the order and
//  folders LCHomeLayoutStore keeps. Long-pressing an
//  icon opens its menu — "编辑主屏幕" in there starts
//  the jiggling edit mode, and so does dragging the
//  icon out of its menu or long-pressing empty
//  desktop. In edit mode icons drag to swap
//  places, held over another icon fold into a folder,
//  drag to a screen edge to turn the page (past the
//  last one makes a new page), and drag between the
//  desktop and the Dock. The pages are a plain
//  offset row, not a paging scroll view: the scroll
//  view's pan kept winning over an icon's drag, so
//  dragging an icon sideways flipped the page
//  instead of moving the icon — folders never formed.
//  Hidden apps live on their own page(s) after the
//  last desktop page. All app actions are delegated
//  back to LCAppListView via LCAppGridActions.
//

import Combine
import SwiftUI
import UIKit

struct LCAppGridActions {
    // The rect is the tapped cell icon's frame in window coordinates,
    // for a launch that brings a running window forward. Apps open
    // plainly, with no icon zoom of our own.
    let onLaunch: (LCAppModel, CGRect?) -> Void
    let onLaunchMultitaskToggle: (LCAppModel, CGRect?) -> Void
    /// Long-press menu: launch multitask, but as a small
    /// window regardless of the global "launch multitask
    /// windows maximized" default (Ann 2026-11-27).
    let onLaunchSmallWindow: (LCAppModel, CGRect?) -> Void
    let onOpenSettings: (LCAppModel) -> Void
    let onOpenDataFolder: (LCAppModel) -> Void
    let onCopyLaunchUrl: (LCAppModel) -> Void
    let onSaveIcon: (LCAppModel) async -> Void
    let onCreateAppClip: (LCAppModel) async -> Void
    let onUninstall: (LCAppModel, Bool) async -> Void
    let onError: (String) -> Void
    /// "编辑主屏幕" in an icon's long-press menu. The
    /// caller starts jiggle mode once the menu has
    /// closed, so the preview does not land on icons
    /// already tilting.
    let onEnterEditMode: () -> Void
}

/// One member of a folder, resolved: an app, or
/// Settings standing among the apps. The folder
/// stores member ids (LCHomeFolder.appIDs, Settings
/// under its sentinel); everything that draws or
/// drags a folder reads members, so Settings' mini,
/// quadrant, zoom icon and cell cannot be forgotten
/// in one place while present in another.
enum LCHomeFolderMember: Identifiable {
    case app(LCAppModel)
    case settings

    var id: String {
        switch self {
        case .app(let app):
            return "app:\(app.appInfo.relativeBundlePath ?? "")"
        case .settings:
            return "settings"
        }
    }

    var memberID: String {
        switch self {
        case .app(let app):
            return app.appInfo.relativeBundlePath ?? ""
        case .settings:
            return LCHomeFolder.settingsMemberID
        }
    }

    var app: LCAppModel? {
        if case .app(let app) = self { return app }
        return nil
    }

    var isSettings: Bool {
        if case .settings = self { return true }
        return false
    }
}

/// One resolved layout snapshot (see the grid's
/// makeSnapshot): plain values, built once per body
/// evaluation and read by every cell and judgement
/// until the next one.
struct LCHomeGridSnapshot {
    let items: [LCHomeLayoutItem]
    /// Each item's packed anchor slot (see
    /// lcHomePack), parallel to items, and the
    /// total slots the packing occupies: a 2x2
    /// folder or widget anchors at its block's
    /// top-left and the order flows around it.
    let anchors: [Int]
    let slotCount: Int
    /// Where an installing app's placeholder stands:
    /// the anchor the finished app will pack to when
    /// reconcile appends it — not slotCount, which
    /// can sit past a hole beside a 2x2 block that
    /// the appended 1x1 app actually fills, leaving
    /// the placeholder a page from where the icon
    /// lands.
    let installingAnchor: Int
    let appByID: [String: LCAppModel]
    /// Desktop place by item id.
    let indexByID: [String: Int]
    /// Item by id, desktop and Dock together.
    let itemByID: [String: LCHomeLayoutItem]
}

/// Holds the grid's current snapshot for the
/// closures that capture copies of the grid view
/// (gestures, timers): they read the box, so they
/// always judge against the snapshot the body last
/// rendered. Nothing publishes from here — writing
/// it in the body invalidates nothing.
final class LCHomeGridSnapshotBox: ObservableObject {
    var snapshot: LCHomeGridSnapshot?
}

/// The drag judgement's working state that nothing
/// renders: pending hovers, the timers that turn
/// holds into reflows/merges/page turns, the blocked
/// merge folder, the edge direction. These were
/// @State, so every finger move that touched one —
/// arming or cancelling a timer, noting a pending
/// slot — invalidated the whole grid and re-ran its
/// body mid-drag, which is what made the make-way
/// animation stutter: the neighbours' spring was
/// restarted by body evaluations that had nothing
/// to do with where they stand. Held here, like the
/// snapshot, writing them publishes nothing; only
/// hoverIndex / folderHoverIndex (what the preview
/// actually renders) stay @State.
final class LCHomeDragHoverBox: ObservableObject {
    var pendingHoverIndex: Int?
    var reflowWorkItem: DispatchWorkItem?
    var folderMergeWorkItem: DispatchWorkItem?
    var folderHoverOpenWorkItem: DispatchWorkItem?
    var edgeWorkItem: DispatchWorkItem?
    var edgeDirection = 0
    var folderZoomWorkItem: DispatchWorkItem?
    var folderLeaveWorkItem: DispatchWorkItem?
    var blockedMergeFolderID: String?
    var pendingFolderHoverIndex: Int?
    var folderReflowWorkItem: DispatchWorkItem?
    /// The resize settle's clearing timer, same
    /// reason: it renders nothing.
    var resizeSettleWorkItem: DispatchWorkItem?
    /// When a resize arc was last touched, so the
    /// tap that ends on it opens nothing.
    var arcTouchedAt: Date?
    /// The open folder grid's scroll offset, for the
    /// slot judgement past a screenful: reported by
    /// layout every scroll frame, read only by
    /// judgements, so it publishes nothing.
    var folderScrollOffset: CGFloat = 0
    /// Page swipe axis lock (0 undecided, 1 horizontal,
    /// 2 vertical) + lock travel: renders nothing, so
    /// locking a swipe must not rebuild the grid.
    var pageSwipeAxisRaw = 0
    var pageSwipeLockTravel: CGFloat = 0
    /// Latest finger place awaiting hover judgement
    /// + whether one is already queued this frame.
    var queuedHoverLocation: CGPoint?
    var hoverQueued = false
    /// Last make-way commit, for the commit rate
    /// limit that stops boundary tremor shuffling
    /// neighbours back and forth.
    var lastReflowCommitAt: Date?
    /// Pending page-settle commit: the offset springs
    /// to the target page first, currentPage only
    /// commits once it lands (see pageSwipeGesture).
    var pageSettleWorkItem: DispatchWorkItem?
    var pageSettleTarget: Int?
}

/// The pages row with its swipe offset: the only
/// view that observes the paging model's offset, so
/// a swipe frame moves this row and nothing else
/// re-evaluates. The pages themselves arrive as a
/// built value from the grid's body.
struct LCHomePagesRow<Content: View>: View {
    @ObservedObject var paging: LCHomePagingModel
    let size: CGSize
    let currentPage: Int
    let content: Content

    init(paging: LCHomePagingModel, size: CGSize, currentPage: Int,
         @ViewBuilder content: () -> Content) {
        self.paging = paging
        self.size = size
        self.currentPage = currentPage
        self.content = content()
    }

    var body: some View {
        // Offset first, then frame+clip to the screen:
        // framing first clipped the row to one page in
        // its own coordinates, so the incoming page was
        // cut off mid-swipe.
        content
            .offset(x: paging.offset)
            .frame(width: size.width, height: size.height, alignment: .leading)
            .clipped()
    }
}


/// Page swipe as a UIKit pan on the grid's container,
/// simultaneous with everything and cancelling nothing:
/// the SwiftUI DragGesture it replaces was cancelled
/// whenever a swipe started on an icon (the icon host's
/// context-menu/drag interactions took the touch), so
/// turns only worked from bare wallpaper — pages two
/// and three felt broken. A pan on the ancestor view
/// sees every touch in the subtree and, simultaneous +
/// non-cancelling, leaves taps, long presses and edit
/// drags exactly as they were.
struct LCHomePagePanHost: UIViewRepresentable {
    var isEnabled: Bool
    var onChanged: (CGPoint) -> Void
    var onEnded: (CGPoint, CGPoint) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIView(context: Context) -> UIView {
        let view = LCHomePagePanAnchorView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onMoveToWindow = { [weak coordinator = context.coordinator] in
            coordinator?.attachIfNeeded()
        }
        context.coordinator.host = view
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.attachIfNeeded()
        context.coordinator.pan?.isEnabled = isEnabled
    }
    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        if let pan = coordinator.pan {
            pan.view?.removeGestureRecognizer(pan)
        }
        coordinator.pan = nil
    }
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: LCHomePagePanHost
        weak var host: UIView?
        var pan: UIPanGestureRecognizer?
        init(parent: LCHomePagePanHost) { self.parent = parent }
        func attachIfNeeded() {
            // The host stands in the grid's
            // .background: its superview is the
            // background's own container, NOT an
            // ancestor of the icons, so a pan hung
            // there never saw a touch that landed
            // on the desktop -- swiping died
            // outright. Walk to the root view below
            // the window, which every desktop touch
            // passes through, and filter by place
            // in shouldBegin instead.
            guard let host else { return }
            var container = host
            while let parent = container.superview,
                  !(parent is UIWindow) {
                container = parent
            }
            guard container !== host else { return }
            if let pan, pan.view === container { return }
            if let pan { pan.view?.removeGestureRecognizer(pan) }
            let recognizer = UIPanGestureRecognizer(
                target: self, action: #selector(handle(_:)))
            recognizer.delegate = self
            recognizer.cancelsTouchesInView = false
            recognizer.maximumNumberOfTouches = 1
            recognizer.isEnabled = parent.isEnabled
            container.addGestureRecognizer(recognizer)
            pan = recognizer
        }
        @objc private func handle(_ recognizer: UIPanGestureRecognizer) {
            guard let view = recognizer.view else { return }
            let translation = recognizer.translation(in: view)
            switch recognizer.state {
            case .began, .changed:
                parent.onChanged(translation)
            case .ended, .cancelled, .failed:
                parent.onEnded(translation,
                               recognizer.velocity(in: view))
            default:
                break
            }
        }
        func gestureRecognizerShouldBegin(
            _ recognizer: UIGestureRecognizer) -> Bool {
            // Place, not direction: velocity at
            // begin time is near zero and read as
            // vertical half the time, killing real
            // swipes; the axis lock in
            // pageSwipeChanged already decides
            // horizontal vs vertical from travel.
            // Only refuse touches that start over
            // the Dock/search band at the bottom
            // (the root view also carries those).
            guard let pan = recognizer as? UIPanGestureRecognizer,
                  let view = pan.view else { return true }
            let place = pan.location(in: view)
            return view.bounds.contains(place)
                && place.y < view.bounds.height - 130
        }
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool { true }
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldRequireFailureOf other: UIGestureRecognizer
        ) -> Bool { false }
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool { false }
    }
}

/// Anchor whose move into the window is the moment
/// the page pan can attach to the root view:
/// updateUIView runs before insertion, so attaching
/// only there left the pan unattached for good
/// whenever no later update happened to retry.
final class LCHomePagePanAnchorView: UIView {
    var onMoveToWindow: (() -> Void)?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { onMoveToWindow?() }
    }
}

struct LCAppGridView: View {
    /// Visible apps, in sort order. The desktop order
    /// comes from the layout store; this list only says
    /// which apps exist (and seeds a first layout).
    let apps: [LCAppModel]
    let hiddenApps: [LCAppModel]
    let isHiddenUnlocked: Bool
    let strictHiding: Bool
    let darkModeIcon: Bool
    let actions: LCAppGridActions
    @ObservedObject var layoutStore: LCHomeLayoutStore
    let screenSize: CGSize
    @Binding var currentPage: Int
    var isEditMode: Bool = false
    /// False in the secondary LiveContainer, whose
    /// partial app list must not prune the layout.
    var pruneLayout: Bool = true
    /// Settings is open (or opening/closing): its
    /// icon here hides and leaves its place empty,
    /// as the source icon does in old zc's zoom.
    var isSettingsIconHidden: Bool = false
    // No Settings rebound scale: the panel's close
    // spring overshoots into a briefly swollen gear
    // and settles as the plain icon in the one
    // motion (zc has no second bounce), so the icon
    // here never scales on its own.
    let onUnlockHidden: () -> Void
    /// Edit mode at once: a long press on empty
    /// desktop (the only way in when the desktop is
    /// empty — there is no empty-state button, as on
    /// iOS, where a bare page is just wallpaper).
    let onEnterEditMode: () -> Void
    /// Edit mode from a menu item, once the menu has
    /// closed (see LCAppGridActions.onEnterEditMode).
    let onEnterEditModeAfterMenu: () -> Void
    /// A tap on empty desktop while editing ends
    /// edit mode, as on iOS.
    var onExitEditMode: () -> Void = {}
    /// While an app downloads/installs, its
    /// placeholder icon stands at the slot it will
    /// land in (old zc HomeInstallingIcon): the
    /// progress 0...1, or nil when nothing is
    /// installing. The label reads "Loading…" while
    /// downloading, "Installing…" after.
    var installingProgress: Double? = nil
    var installingIsDownloading: Bool = false
    /// The shared edit-mode drag (desktop and Dock
    /// feed it; this view resolves what it hovers and
    /// where it lands), the way to open Settings,
    /// and reports of paging (so the search pill can
    /// show its dots), of a folder opening (so the
    /// Dock and pill step aside), and of Settings'
    /// icon frame when it stands here instead of in
    /// the Dock (so Settings can zoom out of it).
    @ObservedObject var dragCoordinator: LCHomeDragCoordinator
    /// A swipe's offset and fractional page, written
    /// by the page swipe here and observed only by
    /// the pages row below and the caller's pill
    /// host — deliberately not @ObservedObject here,
    /// or every swipe frame would re-evaluate this
    /// whole grid (and the list above it) again.
    let pagingModel: LCHomePagingModel
    let onOpenSettingsHome: () -> Void
    /// A page swipe starting (its axis locked
    /// horizontal) and ending, so the caller can
    /// hold the pill's dots up for the swipe and
    /// let them go after. Discrete, once each —
    /// the per-frame values go through pagingModel.
    var onPagingChanged: (Bool) -> Void = { _ in }
    var onFolderOpenChanged: (Bool) -> Void = { _ in }
    var onSettingsIconFrame: (CGRect) -> Void = { _ in }

    // Dragging in edit mode: the slot the drag would
    // land in, and the timers that turn a hold over
    // an icon into a folder and a hold at a screen
    // edge into a page turn.
    @State private var hoverIndex: Int?
    /// The judgement's non-rendering state (see
    /// LCHomeDragHoverBox): the pending hover slot
    /// the finger is over but the neighbors have not
    /// made room for yet — room is made only after
    /// the place is hovered a beat (old zc's
    /// reflowDelay), so icons do not dodge sideways
    /// while the finger is still travelling onto the
    /// one it means to fold into — the hold timers,
    /// and the edge direction. Forwarded to the box
    /// so writing them invalidates nothing.
    @StateObject private var hoverBox = LCHomeDragHoverBox()
    @GestureState private var dragTouchActive = false
    @State private var dragEndedNormally = false
    private var pendingHoverIndex: Int? {
        get { hoverBox.pendingHoverIndex }
        nonmutating set { hoverBox.pendingHoverIndex = newValue }
    }
    private var reflowWorkItem: DispatchWorkItem? {
        get { hoverBox.reflowWorkItem }
        nonmutating set { hoverBox.reflowWorkItem = newValue }
    }
    private var folderMergeWorkItem: DispatchWorkItem? {
        get { hoverBox.folderMergeWorkItem }
        nonmutating set { hoverBox.folderMergeWorkItem = newValue }
    }
    /// Opens an existing folder under a drag held
    /// over it past its merge target.
    private var folderHoverOpenWorkItem: DispatchWorkItem? {
        get { hoverBox.folderHoverOpenWorkItem }
        nonmutating set { hoverBox.folderHoverOpenWorkItem = newValue }
    }
    private var edgeWorkItem: DispatchWorkItem? {
        get { hoverBox.edgeWorkItem }
        nonmutating set { hoverBox.edgeWorkItem = newValue }
    }
    private var edgeDirection: Int {
        get { hoverBox.edgeDirection }
        nonmutating set { hoverBox.edgeDirection = newValue }
    }
    // Paging: the fresh page past the last one that
    // exists only while an icon is dragged to the
    // edge to make it. The swipe's travel itself
    // lives in pagingModel, observed by the pages
    // row alone.
    @State private var showsExtraPage = false
    /// A page swipe's locked direction and the travel
    /// at which it locked, so the pages follow the
    /// finger from where the swipe was recognised
    /// instead of jumping by the recognition distance.
    private var pageSwipeAxis: PageSwipeAxis {
        get { PageSwipeAxis(rawValue: hoverBox.pageSwipeAxisRaw) ?? .undecided }
        nonmutating set { hoverBox.pageSwipeAxisRaw = newValue.rawValue }
    }
    private var pageSwipeLockTravel: CGFloat {
        get { hoverBox.pageSwipeLockTravel }
        nonmutating set { hoverBox.pageSwipeLockTravel = newValue }
    }

    private enum PageSwipeAxis: Int {
        case undecided, horizontal, vertical
    }

    // The open folder, if any, and its zoom out of
    // its tile (old zc's isFolderShown /
    // isFolderSettled / isFolderLetOut): the panel
    // mounts at the tile's frame, zooms out to the
    // panel's, settles into its real icons, and on
    // close shrinks back before it unmounts. Let out
    // is the folder shrunk back while an icon dragged
    // out of it is still in hand over the desktop —
    // the panel stays mounted, hidden, because the
    // drag gesture lives in it.
    @State private var openFolderID: String?
    @State private var folderZoomedOut = false
    @State private var folderSettled = false
    @State private var folderLetOut = false
    /// The let-out panel once it has shrunk home:
    /// drawn no more, but still mounted for the drag.
    @State private var folderLetOutHidden = false
    /// The folder's open/close phase, driving the
    /// chrome's timing: opening (zooming out, tile
    /// and Dock fading with the zoom), open (settled
    /// into its real icons), closing / letOut
    /// (shrinking home — tile and Dock stay away
    /// until the shrink lands, then fade back in
    /// together as the zoom minis fade out), closed.
    /// Before this the tile popped back the moment a
    /// let-out began and the Dock returned while the
    /// panel was still shrinking over it.
    @State private var folderPhase: FolderPhase = .closed
    /// The open folder's tile is hidden behind its
    /// zoom: set with the zoom on open, cleared only
    /// when a close/let-out shrink completes.
    @State private var folderTileHidden = false
    /// The zoom minis fading out over the returning
    /// tile at a close's end, before the panel
    /// unmounts.
    @State private var folderZoomFadingOut = false
    /// The folder's app count as it opened, frozen
    /// for the centred geometry while a drag is in
    /// hand: the block must not re-centre under the
    /// finger because the count changed mid-drag.
    @State private var folderFrozenCount: Int?
    @State private var folderPage = 0

    private enum FolderPhase {
        case closed, opening, open, closing, letOut
    }
    private var folderZoomWorkItem: DispatchWorkItem? {
        get { hoverBox.folderZoomWorkItem }
        nonmutating set { hoverBox.folderZoomWorkItem = newValue }
    }
    private var folderLeaveWorkItem: DispatchWorkItem? {
        get { hoverBox.folderLeaveWorkItem }
        nonmutating set { hoverBox.folderLeaveWorkItem = newValue }
    }
    /// The folder that just let the dragged icon out:
    /// it does not take the icon back as a merge
    /// candidate until the finger has moved off it
    /// (old zc's blockedMerge).
    private var blockedMergeFolderID: String? {
        get { hoverBox.blockedMergeFolderID }
        nonmutating set { hoverBox.blockedMergeFolderID = newValue }
    }
    @State private var folderEditing = false
    @State private var folderNameDraft = ""
    @State private var folderRenaming = false
    /// The slot inside the open folder the dragged
    /// icon hovers, for the neighbors making room.
    @State private var folderHoverIndex: Int?
    /// The folder slot hovered but not yet made room
    /// for (the folder's own reflow delay, as on the
    /// desktop), and its timer.
    private var pendingFolderHoverIndex: Int? {
        get { hoverBox.pendingFolderHoverIndex }
        nonmutating set { hoverBox.pendingFolderHoverIndex = newValue }
    }
    private var folderReflowWorkItem: DispatchWorkItem? {
        get { hoverBox.folderReflowWorkItem }
        nonmutating set { hoverBox.folderReflowWorkItem = newValue }
    }
    /// A folder opened by holding a dragged icon
    /// over it (350ms to its merge target, then
    /// folderHoverOpenDelay more): the icon is NOT
    /// in the layout's folder yet — it still stands
    /// on the desktop or in the Dock, and the panel
    /// renders it as a preview slot at the folder's
    /// end. Letting go inside commits it at the
    /// hovered slot; dragging back out lets it out
    /// like an icon picked up inside (panel shrinks
    /// home, ghost in hand, desktop makes room) and
    /// the drop then commits from its real source,
    /// so a cancelled or empty drop simply leaves
    /// it where it was — it is never lost and never
    /// duplicated. Nil for a folder opened by tap,
    /// and never set for a drag that came out of
    /// another open folder: that folder's panel is
    /// the one mounted, so no second folder opens
    /// under the same drag.
    @State private var dragEnteredFolderID: String?
    /// The folder/widget being resized by its corner
    /// arc, live frame and all; nil at rest. This
    /// one does render (the live tile follows the
    /// finger), so it stays @State.
    @State private var resizeSession: LCHomeTileResize?

    private let columns = 4

    /// The layout snapshot the body last built (see
    /// makeSnapshot): held in a box so gesture and
    /// timer closures, which capture copies of this
    /// view, read the same current snapshot the body
    /// rendered from instead of rebuilding it.
    @StateObject private var snapshotBox = LCHomeGridSnapshotBox()

    private var layout: LCHomePhoneLayout {
        LCHomeDesign.layout(screenSize: screenSize)
    }

    private var rows: Int {
        LCHomeDesign.rows(screenSize: screenSize)
    }

    private var perPage: Int { columns * rows }

    private var cellWidth: CGFloat {
        layout.columnPitch(screenWidth: screenSize.width)
    }

    private var cellHeight: CGFloat {
        layout.iconSize + LCHomeDesign.labelSpacing + LCHomeDesign.labelLineHeight
    }

    private var pagePadding: CGFloat {
        (screenSize.width - CGFloat(columns) * cellWidth) / 2
    }

    private func appID(_ app: LCAppModel) -> String {
        app.appInfo.relativeBundlePath ?? ""
    }

    /// The folder-member id a desktop/Dock item or a
    /// dragging item id names, or nil for what cannot
    /// fold (folder, widget, empty).
    private func memberID(of item: LCHomeLayoutItem) -> String? {
        switch item {
        case .app(let id):
            return id
        case .settings:
            return LCHomeFolder.settingsMemberID
        case .folder, .widget, .empty:
            return nil
        }
    }

    private func memberID(forItemID itemID: String) -> String? {
        if itemID == "settings" {
            return LCHomeFolder.settingsMemberID
        }
        if itemID.hasPrefix("app:") {
            return String(itemID.dropFirst("app:".count))
        }
        return nil
    }

    /// A folder's members resolved, in folder order.
    private func folderMembers(_ folder: LCHomeFolder)
        -> [LCHomeFolderMember] {
        folder.appIDs.compactMap { memberID in
            if memberID == LCHomeFolder.settingsMemberID {
                return .settings
            }
            return appByID[memberID].map { .app($0) }
        }
    }

    /// Opens Settings zooming out of `rect` — its
    /// place inside a folder or a large folder's
    /// quadrant, reported first so the morph starts
    /// (and lands back) exactly there.
    private func openSettings(from rect: CGRect) {
        onSettingsIconFrame(rect)
        onOpenSettingsHome()
    }

    private var visibleAppIDs: [String] {
        apps.map { appID($0) }.filter { !$0.isEmpty }
    }

    /// Everything the desktop reads from the layout
    /// and the app list, resolved once: the items
    /// that still resolve to real apps (reconcile
    /// keeps the store clean; the filter only covers
    /// the beat between an uninstall and the next
    /// reconcile), apps by id, and items by id with
    /// their desktop places. These used to be computed
    /// properties, so every cell, every preview centre
    /// and every hover judgement rebuilt the tables —
    /// hundreds of rebuilds a frame while dragging.
    /// The body builds one snapshot and hands it to
    /// the box; cells and judgements read that.
    private func makeSnapshot() -> LCHomeGridSnapshot {
        let byID = Dictionary(apps.map { (appID($0), $0) },
                              uniquingKeysWith: { first, _ in first })
        let resolved = layoutStore.items.compactMap { item -> LCHomeLayoutItem? in
            switch item {
            case .app(let id):
                // Not in the visible list (hidden, or
                // a beat before reconcile): hold its
                // slot with an empty instead of
                // dropping it, which pulled every
                // later icon a place -- page 2 icons
                // visibly fell back to page 1.
                return byID[id] == nil ? .empty("held:" + id) : item
            case .folder(var folder):
                // Members likewise keep their places;
                // rendering filters what it cannot
                // resolve, reconcile prunes the truly
                // gone.
                return folder.appIDs.isEmpty ? nil : .folder(folder)
            case .widget, .settings, .empty:
                return item
            }
        }
        var indexByID: [String: Int] = [:]
        var itemByID: [String: LCHomeLayoutItem] = [:]
        for (index, item) in resolved.enumerated() {
            indexByID[item.id] = index
            itemByID[item.id] = item
        }
        for item in layoutStore.dockItems where itemByID[item.id] == nil {
            itemByID[item.id] = item
        }
        let packed = lcHomePack(items: resolved, columns: columns,
                                rows: rows)
        let installingAnchor = lcHomePack(
            items: resolved + [.empty("installing")],
            columns: columns, rows: rows).anchors.last
            ?? packed.slotCount
        return LCHomeGridSnapshot(items: resolved, anchors: packed.anchors,
                                  slotCount: packed.slotCount,
                                  installingAnchor: installingAnchor,
                                  appByID: byID,
                                  indexByID: indexByID, itemByID: itemByID)
    }

    /// The snapshot the last body built. Before the
    /// first body (nothing can be gestured at yet)
    /// it resolves on the spot.
    private var snapshot: LCHomeGridSnapshot {
        snapshotBox.snapshot ?? makeSnapshot()
    }

    private var appByID: [String: LCAppModel] { snapshot.appByID }

    private var items: [LCHomeLayoutItem] { snapshot.items }

    /// Hidden apps get pages of their own after the
    /// desktop's, unless strict hiding keeps them
    /// invisible until unlocked.
    private var hiddenPagesVisible: Bool {
        !hiddenApps.isEmpty && (!strictHiding || isHiddenUnlocked)
    }

    private var normalPageCount: Int {
        // The installing placeholder takes the slot
        // after the last item — where reconcile will
        // put the finished app — so its page exists
        // from the moment the install starts, even
        // when that slot opens a fresh page (old zc
        // HomeScreenModel.pageCount).
        let count = installingProgress != nil
            ? max(snapshot.slotCount, snapshot.installingAnchor + 1)
            : snapshot.slotCount
        return max(1, (count + perPage - 1) / perPage)
    }

    private var hiddenPageCount: Int {
        hiddenPagesVisible ? (hiddenApps.count + perPage - 1) / perPage : 0
    }

    private var pageCount: Int {
        normalPageCount + (showsExtraPage ? 1 : 0) + hiddenPageCount
    }

    /// The same count for the search pill's dots,
    /// computed by the caller that owns the pill.
    static func pageCount(items: [LCHomeLayoutItem], hiddenCount: Int, hiddenVisible: Bool, screenSize: CGSize,
                          installing: Bool = false) -> Int {
        let rows = LCHomeDesign.rows(screenSize: screenSize)
        let perPage = 4 * rows
        var slots = lcHomePack(items: items, columns: 4, rows: rows).slotCount
        if installing {
            // The placeholder's own anchor (see the
            // snapshot's installingAnchor): counting
            // slotCount + 1 opened a blank page of
            // dots when the app was really landing in
            // a hole on the page before.
            let anchor = lcHomePack(items: items + [.empty("installing")],
                                    columns: 4, rows: rows).anchors.last ?? slots
            slots = max(slots, anchor + 1)
        }
        let normal = max(1, (slots + perPage - 1) / perPage)
        let hidden = hiddenVisible && hiddenCount > 0 ? (hiddenCount + perPage - 1) / perPage : 0
        return normal + hidden
    }

    var body: some View {
        // One snapshot for everything this body and
        // the gestures under it read, built here and
        // handed to the box before any cell is made.
        snapshotBox.snapshot = makeSnapshot()
        // The hover/drop closures likewise, refreshed
        // with this body's plain values (apps, screen
        // size, edit mode): an onChange re-register
        // alone captures the pre-change view, so a
        // drop could resolve through stale values.
        // Writing the coordinator's plain closures
        // publishes nothing, as the snapshot write
        // above does not.
        registerHoverHandler()
        return ZStack {
            // Empty desktop behind the pages: a long
            // press there starts edit mode, as on iOS.
            // It sits under the pages, so icons keep
            // their own touches and menus; only where
            // no icon stands does the press land here.
            Color.clear
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 0.5) {
                    if !isEditMode, openFolderID == nil {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        onEnterEditMode()
                    }
                }
                // Editing, a tap on empty desktop ends
                // edit mode, as on iOS. Icons keep
                // their own taps (they sit above this),
                // and an open folder keeps its own
                // dismissal. The caller ignores a tap
                // in the first beat after entering, so
                // the long press that entered edit mode
                // cannot bounce straight back out on
                // release.
                .onTapGesture {
                    if isEditMode, openFolderID == nil {
                        onExitEditMode()
                    }
                }
                .accessibilityHidden(true)

            // The pages in a row, offset to the one
            // showing. Every page stays in the hierarchy
            // (a handful of pages of icons is cheap), so
            // an icon being dragged keeps its gesture
            // when the page turns under it, and the
            // ghost above follows the finger across.
            // The offset lives in the row itself, which
            // alone observes the paging model: a swipe
            // frame re-renders the row's offset, not
            // this grid or the list above it. The row's
            // content is built here, once per body, and
            // handed over as a value.
            LCHomePagesRow(paging: pagingModel, size: screenSize,
                           currentPage: currentPage) {
                HStack(spacing: 0) {
                    ForEach(0..<pageCount, id: \.self) { page in
                        // Only the showing page and its
                        // neighbours render: every page's
                        // glass/jiggle layers transformed
                        // per swipe frame was the paging
                        // stutter. Far pages keep their
                        // place as clear spacers; an icon
                        // drag turns one page at a time,
                        // so its cell is always adjacent.
                        pageView(page)
                            .frame(width: screenSize.width, height: screenSize.height)
                    }
                }
            }
            // No ignoresSafeArea here: the parent
            // already runs edge to edge, and under
            // the icon layer's Settings-open scale
            // SwiftUI re-expanded this subtree
            // vertically to keep covering the safe
            // area in window coordinates — cancelling
            // the scale's vertical travel, so the
            // Dock sank back but the desktop icons
            // only shrank in place.

            if let openFolderID, let folder = layoutStore.folder(withID: openFolderID) {
                // No transition of its own: the folder
                // zooms out of its tile and back into
                // it (see folderContentView). Identified
                // by the folder, so opening another one
                // mounts a fresh content view instead of
                // reusing this one's zoom state.
                folderContentView(folder)
                    .id(openFolderID)
                    .zIndex(20)
            }
        }
        // The page swipe lives on the whole screen, not
        // the offset pages row (whose hit area would
        // slide off screen with it). Icon drags in edit
        // mode outrank it; taps and long presses on
        // icons are untouched.
        .contentShape(Rectangle())
        // The resize arc reads its finger in this
        // space, the same page coordinates tileFrame
        // speaks, immune to ancestor scale/offset.
        .coordinateSpace(name: "LCHomeDesktop")
        .background {
            LCHomePagePanHost(
                isEnabled: openFolderID == nil && resizeSession == nil
                    && !isSettingsIconHidden,
                onChanged: { pageSwipeChanged(dx: $0.x, dy: $0.y) },
                onEnded: { translation, velocity in
                    pageSwipeEnded(dx: translation.x,
                                   predictedDx: translation.x
                                       + velocity.x * 0.35)
                })
        }
        .onChange(of: dragTouchActive) { active in
            // A cancelled move drag (its cell moved
            // or was rebuilt under the finger by a
            // reflow/page turn) never reaches
            // onEnded: the drag stayed in hand with
            // the ghost frozen -- the desktop felt
            // stuck and the icon stopped following.
            // GestureState resetting without a
            // normal end is the cancel: resolve the
            // drop where the finger last stood.
            if !active {
                if dragEndedNormally {
                    dragEndedNormally = false
                } else if dragCoordinator.isDragging,
                          dragCoordinator.landing == nil,
                          dragCoordinator.source.folderID == nil {
                    dragCoordinator.end(
                        location: dragCoordinator.location)
                }
            }
        }
        .onAppear {
            registerHoverHandler()
            layoutStore.reconcile(visibleAppIDs: visibleAppIDs + hiddenApps.map { appID($0) }, prune: pruneLayout)
            clampPage()
        }
        .onDisappear {
            // The Dock and menu gestures feed hover
            // and the drop through this registration;
            // it must not outlive the grid that
            // judges them.
            dragCoordinator.onHoverLocation = nil
            dragCoordinator.onDrop = nil
        }
        // (The installing placeholder leaving needs
        // no handler of its own: the finished app's
        // arrival is this same change, and the
        // parent's model-level sync reconciles it.)
        .onChange(of: visibleAppIDs) { _ in
            // No reconcile here: the parent syncs the
            // layout from the model itself (its
            // onReceive of the app list, animated the
            // same way), and reconciling in both
            // places ran the whole pass twice per
            // install or uninstall. The registered
            // hover/drop closures captured the old
            // app list; hand them the new one.
            registerHoverHandler()
        }
        .onChange(of: pageCount) { _ in clampPage() }
        // The hover closure also captured the screen
        // size and the installing slot's presence:
        // refresh it when either moves, so a Dock or
        // menu drag after a rotation judges against
        // the screen as it stands.
        .onChange(of: screenSize) { _ in registerHoverHandler() }
        .onChange(of: installingProgress) { _ in registerHoverHandler() }
        .onChange(of: isEditMode) { editing in
            // The registered hover/drop closures
            // captured the edit mode they were made
            // in; a drop resolving through a stale
            // one would open its folder unediting.
            registerHoverHandler()
            // An open folder edits with the desktop:
            // its name field and minus badges follow
            // edit mode, as in the screenshots.
            withAnimation(LCHomeDesign.modeChange) {
                folderEditing = editing && openFolderID != nil
            }
            if !editing {
                // A resize in flight settles at its
                // room level rather than being cut off
                // mid-stretch by edit mode ending.
                if let resizeSession, !resizeSession.isSettling {
                    resizeEnded(itemID: resizeSession.itemID)
                }
                // Keep a name typed in the folder's
                // field when edit mode ends over it.
                if let openFolderID {
                    layoutStore.renameFolder(folderID: openFolderID, name: folderNameDraft)
                }
                cancelDrag()
            }
        }
        .onChange(of: layoutStore.items) { _ in
            // The open folder dissolved under us (its
            // last apps uninstalled or dragged out).
            // There is no tile left to shrink into, so
            // it simply goes — unless the drag that
            // dissolved it is still resolving, which
            // clears it itself.
            if let openFolderID, layoutStore.folder(withID: openFolderID) == nil,
               dragCoordinator.source.folderID != openFolderID {
                folderZoomWorkItem?.cancel()
                folderZoomWorkItem = nil
                folderZoomedOut = false
                folderSettled = false
                folderLetOut = false
                folderLetOutHidden = false
                folderPhase = .closed
                folderTileHidden = false
                folderZoomFadingOut = false
                dragEnteredFolderID = nil
                setOpenFolder(nil)
                onFolderOpenChanged(false)
                folderEditing = false
            }
        }
        // The shared drag's drop resolves in the
        // gesture's own onEnded, through the
        // coordinator's registered onDrop — never
        // from an onChange relay a render later.
    }

    /// Hands the coordinator this grid's hover
    /// judgement and drop resolution for the drags
    /// that start outside it (Dock, long-press
    /// menu); the desktop and folder gestures end
    /// through the same onDrop, so every route
    /// resolves in its onEnded. The closures capture
    /// this view value; its @State and bindings read
    /// live storage, and they are re-registered when
    /// the plain values they captured (apps, screen
    /// size, installing, edit mode) change, and
    /// cleared on disappear.
    private func registerHoverHandler() {
        dragCoordinator.onHoverLocation = { location in
            queueDragHover(at: location)
        }
        dragCoordinator.onDrop = {
            resolveDrop()
        }
    }

    private func clampPage() {
        if currentPage >= pageCount {
            currentPage = max(pageCount - 1, 0)
        }
        if currentPage < 0 {
            currentPage = 0
        }
        let rest = -CGFloat(currentPage) * screenSize.width
        if pagingModel.progress != Double(currentPage)
            || pagingModel.offset != rest {
            withAnimation(LCHomeDesign.pageSettle) {
                pagingModel.update(offset: rest,
                                   progress: Double(currentPage))
            }
        }
    }

    /// The travel the pages actually follow for a
    /// finger translation `dx` whose swipe locked at
    /// `lockTravel`: nothing at the lock point (no
    /// jump by the recognition distance), then the
    /// locked-off distance is caught up over the
    /// next stretch of travel, so the pages end up
    /// following the finger one to one instead of
    /// trailing it by the recognition distance for
    /// the whole swipe — that constant lag was the
    /// dead, heavy feel at the start of every turn.
    private func pageTravel(_ dx: CGFloat, lockTravel: CGFloat) -> CGFloat {
        let raw = dx - lockTravel
        let catchUp = lockTravel
            * CGFloat(1 - exp(-Double(abs(raw)) / 24))
        return raw + catchUp
    }

    /// The settle spring for a swipe let go with
    /// this travel and projected end, landing on
    /// `target`: pageSettle's response and damping
    /// in stiffness terms, carrying the flick's
    /// speed as its initial velocity so the pages
    /// do not stop dead for a frame at the handover
    /// and then start again — the velocity break
    /// that made a flicked turn feel caught.
    /// interpolatingSpring's velocity is relative to
    /// the distance still to travel, so the finger's
    /// speed (the projection's overshoot over about
    /// half a second of deceleration) is divided by
    /// that distance, and clamped so a short
    /// remainder under a hard flick cannot fling
    /// the pages past their page. The same relative
    /// velocity fits the dots' progress, whose
    /// distance is this one scaled by the page width.
    private func pageSettleAnimation(travel: CGFloat, predicted: CGFloat,
                                     target: Int) -> Animation {
        let width = screenSize.width
        let startX = pagingModel.offset
        let distance = -CGFloat(target) * width - startX
        let velocity = (predicted - travel) / 0.5
        let relative = abs(distance) > 1
            ? min(max(velocity / distance, -8), 8) : 0
        // response 0.30, dampingFraction 0.90:
        // omega = 2pi/0.30, stiffness = omega^2,
        // damping = 2 * 0.90 * omega.
        return .interpolatingSpring(mass: 1, stiffness: 438.65,
                                    damping: 37.70,
                                    initialVelocity: Double(relative))
    }

    /// Swiping between pages, following the finger
    /// the whole way. It lives on the whole screen,
    /// under the icons: an edit-mode icon drag
    /// outranks it (high priority on the cell), a tap
    /// or long press on an icon is untouched, and a
    /// sideways pull anywhere else turns the page
    /// with a rubber band at the ends.
    /// Commit a settled page turn: currentPage and
    /// the offset reset together with animations
    /// disabled, so the row's sum (-page*width+offset)
    /// does not move. Changing currentPage inside the
    /// settle animation instead jumped the row a page
    /// width and sprang it back — the icons bouncing
    /// at every page turn.
    private func commitPageSettle() {
        guard let target = hoverBox.pageSettleTarget else { return }
        hoverBox.pageSettleTarget = nil
        hoverBox.pageSettleWorkItem?.cancel()
        hoverBox.pageSettleWorkItem = nil
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            currentPage = target
            pagingModel.update(progress: Double(target))
        }
    }

    private func pageSwipeChanged(dx: CGFloat, dy: CGFloat) {
                // Grabbed mid-settle: land the pending
                // turn first, then follow the finger
                // from the settled page.
                if hoverBox.pageSettleTarget != nil,
                   pageSwipeAxis == .undecided {
                    commitPageSettle()
                }
                guard !dragCoordinator.isDragging, openFolderID == nil,
                      resizeSession == nil else {
                    let rest = -CGFloat(currentPage) * screenSize.width
                    if pagingModel.offset != rest {
                        pagingModel.update(offset: rest)
                    }
                    return
                }
                if pageSwipeAxis == .undecided {
                    // Lock the direction on the first
                    // clear travel. The desktop has no
                    // vertical scroll of its own, so a
                    // diagonal pull counts as a page
                    // swipe unless it is clearly
                    // vertical — requiring the sideways
                    // travel to beat the downward one
                    // outright made diagonal swipes
                    // lock vertical and move nothing.
                    guard max(abs(dx), abs(dy)) > 3 else { return }
                    pageSwipeAxis = abs(dx) >= abs(dy) * 0.65
                        ? .horizontal : .vertical
                    pageSwipeLockTravel = dx
                    if pageSwipeAxis == .horizontal {
                        // Once, at the lock: the caller
                        // holds the pill's dots up for
                        // the swipe. The per-frame
                        // values go through pagingModel,
                        // which only the pages row and
                        // the pill host observe.
                        onPagingChanged(true)
                    }
                }
                guard pageSwipeAxis == .horizontal else { return }
                let travel = pageTravel(dx, lockTravel: pageSwipeLockTravel)
                // Rubber band at the ends, iOS's own
                // progressive damping, not a flat
                // fraction of the travel. One publish
                // carries offset and the dots'
                // fractional progress together.
                let offset = (currentPage == 0 && travel > 0)
                    || (currentPage >= pageCount - 1 && travel < 0)
                    ? rubberBand(travel) : travel
                pagingModel.update(
                    offset: -CGFloat(currentPage) * screenSize.width + offset,
                    progress: Double(currentPage)
                        - Double(offset / screenSize.width))
    }

    private func pageSwipeEnded(dx: CGFloat, predictedDx: CGFloat) {
                onPagingChanged(false)
                let wasHorizontal = pageSwipeAxis == .horizontal
                let lockTravel = pageSwipeLockTravel
                pageSwipeAxis = .undecided
                pageSwipeLockTravel = 0
                let travel = pageTravel(dx, lockTravel: lockTravel)
                let predicted = pageTravel(predictedDx,
                                           lockTravel: lockTravel)
                guard wasHorizontal, !dragCoordinator.isDragging else {
                    let rest = -CGFloat(currentPage) * screenSize.width
                    if pagingModel.offset != rest {
                        withAnimation(pageSettleAnimation(
                            travel: travel, predicted: predicted,
                            target: currentPage)) {
                            pagingModel.update(offset: rest,
                                               progress: Double(currentPage))
                        }
                    }
                    return
                }
                // Where the page lands is decided by
                // travel and momentum together, as a
                // paging scroll view decides: a long
                // pull turns the page on travel
                // alone; a shorter one turns it when
                // the flick's projected end
                // (predictedEndTranslation) carries
                // well past where the finger let go,
                // or the projected momentum alone is
                // a hard flick. One page per swipe,
                // as on the home screen.
                let momentum = predicted - travel
                let width = screenSize.width
                var target = currentPage
                if travel < -width * 0.3
                    || (travel < -24 && predicted < -width * 0.18)
                    || momentum < -160 {
                    target += 1
                } else if travel > width * 0.3
                    || (travel > 24 && predicted > width * 0.18)
                    || momentum > 160 {
                    target -= 1
                }
                target = min(max(target, 0), max(pageCount - 1, 0))
                // Settle from wherever the finger left
                // the pages, at the speed it left them:
                // the OFFSET springs to the target
                // page's place and the dots follow;
                // currentPage commits only once it
                // lands (commitPageSettle), because
                // changing it inside this animation
                // moved the row a whole page width in
                // one frame and sprang it back.
                hoverBox.pageSettleWorkItem?.cancel()
                hoverBox.pageSettleTarget = target
                withAnimation(pageSettleAnimation(
                    travel: travel, predicted: predicted,
                    target: target)) {
                    pagingModel.update(
                        offset: -CGFloat(target) * screenSize.width,
                        progress: Double(target))
                }
                let work = DispatchWorkItem { commitPageSettle() }
                hoverBox.pageSettleWorkItem = work
                DispatchQueue.main.asyncAfter(
                    deadline: .now() + 0.5, execute: work)
    }

    /// iOS's rubber band: `dimension` is the page
    /// width, 0.55 the scroll view's own constant —
    /// the pages follow the finger ever more
    /// reluctantly past the first/last page and
    /// never a full page beyond it.
    private func rubberBand(_ travel: CGFloat) -> CGFloat {
        let dimension = screenSize.width
        let sign: CGFloat = travel < 0 ? -1 : 1
        let distance = abs(travel)
        return sign * dimension
            * (1 - 1 / (distance * 0.55 / dimension + 1))
    }

    // MARK: Pages

    @ViewBuilder
    private func pageView(_ page: Int) -> some View {
        if page < normalPageCount {
            desktopPage(page)
        } else if showsExtraPage && page == normalPageCount {
            // The fresh page an icon is being dragged
            // to: empty until the drop makes it real.
            Color.clear
        } else {
            hiddenPage(page - normalPageCount - (showsExtraPage ? 1 : 0))
        }
    }

    /// A desktop page as placement, old zc's
    /// HomePageIcons / HomePlacement way: every icon
    /// stands at its slot's centre by position, not
    /// in a stack, so an icon whose place changes —
    /// neighbors making room in a drag preview, a
    /// drop's reflow, an uninstall closing up —
    /// travels there under the reflow spring as the
    /// same view (stable id), instead of a stack
    /// re-laying out around it, which flickered.
    /// Empty slots render nothing; they only hold
    /// their place in the order. An empty page is
    /// bare wallpaper, as on iOS — no "还没有 App"
    /// text and no button (the multitask-era empty
    /// state): with every app in the Dock the page
    /// is clean, and edit mode is still a long press
    /// on the blank desktop behind the pages, which
    /// an empty page lets straight through.
    private func desktopPage(_ page: Int) -> some View {
        // Resolved once for the whole page: the
        // entries, and the dragged icon's place the
        // preview centres shift around — each cell
        // used to search the layout for it again.
        let entries = pageItems(page)
        let previewAnchors = previewAnchorsByID()
        return ZStack {
            ForEach(entries) { entry in
                // The centre once per cell, for both
                // the placement and its animation. A
                // tile being resized stands at its
                // live frame instead: origin fixed,
                // corner following the finger, label
                // under the live tile.
                let live = resizeSession.flatMap {
                    $0.itemID == entry.item.id ? $0.frame : nil
                }
                let center = live.map {
                    CGPoint(x: $0.midX,
                            y: $0.minY + ($0.height
                                + LCHomeDesign.labelSpacing
                                + LCHomeDesign.labelLineHeight) / 2)
                } ?? previewCellCenter(index: entry.index, page: page,
                                       previewAnchors: previewAnchors)
                itemCell(entry.item, index: entry.index, page: page)
                    .id(entry.item.id)
                    // No transition: a cell arriving or
                    // leaving (a drop's commit, a folder
                    // dissolving) is the same view at a
                    // new place under the transaction
                    // that moved it, and a fade/scale
                    // transition on top read as the icon
                    // popping beside its ghost. The
                    // installing placeholder below keeps
                    // its own.
                    .position(center)
                    .zIndex(live != nil ? 20 : 0)
                    // No implicit animation on the
                    // centre: every move is animated
                    // by the transaction that caused
                    // it (hover writes under reflow,
                    // room changes under resizeReflow,
                    // commits under reflow). An
                    // implicit one here restarted the
                    // neighbours' spring on any body
                    // evaluation that recomputed a
                    // centre mid-flight.
            }
            if let installing = installingEntry(page: page) {
                // The installing app's place, held from
                // the moment its install starts until
                // the real icon lands in this same
                // slot, fading and growing in and out
                // as it comes and goes.
                LCHomeInstallingCell(
                    progress: installing,
                    isDownloading: installingIsDownloading,
                    iconSize: layout.iconSize)
                    .frame(width: cellWidth, height: cellHeight)
                    .transition(.opacity
                        .combined(with: .scale(scale: 0.8)))
                    .id("installing")
                    .position(cellCenter(index: snapshot.installingAnchor, page: page))
            }
        }
        .frame(width: screenSize.width, height: screenSize.height)
    }

    /// One placed icon on a page: its layout index
    /// (which slot it stands in) and the item, whose
    /// id is the cell's stable identity across
    /// reflows and page turns.
    private struct PageEntry: Identifiable {
        let index: Int
        let item: LCHomeLayoutItem
        var id: String { item.id }
    }

    /// This page's items with their layout indices,
    /// empty slots left out (they render nothing).
    private func pageItems(_ page: Int) -> [PageEntry] {
        items.enumerated().compactMap { index, item in
            guard !item.isEmpty,
                  snapshot.anchors[index] / perPage == page else {
                return nil
            }
            return PageEntry(index: index, item: item)
        }
    }

    /// The installing placeholder's progress when its
    /// slot (just past the last item) is on this page.
    private func installingEntry(page: Int) -> Double? {
        guard let installingProgress,
              snapshot.installingAnchor / perPage == page else { return nil }
        return installingProgress
    }

    /// A hidden-apps page: the apps themselves once
    /// unlocked, skeleton tiles behind a lock before
    /// that (tapping anywhere asks to unlock). No title
    /// takes desktop space; the lock capsule sits in
    /// the middle of its own page only. Placement
    /// like the desktop's, so the two page kinds lay
    /// out the same way.
    private func hiddenPage(_ hiddenPage: Int) -> some View {
        let start = hiddenPage * perPage
        let pageApps = Array(hiddenApps.dropFirst(start).prefix(perPage))
        // Only the page showing jiggles, as on the
        // desktop: off-screen pages' clocks pause.
        let isShowing = normalPageCount + (showsExtraPage ? 1 : 0)
            + hiddenPage == currentPage
        return ZStack {
            ForEach(Array(pageApps.enumerated()), id: \.offset) { index, app in
                Group {
                    if isHiddenUnlocked {
                        LCAppGridCell(
                            app: app,
                            iconSize: layout.iconSize,
                            darkModeIcon: darkModeIcon,
                            actions: actions,
                            isEditMode: isEditMode,
                            isJiggling: isEditMode && isShowing
                                && (openFolderID == nil || folderLetOut),
                            minusLeading: (cellWidth - layout.iconSize) / 2 - 8,
                            onUninstall: { runUninstallFlow(app) }
                        )
                        .id("app:\(appID(app))")
                    } else {
                        LCAppGridSkeletonCell(iconSize: layout.iconSize)
                    }
                }
                .frame(width: cellWidth, height: cellHeight)
                .position(cellCenter(index: index, page: 0))
            }

            if !isHiddenUnlocked {
                Button(action: onUnlockHidden) {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 12, weight: .semibold))
                        Text("隐藏应用")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .lcHomeGlass(cornerRadius: 16, isCapsule: true)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .position(x: screenSize.width / 2, y: screenSize.height / 2)
            }
        }
        .frame(width: screenSize.width, height: screenSize.height)
        .contentShape(Rectangle())
        .onTapGesture {
            if !isHiddenUnlocked {
                onUnlockHidden()
            }
        }
    }

    // MARK: Cells

    @ViewBuilder
    private func itemCell(_ item: LCHomeLayoutItem, index: Int, page: Int) -> some View {
        let liveSize = liveTileSize(item)
        let isDragging = dragCoordinator.draggingItemID == item.id
        // Only the armed target renders: the candidate
        // stage before it is judgement state alone
        // (and no longer published), so no cell reads
        // it and the merge glass waits for the target.
        let isMergeTarget = dragCoordinator.folderTargetID == item.id
        // The open folder's tile hides behind its
        // zoom: it fades out in the zoom's own
        // transaction on open, and fades back only
        // once a close/let-out shrink has landed
        // (folderTileHidden, driven by the phase) —
        // never at the shrink's start, under minis
        // still travelling home.
        let isOpenFolderTile = item.folder?.id == openFolderID
            && openFolderID != nil && folderTileHidden
        // Held over long enough to fold together, the
        // target's artwork alone shrinks into the
        // glass of the folder the two would make — a
        // folder target's tile grows to take the icon
        // in instead (old zc's mergeScale, around the
        // icon's center). The label and minus badge
        // do not scale with it. The dragged icon
        // stays full-size in front of the glass, as
        // the screenshot shows it.
        itemCellContent(item: item, isDragging: isDragging,
                        iconCenter: visualCenter(index: index, page: page),
                        // Only the page showing jiggles
                        // (and the Dock): every page's
                        // icons used to tick their jiggle
                        // clocks every frame, on screen
                        // or not, which taxed every drag
                        // and swipe. Off-screen pages
                        // pause; a page turned to starts
                        // its swing as it arrives.
                        // No jiggle behind an open folder;
                        // a let-out folder has shrunk home
                        // and the desktop is exposed again.
                        isJiggling: isEditMode && !isDragging
                            && page == currentPage
                            && (openFolderID == nil || folderLetOut)
                            && resizeSession?.itemID != item.id,
                        artworkScale: mergeScale(item: item,
                                                 isMergeTarget: isMergeTarget))
        .frame(width: liveSize?.width
                   ?? cellWidth * CGFloat(item.spanCols),
               height: (liveSize ?? tileSize(cols: item.spanCols,
                                            rows: item.spanRows)).height
                   + LCHomeDesign.labelSpacing
                   + LCHomeDesign.labelLineHeight,
               alignment: .top)
        // The glass of the folder that would form,
        // grown out behind the target icon once the
        // hold arms: before that the candidate stage
        // draws nothing, so the neighbours' freeze is
        // the only sign the hold is being judged. A
        // folder target needs none: it is glass
        // already.
        .background(alignment: .top) {
            if isMergeTarget, item.folder == nil {
                mergeGlass
            }
        }
        .animation(LCHomeDesign.mergeHighlight, value: isMergeTarget)
        // Where the cell stands is the page's
        // placement (previewCellCenter): neighbors
        // slide aside to preview the drop while one
        // icon is dragged over them — but once a
        // folder candidate is held they stop yielding
        // (the preview freezes), so the target stays
        // under the finger instead of dodging to the
        // next slot.
        // The dragged icon itself is the ghost above
        // everything; its slot stands empty. The
        // merge target stays showing, shrunk in its
        // glass, under the dragged icon.
        .opacity(isDragging || isOpenFolderTile ? 0 : 1)
        .animation(nil, value: isDragging)
        // Opening, the tile fades with the folder
        // zoom; coming back it is a short fade once
        // the shrink has landed, in step with the
        // Dock's return and the minis' fade out.
        // Instant swap, never a fade: the panel glass +
        // zoom minis land exactly on the tile, so fading
        // the tile under them double-exposed the glass
        // for a frame — the open/close flash.
        .animation(nil, value: isOpenFolderTile)
        .zIndex(isMergeTarget ? 5 : 0)
        // Edit mode only: the drag outranks the page
        // swipe once it has hold of an icon. It feeds
        // the shared coordinator, so the icon can
        // cross pages and into the Dock; the ghost
        // follows the finger, not this cell.
        // No move drag while a resize runs: the arc
        // owns the finger, and a second touch must
        // not pick the tile up under it.
        .highPriorityGesture(dragGesture(item: item, index: index, page: page),
                             including: isEditMode && !item.isEmpty
                                 && resizeSession == nil ? .all : .none)
    }

    /// How big a merge target shows while a dragged
    /// icon hovers over it to go in: a folder grows
    /// to take it, an app shrinks into the glass of
    /// the folder the two would make (old zc's
    /// HomeIconCell.mergeScale).
    /// The cell's content by item kind, split out
    /// of itemCell so its modifier chain is not
    /// type-checked as one expression with it.
    @ViewBuilder
    private func itemCellContent(item: LCHomeLayoutItem, isDragging: Bool,
                                 iconCenter: CGPoint,
                                 isJiggling: Bool,
                                 artworkScale: CGFloat = 1) -> some View {
        Group {
            switch item {
            case .app(let id):
                if let app = appByID[id] {
                    LCAppGridCell(
                        app: app,
                        iconSize: layout.iconSize,
                        darkModeIcon: darkModeIcon,
                        actions: actions,
                        isEditMode: isEditMode,
                        isJiggling: isJiggling,
                        artworkScale: artworkScale,
                        minusLeading: (cellWidth - layout.iconSize) / 2 - 8,
                        onMenuDragOffer: { itemID in
                            dragCoordinator.offerMenuDrag(
                                itemID: itemID, iconCenter: iconCenter)
                        },
                        onUninstall: { runUninstallFlow(app) }
                    )
                }
            case .folder(let folder):
                folderCell(folder, isDragging: isDragging,
                           isJiggling: isJiggling,
                           artworkScale: artworkScale,
                           iconCenter: iconCenter)
            case .widget(let widget):
                widgetCell(widget, isJiggling: isJiggling,
                           iconCenter: iconCenter)
            case .settings:
                settingsCell(isDragging: isDragging,
                             isJiggling: isJiggling,
                             artworkScale: artworkScale,
                             iconCenter: iconCenter)
            case .empty:
                Color.clear
                    .allowsHitTesting(false)
            }
        }
    }

    private func mergeScale(item: LCHomeLayoutItem, isMergeTarget: Bool) -> CGFloat {
        guard isMergeTarget else { return 1 }
        return item.folder != nil
            ? CGFloat(LCHomeDesign.mergeFolderScale)
            : CGFloat(LCHomeDesign.mergeIconScale)
    }

    /// The glass of the folder an app would make with
    /// the icon hovering over it, grown out behind
    /// the icon, centered on it at the top of the
    /// cell (old zc's HomeIconCell.newFolderGlass).
    private var mergeGlass: some View {
        let size = layout.iconSize * CGFloat(LCHomeDesign.mergeTileScale)
        return Color.clear
            .frame(width: size, height: size)
            .lcFolderGlass(cornerRadius: layout.iconSize
                           * LCHomeDesign.iconCornerFraction
                           * CGFloat(LCHomeDesign.mergeTileScale))
            .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
            .offset(y: (layout.iconSize - size) / 2)
            .transition(.scale(scale: 1 / CGFloat(LCHomeDesign.mergeTileScale))
                .combined(with: .opacity))
    }

    /// Settings standing on the desktop, dragged out
    /// of the Dock: the same artwork and label as an
    /// app, in the apps' own icon host (so its long
    /// press lifts and menus with the same glass),
    /// opening Settings zooming out of this icon, and
    /// no minus badge — it can move, never be
    /// removed.
    private func settingsCell(isDragging: Bool,
                              isJiggling: Bool = false,
                              artworkScale: CGFloat = 1,
                              iconCenter: CGPoint) -> some View {
        VStack(spacing: LCHomeDesign.labelSpacing) {
            // Hidden while Settings is open, its place
            // left empty under the label, as old zc's
            // zoom source leaves it; opacity only, so
            // the frame below keeps reporting.
            LCGridSettingsIconHost(
                iconSize: layout.iconSize,
                darkModeIcon: darkModeIcon,
                isEditMode: isEditMode,
                menuDragItemID: "settings",
                onMenuDragOffer: { itemID in
                    dragCoordinator.offerMenuDrag(
                        itemID: itemID, iconCenter: iconCenter)
                },
                onOpen: {
                    if dragCoordinator.draggingItemID == nil {
                        onOpenSettingsHome()
                    }
                },
                onEnterEditMode: onEnterEditModeAfterMenu)
                .frame(width: layout.iconSize, height: layout.iconSize)
                // Merge-target artwork scale only (1
                // at rest); a transform around the
                // icon's own centre, so the frame
                // reported below never moves.
                .scaleEffect(artworkScale)
                .opacity(isSettingsIconHidden ? 0 : 1)
                .animation(nil, value: isSettingsIconHidden)
                .background {
                    // Its window frame, so Settings can
                    // zoom out of the icon here too.
                    GeometryReader { geo in
                        Color.clear
                            .onAppear { onSettingsIconFrame(geo.frame(in: .global)) }
                            .onChange(of: geo.frame(in: .global)) { frame in
                                onSettingsIconFrame(frame)
                            }
                    }
                }
            // The label stays while Settings is open:
            // only the artwork hides (the morph gear
            // is the icon travelling), and the name
            // standing over its empty place is how
            // the slot reads as Settings' own.
            Text("lc.tabView.settings".loc)
                .font(.system(size: LCHomeDesign.labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: LCHomeDesign.labelShadow, radius: LCHomeDesign.labelShadowRadius, y: 1)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: LCHomeDesign.labelLineHeight, alignment: .top)
        }
        .accessibilityLabel(Text("lc.tabView.settings".loc))
        .accessibilityAddTraits(.isButton)
        .lcHomeJiggle(isActive: isJiggling, seed: 7,
                      tileHeight: layout.iconSize)
        .allowsHitTesting(!isSettingsIconHidden)
    }

    private func folderCell(_ folder: LCHomeFolder, isDragging: Bool,
                            isJiggling: Bool = false,
                            artworkScale: CGFloat = 1,
                            iconCenter: CGPoint) -> some View {
        let members = folderMembers(folder)
        let span = folder.size >= 2 ? 2 : 1
        let tile = tileSize(cols: span, rows: span)
        let item = LCHomeLayoutItem.folder(folder)
        let shown = liveTileSize(item) ?? tile
        let frameWidth = liveTileSize(item)?.width
            ?? cellWidth * CGFloat(span)
        // The tile, its name, and over the tile the
        // apps' own long-press host (transparent: the
        // tile stays SwiftUI, the menu and lift are
        // UIKit's, so no square plate). A tap routes
        // by place: a large folder's first three
        // quadrants open their member directly, the
        // cluster and everywhere else open the folder.
        let openFolderTap = {
            let arcJustTouched = hoverBox.arcTouchedAt.map {
                Date().timeIntervalSince($0) < 0.4
            } ?? false
            if dragCoordinator.draggingItemID == nil, resizeSession == nil,
               !arcJustTouched {
                openFolder(folder)
            }
        }
        let content = VStack(spacing: LCHomeDesign.labelSpacing) {
            folderTileContent(folder, members: members, shown: shown)
                .scaleEffect(artworkScale)
                .overlay {
                    LCGridTileMenuHost(
                        tileSize: shown,
                        cornerRadius: min(shown.width, shown.height)
                            * (folder.size >= 2
                               ? 0.17
                               : LCHomeDesign.iconCornerFraction),
                        isEditMode: isEditMode,
                        menuDragItemID: "folder:\(folder.id)",
                        onMenuDragOffer: { itemID in
                            dragCoordinator.offerMenuDrag(
                                itemID: itemID, iconCenter: iconCenter)
                        },
                        onEditModeTap: openFolderTap,
                        onTapLocation: { location in
                            folderTileTap(folder, members: members,
                                          shown: shown,
                                          location: location,
                                          openFolder: openFolderTap)
                        },
                        onTap: openFolderTap,
                        menuProvider: {
                            UIMenu(children: [
                                UIAction(title: "重命名",
                                         image: UIImage(systemName: "pencil")) { _ in
                                    openFolder(folder, editing: true)
                                    onEnterEditModeAfterMenu()
                                },
                                UIAction(title: "编辑主屏幕",
                                         image: UIImage(systemName: "pencil")) { _ in
                                    onEnterEditModeAfterMenu()
                                },
                                UIAction(title: "解散文件夹",
                                         image: UIImage(systemName: "folder.badge.minus"),
                                         attributes: .destructive) { _ in
                                    withAnimation(LCHomeDesign.reflow) {
                                        layoutStore.dissolveFolder(folderID: folder.id)
                                    }
                                },
                            ])
                        })
                    .frame(width: shown.width, height: shown.height)
                }
            Text(folder.name)
                .font(.system(size: LCHomeDesign.labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: LCHomeDesign.labelShadow, radius: LCHomeDesign.labelShadowRadius, y: 1)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: LCHomeDesign.labelLineHeight, alignment: .top)
                .contentShape(Rectangle())
                .onTapGesture { openFolderTap() }
        }
        .accessibilityLabel(Text(folder.name))
        .accessibilityAddTraits(.isButton)

        // The minus badge and the jiggle sit outside
        // the content, as they did when the menu was
        // SwiftUI's branch: the badge transitions in
        // place and the jiggle's clock survives edit
        // mode's coming and going.
        return content
        .overlay(alignment: .topLeading) {
            if isEditMode {
                // A folder's minus dissolves it where it
                // stands; its apps stay on the desktop.
                // It anchors to the live tile while
                // resizing, as the label does.
                Button {
                    withAnimation(LCHomeDesign.reflow) {
                        layoutStore.dissolveFolder(folderID: folder.id)
                    }
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: LCHomeDesign.minusBadgeSize * 0.5, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: LCHomeDesign.minusBadgeSize, height: LCHomeDesign.minusBadgeSize)
                        .background(Color(white: 0.85), in: Circle())
                        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                .allowsHitTesting(resizeSession?.itemID != item.id)
                .offset(x: (frameWidth - shown.width) / 2 - 8,
                        y: -8)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
                .accessibilityLabel(Text("解散文件夹"))
            }
        }
        .overlay(alignment: .topLeading) {
            if isEditMode {
                resizeArc(item: item, shown: shown, frameWidth: frameWidth)
            }
        }
        .lcHomeJiggle(isActive: isJiggling, seed: lcHomeStableSeed(folder.id),
                      tileHeight: shown.height)
    }

    /// A tap on a folder tile, routed by place: a
    /// large folder's first three quadrants open
    /// their member directly (an app launches,
    /// Settings zooms out of the quadrant), the
    /// cluster quadrant and everywhere else open
    /// the folder, as the App Library tile does.
    private func folderTileTap(_ folder: LCHomeFolder,
                               members: [LCHomeFolderMember],
                               shown: CGSize, location: CGPoint,
                               openFolder: () -> Void) {
        guard folder.size >= 2, !isEditMode,
              dragCoordinator.draggingItemID == nil,
              resizeSession == nil else {
            openFolder()
            return
        }
        let geometry = LCHomeFolderTile.largeGeometry(tileSize: shown)
        for index in 0..<min(3, members.count) {
            let column = CGFloat(index % 2)
            let row = CGFloat(index / 2)
            let rect = CGRect(
                x: geometry.insetX
                    + column * (geometry.quadrant + geometry.spacing),
                y: geometry.insetY
                    + row * (geometry.quadrant + geometry.spacing),
                width: geometry.quadrant, height: geometry.quadrant)
            guard rect.contains(location) else { continue }
            let tileFrame = folderTileFrame(folder)
            let windowRect = CGRect(
                x: tileFrame.minX + rect.minX,
                y: tileFrame.minY + rect.minY,
                width: rect.width, height: rect.height)
            switch members[index] {
            case .app(let app):
                actions.onLaunch(app, windowRect)
            case .settings:
                openSettings(from: windowRect)
            }
            return
        }
        openFolder()
    }

    /// A folder's tile at its shown size: at rest
    /// the one tile; resizing, the from/to levels'
    /// tiles each laid out at their own size and
    /// stretched (non-uniformly) to the live frame,
    /// crossfading under blur, the outer clip's
    /// radius interpolating between the levels'.
    @ViewBuilder
    private func folderTileContent(_ folder: LCHomeFolder,
                                   members: [LCHomeFolderMember],
                                   shown: CGSize) -> some View {
        if let session = resizeSession,
           session.itemID == "folder:\(folder.id)" {
            let radius = interpolatedCornerRadius(session)
            ZStack(alignment: .topLeading) {
                if let to = session.toLevel {
                    folderTileLayer(folder, members: members, level: to,
                                    shown: shown)
                }
                folderTileLayer(folder, members: members,
                                level: session.fromLevel, shown: shown)
                    .opacity(1 - session.progress)
            }
            .frame(width: shown.width, height: shown.height,
                   alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: radius,
                                        style: .continuous))
        } else {
            LCHomeFolderTile(
                members: members, iconSize: shown.width,
                tileHeight: shown.height,
                darkModeIcon: darkModeIcon,
                isLarge: folder.size >= 2,
                isEditMode: isEditMode,
                isSettingsHidden: isSettingsIconHidden)
        }
    }

    private func folderTileLayer(_ folder: LCHomeFolder,
                                 members: [LCHomeFolderMember],
                                 level: Int,
                                 shown: CGSize) -> some View {
        let laidOut = tileSize(cols: level, rows: level)
        return LCHomeFolderTile(
            members: members, iconSize: laidOut.width,
            tileHeight: laidOut.height,
            darkModeIcon: darkModeIcon,
            isLarge: level >= 2,
            isEditMode: true)
            .frame(width: laidOut.width, height: laidOut.height)
            .scaleEffect(x: shown.width / max(laidOut.width, 1),
                         y: shown.height / max(laidOut.height, 1),
                         anchor: .topLeading)
            .frame(width: shown.width, height: shown.height,
                   alignment: .topLeading)
    }

    /// A widget standing on the desktop: its face,
    /// its name under it, the minus badge removing
    /// it and the corner arc resizing it in edit
    /// mode, as zc's widgets stand. A tap does
    /// nothing (zc's clock/calendar are faces, not
    /// doors); a long press offers edit/remove.
    private func widgetCell(_ widget: LCHomeWidget,
                            isJiggling: Bool,
                            iconCenter: CGPoint) -> some View {
        let span = widget.size >= 3 ? 4 : 2
        let tile = tileSize(cols: span,
                            rows: widget.size >= 4 ? 4 : 2)
        let item = LCHomeLayoutItem.widget(widget)
        let shown = liveTileSize(item) ?? tile
        let frameWidth = liveTileSize(item)?.width
            ?? cellWidth * CGFloat(span)
        // The face, its name, and over the face the
        // apps' own long-press host, as the folder
        // tile wears: the menu lifts the rounded
        // face itself, no square plate.
        let content = VStack(spacing: LCHomeDesign.labelSpacing) {
            widgetTileContent(widget, shown: shown)
                .overlay {
                    LCGridTileMenuHost(
                        tileSize: shown,
                        cornerRadius: min(shown.width, shown.height, 180)
                            * 0.17,
                        isEditMode: isEditMode,
                        menuDragItemID: "widget:\(widget.id)",
                        onMenuDragOffer: { itemID in
                            dragCoordinator.offerMenuDrag(
                                itemID: itemID, iconCenter: iconCenter)
                        },
                        pressDim: false,
                        onTap: {},
                        menuProvider: {
                            UIMenu(children: [
                                UIAction(title: "编辑主屏幕",
                                         image: UIImage(systemName: "pencil")) { _ in
                                    onEnterEditModeAfterMenu()
                                },
                                UIAction(title: "移除小组件",
                                         image: UIImage(systemName: "minus.circle"),
                                         attributes: .destructive) { _ in
                                    withAnimation(LCHomeDesign.reflow) {
                                        layoutStore.removeWidget(widgetID: widget.id)
                                    }
                                },
                            ])
                        })
                    .frame(width: shown.width, height: shown.height)
                }
            Text(widget.title)
                .font(.system(size: LCHomeDesign.labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: LCHomeDesign.labelShadow, radius: LCHomeDesign.labelShadowRadius, y: 1)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: LCHomeDesign.labelLineHeight, alignment: .top)
        }
        .accessibilityLabel(Text(widget.title))

        return content
        .overlay(alignment: .topLeading) {
            if isEditMode {
                Button {
                    withAnimation(LCHomeDesign.reflow) {
                        layoutStore.removeWidget(widgetID: widget.id)
                    }
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: LCHomeDesign.minusBadgeSize * 0.5, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: LCHomeDesign.minusBadgeSize, height: LCHomeDesign.minusBadgeSize)
                        .background(Color(white: 0.85), in: Circle())
                        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                .allowsHitTesting(resizeSession?.itemID != item.id)
                .offset(x: (frameWidth - shown.width) / 2 - 8,
                        y: -8)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
                .accessibilityLabel(Text("移除小组件"))
            }
        }
        .overlay(alignment: .topLeading) {
            if isEditMode {
                resizeArc(item: item, shown: shown, frameWidth: frameWidth)
            }
        }
        .lcHomeJiggle(isActive: isJiggling, seed: lcHomeStableSeed(widget.id),
                      tileHeight: shown.height)
    }

    /// A widget's face at its shown size, morphing
    /// between levels while resizing exactly as the
    /// folder tile does; the faces themselves are
    /// unchanged, laid out at each level's size.
    @ViewBuilder
    private func widgetTileContent(_ widget: LCHomeWidget,
                                   shown: CGSize) -> some View {
        if let session = resizeSession,
           session.itemID == "widget:\(widget.id)" {
            let radius = interpolatedCornerRadius(session)
            ZStack(alignment: .topLeading) {
                if let to = session.toLevel {
                    widgetFaceLayer(widget, level: to, shown: shown)
                        .blur(radius: LCHomeDesign.resizeBlur
                              * (1 - session.progress), opaque: false)
                }
                widgetFaceLayer(widget, level: session.fromLevel,
                                shown: shown)
                    .blur(radius: LCHomeDesign.resizeBlur
                          * session.progress, opaque: false)
                    .opacity(1 - session.progress)
            }
            .frame(width: shown.width, height: shown.height,
                   alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: radius,
                                        style: .continuous))
        } else if widget.isClock {
            LCHomeClockFace(size: shown)
        } else {
            LCHomeCalendarFace(size: shown)
        }
    }

    private func widgetFaceLayer(_ widget: LCHomeWidget, level: Int,
                                 shown: CGSize) -> some View {
        let span = levelSpan(item: .widget(widget), level: level)
        let laidOut = tileSize(cols: span.cols, rows: span.rows)
        return Group {
            if widget.isClock {
                LCHomeClockFace(size: laidOut)
            } else {
                LCHomeCalendarFace(size: laidOut)
            }
        }
        .frame(width: laidOut.width, height: laidOut.height)
        .scaleEffect(x: shown.width / max(laidOut.width, 1),
                     y: shown.height / max(laidOut.height, 1),
                     anchor: .topLeading)
        .frame(width: shown.width, height: shown.height,
               alignment: .topLeading)
    }

    // MARK: Resizing (edit mode)

    /// The levels an item resizes through, or nil
    /// for one that does not resize.
    private func resizeLevels(_ item: LCHomeLayoutItem) -> [Int]? {
        switch item {
        case .folder: return [1, 2]
        case .widget: return [2, 3, 4]
        case .app, .settings, .empty: return nil
        }
    }

    private func itemLevel(_ item: LCHomeLayoutItem) -> Int {
        switch item {
        case .folder(let folder): return folder.size >= 2 ? 2 : 1
        case .widget(let widget): return min(max(widget.size, 2), 4)
        case .app, .settings, .empty: return 1
        }
    }

    private func levelSpan(item: LCHomeLayoutItem, level: Int)
        -> (cols: Int, rows: Int) {
        switch item {
        case .folder:
            return (level, level)
        case .widget:
            return level >= 4 ? (4, 4) : level >= 3 ? (4, 2) : (2, 2)
        case .app, .settings, .empty:
            return (1, 1)
        }
    }

    private func itemWithLevel(_ item: LCHomeLayoutItem,
                               _ level: Int) -> LCHomeLayoutItem {
        switch item {
        case .folder(var folder):
            folder.size = level
            return .folder(folder)
        case .widget(var widget):
            widget.size = level
            return .widget(widget)
        case .app, .settings, .empty:
            return item
        }
    }

    private func tileSize(item: LCHomeLayoutItem, level: Int) -> CGSize {
        let span = levelSpan(item: item, level: level)
        return tileSize(cols: span.cols, rows: span.rows)
    }

    private func tileCornerRadius(item: LCHomeLayoutItem,
                                  level: Int) -> CGFloat {
        let tile = tileSize(item: item, level: level)
        switch item {
        case .folder:
            return level >= 2
                ? tile.width * 0.17
                : layout.iconSize * LCHomeDesign.iconCornerFraction
        case .widget:
            return min(tile.width, tile.height, 180) * 0.17
        case .app, .settings, .empty:
            return layout.iconSize * LCHomeDesign.iconCornerFraction
        }
    }

    private func interpolatedCornerRadius(
        _ session: LCHomeTileResize) -> CGFloat {
        guard let item = snapshot.itemByID[session.itemID] else {
            return session.cornerRadius
        }
        let from = tileCornerRadius(item: item, level: session.fromLevel)
        guard let to = session.toLevel else { return from }
        let target = tileCornerRadius(item: item, level: to)
        return from + (target - from) * session.progress
    }

    /// The live tile size while `item` resizes.
    private func liveTileSize(_ item: LCHomeLayoutItem) -> CGSize? {
        guard let resizeSession, resizeSession.itemID == item.id else {
            return nil
        }
        return resizeSession.frame.size
    }

    /// An item's tile frame at a level in the
    /// preview packing: where it stands, or where
    /// the room level settles it.
    private func tileFrame(item: LCHomeLayoutItem, level: Int,
                           anchors: [String: Int]) -> CGRect {
        let anchor = anchors[item.id]
            ?? snapshot.indexByID[item.id]
            ?? 0
        let span = levelSpan(item: item, level: level)
        let tile = tileSize(cols: span.cols, rows: span.rows)
        var center = blockIconCenter(anchor: anchor, cols: span.cols,
                                     rows: span.rows, page: currentPage)
        // A page is a screen wide, not four cells:
        // the wrap term used columns * cellWidth,
        // which is narrower than the screen by the
        // side padding, so a tile previewed across
        // the boundary landed short of its slot.
        center.x += CGFloat(anchor / perPage - currentPage)
            * screenSize.width
        // The tile's own frame: its top is the
        // block's top (the anchor row's icon top),
        // not the cell's — the label room below the
        // tile is not part of it.
        return CGRect(x: center.x - tile.width / 2,
                      y: center.y - tile.height / 2,
                      width: tile.width, height: tile.height)
    }

    /// Edit mode's corner arc over a tile, anchored
    /// to the shown (live) tile.
    private func resizeArc(item: LCHomeLayoutItem,
                           shown: CGSize, frameWidth: CGFloat)
        -> some View {
        LCHomeResizeArc(
            tileSize: shown,
            cornerRadius: tileCornerRadius(
                item: item,
                level: resizeSession?.itemID == item.id
                    ? resizeSession!.roomLevel : itemLevel(item)),
            onChange: { finger, start in
                resizeChanged(item: item, finger: finger, start: start)
            },
            onEnd: { resizeEnded(itemID: item.id) },
            onCancel: { resizeCancelled(itemID: item.id) },
            onTouch: { hoverBox.arcTouchedAt = Date() })
            .offset(x: (frameWidth - shown.width) / 2, y: 0)
    }

    /// The arc dragged: the session follows the
    /// finger under the tracking spring; when the
    /// room level changes the neighbours reflow
    /// under theirs. Nothing is written until the
    /// settle lands. One resize at a time, and
    /// never under a move drag.
    private func resizeChanged(item: LCHomeLayoutItem,
                               finger: CGPoint, start: CGPoint) {
        guard isEditMode, !dragCoordinator.isDragging,
              let levels = resizeLevels(item) else { return }
        if let resizeSession,
           resizeSession.itemID != item.id || resizeSession.isSettling {
            return
        }
        if resizeSession == nil {
            let frameSizes = Dictionary(uniqueKeysWithValues:
                levels.map { ($0, tileSize(item: item, level: $0)) })
            let frame = tileFrame(item: item, level: itemLevel(item),
                                  anchors: previewAnchorsByID())
            guard let session = LCHomeTileResize(
                itemID: item.id, level: itemLevel(item),
                levels: levels, frameSizes: frameSizes,
                frame: frame, start: start,
                cornerRadius: tileCornerRadius(
                    item: item, level: itemLevel(item))) else {
                return
            }
            resizeSession = session
        }
        guard var session = resizeSession else { return }
        let roomBefore = session.roomLevel
        session.follow(finger)
        if session.roomLevel != roomBefore {
            withAnimation(LCHomeDesign.resizeReflow) {
                resizeSession = session
            }
        } else {
            withAnimation(LCHomeDesign.resizeTracking) {
                resizeSession = session
            }
        }
    }

    /// The arc let go: settle at the room level in
    /// its packed place, and only once settled
    /// write that level to the layout.
    private func resizeEnded(itemID: String) {
        guard var session = resizeSession,
              session.itemID == itemID, !session.isSettling,
              let item = snapshot.itemByID[itemID] else { return }
        // A plain tap on the arc: the session stood
        // from touch-down but never headed anywhere,
        // so it simply goes — no settle, no lockout
        // of the next drag.
        if !session.isHeadingForLevel,
           session.roomLevel == session.originalLevel {
            resizeSession = nil
            return
        }
        let place = tileFrame(item: item, level: session.roomLevel,
                              anchors: previewAnchorsByID())
        session.settle(into: place)
        withAnimation(LCHomeDesign.resizeSettle) {
            resizeSession = session
        }
        hoverBox.resizeSettleWorkItem?.cancel()
        let work = DispatchWorkItem {
            guard let settled = resizeSession,
                  settled.itemID == itemID, settled.isSettling else {
                return
            }
            if settled.roomLevel != settled.originalLevel {
                switch item {
                case .folder(let folder):
                    layoutStore.setFolderSize(folderID: folder.id,
                                              size: settled.roomLevel)
                case .widget(let widget):
                    layoutStore.setWidgetSize(widgetID: widget.id,
                                              size: settled.roomLevel)
                case .app, .settings, .empty:
                    break
                }
            }
            resizeSession = nil
        }
        hoverBox.resizeSettleWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55,
                                      execute: work)
    }

    /// The resize called off: the tile returns to
    /// its level and place, neighbours back with
    /// it, and nothing is written.
    private func resizeCancelled(itemID: String) {
        guard let session = resizeSession,
              session.itemID == itemID, !session.isSettling else { return }
        withAnimation(LCHomeDesign.resizeReflow) {
            resizeSession = nil
        }
    }

    // MARK: Dragging (edit mode)

    private func slotCenter(index: Int, page: Int) -> CGPoint {
        let local = ((index % perPage) + perPage) % perPage
        let column = local % columns
        let row = local / columns
        return CGPoint(
            x: pagePadding + (CGFloat(column) + 0.5) * cellWidth,
            y: layout.firstRowTop + CGFloat(row) * layout.rowPitch + layout.iconSize / 2
        )
    }

    /// A cell's centre at a slot: the icon centre
    /// slotCenter gives, shifted down by the label
    /// room below the icon, since placement positions
    /// the whole cell (icon over label).
    private func cellCenter(index: Int, page: Int) -> CGPoint {
        let icon = slotCenter(index: index, page: page)
        return CGPoint(x: icon.x,
                       y: icon.y - layout.iconSize / 2 + cellHeight / 2)
    }

    /// A tile's drawn size: its columns wide less
    /// the cell slack, and an icon tall plus a
    /// cell width per extra row — the tile is as
    /// tall as it is wide per cell, as the
    /// reference screenshot's clock stands, not a
    /// row pitch (which carries the label room) per
    /// row. A 1x1 tile is the icon size.
    private func tileSize(cols: Int, rows: Int) -> CGSize {
        CGSize(
            width: cols > 1
                ? CGFloat(cols) * cellWidth - (cellWidth - layout.iconSize)
                : layout.iconSize,
            height: layout.iconSize
                + CGFloat(max(rows - 1, 0)) * cellWidth)
    }

    /// The placement centre of an item anchored at
    /// `anchor`: the anchor cell's centre shifted
    /// half a block right and down, so the whole
    /// cell (tile over label) stands over its block.
    private func blockCellCenter(anchor: Int, cols: Int, rows: Int,
                                 page: Int) -> CGPoint {
        var center = cellCenter(index: anchor, page: page)
        center.x += cellWidth * CGFloat(cols - 1) / 2
        // The cell is the tile over its label, so its
        // centre sits half the tile's extra height
        // below the anchor cell's — a cell width per
        // extra row, matching tileSize.
        center.y += cellWidth * CGFloat(rows - 1) / 2
        return center
    }

    /// The tile centre of an item anchored at
    /// `anchor` (the judgement centre): the anchor
    /// icon's centre shifted half the tile's extra
    /// width and height, so the tile's top is the
    /// block's top.
    private func blockIconCenter(anchor: Int, cols: Int, rows: Int,
                                 page: Int) -> CGPoint {
        var center = slotCenter(index: anchor, page: page)
        center.x += cellWidth * CGFloat(cols - 1) / 2
        center.y += cellWidth * CGFloat(rows - 1) / 2
        return center
    }

    /// Where an icon actually shows right now: the
    /// icon centre of its preview position, which
    /// the make-way preview may have shifted a
    /// column from its slot. Pickup and landing
    /// measure this; the hover judgement reads the
    /// same preview order through nearestSpot.
    private func visualCenter(index: Int, page: Int,
                              dragIndex: Int? = nil) -> CGPoint {
        let cell = previewCellCenter(index: index, page: page)
        let item = index < items.count ? items[index] : nil
        let cols = item?.spanCols ?? 1
        let rows = item?.spanRows ?? 1
        let tile = tileSize(cols: cols, rows: rows)
        let cellH = tile.height + LCHomeDesign.labelSpacing
            + LCHomeDesign.labelLineHeight
        return CGPoint(x: cell.x,
                       y: cell.y - cellH / 2 + tile.height / 2)
    }

    /// The layout as the drag preview shows it, old
    /// zc's drag.preview: the dragged icon moved to
    /// the standing hover place (inserted there when
    /// it comes from the Dock or out of a folder), the
    /// neighbours shifted around it -- the same order
    /// previewSlotIndex renders, as a list the
    /// judgement can read a place from. No hover yet
    /// (a Dock or menu drag just picked up) shows the
    /// layout as it stands.
    ///
    /// A hover that names an empty slot -- the empty
    /// at that place among the others -- previews
    /// the landing in it, not an insertion beside
    /// it: a desktop drag trades places with the
    /// empty, a Dock or let-out drag consumes it,
    /// and in both the neighbours stand still.
    /// That is exactly what the commit writes
    /// (swapWithEmpty / moveFromDock's fill /
    /// placeFromFolder), so the drop itself moves
    /// nobody. Previewing an insertion there while
    /// the commit swapped (or filled) was the
    /// landing jump: the chain that had made room
    /// snapped back as the finger lifted. The gap
    /// before an empty slot and the empty slot
    /// itself are the same landing, which is what
    /// a free-placement gap means.
    ///
    /// `placeOverride` previews a hover other than
    /// the standing one: the drop recomputes its
    /// hover from the finger (a quick drop beats
    /// the reflow delay), and its landing anchor
    /// must pack that preview, not the standing
    /// one the neighbours last showed.
    private func previewItems(draggingID: String,
                              at placeOverride: Int? = nil)
        -> [LCHomeLayoutItem] {
        var preview = items
        guard let hoverIndex = placeOverride ?? hoverIndex else {
            return preview
        }
        // A hover past the others' count is a free
        // slot in the sparse tail of the last page
        // (dropIndex): the excess over count + 1 is
        // how many empty slots pad the order out to
        // the chosen slot (the +1 keeps a pad of
        // zero — the slot right after the last —
        // on this path too, neighbours still).
        // The preview pads the same empties in, so
        // the neighbours stand still and the dragged
        // icon's preview anchor is the chosen slot —
        // exactly what the commit writes.
        let othersCount = dragCoordinator.source == .desktop
            ? items.filter { $0.id != draggingID }.count : items.count
        if hoverIndex > othersCount {
            let dragged = dragCoordinator.source == .desktop
                ? items.first { $0.id == draggingID }
                : snapshot.itemByID[draggingID]
                    ?? memberID(forItemID: draggingID)
                        .map { LCHomeFolder.memberItem($0) }
            guard let dragged else { return preview }
            // A desktop drag leaves an empty where it
            // stood, as a swap with an empty does: the
            // neighbours keep their slots in the
            // preview and in the commit alike.
            var padded = dragCoordinator.source == .desktop
                ? items.map {
                    $0.id == draggingID ? .empty("free-origin") : $0
                  }
                : items
            for index in 0..<(hoverIndex - othersCount - 1) {
                padded.append(.empty("free-pad-\(index)"))
            }
            padded.append(dragged)
            return padded
        }
        let place = min(max(hoverIndex, 0), preview.count)
        if dragCoordinator.source == .desktop,
           let dragIndex = snapshot.indexByID[draggingID],
           dragIndex < preview.count {
            let others = preview.filter { $0.id != draggingID }
            if place < others.count, others[place].isEmpty,
               let emptyIndex = snapshot.indexByID[others[place].id],
               emptyIndex < preview.count {
                preview.swapAt(dragIndex, emptyIndex)
            } else {
                let dragged = preview.remove(at: dragIndex)
                preview.insert(dragged, at: min(place, preview.count))
            }
        } else if dragCoordinator.source == .dock
                    || (dragCoordinator.source.folderID != nil
                        && folderLetOut) {
            guard let dragged = snapshot.itemByID[draggingID]
                ?? memberID(forItemID: draggingID)
                    .map({ LCHomeFolder.memberItem($0) })
            else { return preview }
            if place < preview.count, preview[place].isEmpty {
                preview[place] = dragged
            } else {
                preview.insert(dragged, at: place)
            }
        }
        return preview
    }

    /// The empty slot a hover names, if any: the
    /// empty at that place among the others (a
    /// desktop drag's others leave the dragged icon
    /// out; a Dock or let-out drag's are the whole
    /// desktop). The commit lands in it by identity
    /// -- see previewItems.
    private func hoverEmptyID(draggingID: String, hover: Int) -> String? {
        let others = dragCoordinator.source == .desktop
            ? items.filter { $0.id != draggingID } : items
        guard hover >= 0, hover < others.count,
              others[hover].isEmpty else { return nil }
        return others[hover].id
    }

    /// The point a dragged item is judged by, old
    /// zc's gridPoint: its centre for a 1x1 icon,
    /// the centre of its top-left cell for a block
    /// (a widget, a large folder). Judging a block
    /// by its centre made the make-way start a
    /// half-block early -- dragging the clock a
    /// finger's width right already read as over
    /// the neighbour and shuffled it, where zc's
    /// neighbours stand until the block's leading
    /// cell actually reaches them (the zc video's
    /// clock drags: Duolingo and 番茄小说 never
    /// move). A folder candidate is never judged
    /// for a block drag (folders and widgets fold
    /// into nothing), so this changes no merge
    /// judgement; a 1x1 drag is judged where it
    /// always was.
    private func judgementLocation(_ location: CGPoint,
                                   draggingID: String) -> CGPoint {
        let dragged = snapshot.itemByID[draggingID]
        let cols = dragged?.spanCols ?? 1
        let rows = dragged?.spanRows ?? 1
        guard cols > 1 || rows > 1 else { return location }
        return CGPoint(
            x: location.x - cellWidth * CGFloat(cols - 1) / 2,
            y: location.y - cellWidth * CGFloat(rows - 1) / 2)
    }

    /// The grid slot nearest a point on the page
    /// showing, clamped to the page: old zc's
    /// HomeMetrics.gridIndex(nearest:).
    private func nearestSlot(at location: CGPoint) -> Int {
        let first = slotCenter(index: currentPage * perPage,
                               page: currentPage)
        let column = min(max(Int(((location.x - first.x)
                                  / cellWidth).rounded()), 0),
                         columns - 1)
        let row = min(max(Int(((location.y - first.y)
                               / layout.rowPitch).rounded()), 0),
                      rows - 1)
        return currentPage * perPage + row * columns + column
    }

    /// The icon at the grid place nearest `location`
    /// in the preview, old zc's pageIcon(near:in:)
    /// with HomeMetrics.gridIndex(nearest:): the
    /// nearest column and row, clamped to the page,
    /// and the preview item covering that place, with
    /// its centre as it shows. Nil when the place is
    /// free (past the preview's last icon on the
    /// page). Both judgements below read this one
    /// spot, as zc's mergeCandidate and dropSlot do,
    /// so the icon the finger is over for a folder
    /// is the icon it would land beside -- never two
    /// different neighbours from two searches.
    /// One nearest-spot judgement, computed once per
    /// finger move and shared by the candidate, drop
    /// and diagnostics readings of it.
    typealias NearestSpot = (item: LCHomeLayoutItem,
                             previewIndex: Int, center: CGPoint)

    private func nearestSpot(at location: CGPoint,
                             draggingID: String) -> NearestSpot? {
        let slot = nearestSlot(at: location)
        let column = (slot % perPage) % columns
        let row = (slot % perPage) / columns
        let preview = previewItems(draggingID: draggingID)
        let packed = lcHomePack(items: preview, columns: columns,
                                rows: rows)
        // The preview item whose block covers the
        // nearest cell: a 2x2 folder or widget is
        // the spot from any of its four cells, with
        // its block centre as the judged centre.
        for (index, item) in preview.enumerated() {
            let anchor = packed.anchors[index]
            guard anchor / perPage == currentPage else { continue }
            let anchorColumn = (anchor % perPage) % columns
            let anchorRow = (anchor % perPage) / columns
            if column >= anchorColumn, column < anchorColumn + item.spanCols,
               row >= anchorRow, row < anchorRow + item.spanRows {
                return (item, index,
                        blockIconCenter(anchor: anchor, cols: item.spanCols,
                                        rows: item.spanRows,
                                        page: currentPage))
            }
        }
        return nil
    }

    /// Whether the dragged icon's centre is over the
    /// spot icon itself rather than beside it, old
    /// zc's isOverIcon: within mergeZone of an icon's
    /// size of its centre, across and down.
    private func isOverIcon(_ center: CGPoint,
                            at location: CGPoint,
                            item: LCHomeLayoutItem? = nil,
                            scale: CGFloat = 1) -> Bool {
        // A multi-cell target's middle is its whole
        // block less a margin, so holding over the
        // large folder anywhere near its centre
        // folds in.
        let cols = item?.spanCols ?? 1
        let rows = item?.spanRows ?? 1
        let reachX = (cols > 1
            ? cellWidth * CGFloat(cols) * 0.4
            : layout.iconSize * CGFloat(LCHomeDesign.mergeZone)) * scale
        let reachY = (rows > 1
            ? layout.rowPitch * CGFloat(rows) * 0.4
            : layout.iconSize * CGFloat(LCHomeDesign.mergeZone)) * scale
        return abs(location.x - center.x) <= reachX
            && abs(location.y - center.y) <= reachY
    }

    /// The place a drop would land, old zc's
    /// dropSlot / slot(beside:) ported: beside the
    /// nearest preview icon, left of its centre
    /// landing before it and right of it after it,
    /// where before/after are the spot's place among
    /// the others (the dragged icon removed) and
    /// that plus one -- final indices, so a same-page
    /// drag from the left reads "before the right
    /// neighbour" as its own place and the neighbour
    /// stands still for the hold. Over the spot's
    /// middle with the standing hover already beside
    /// it, the hover stands rather than swapping
    /// sides as the finger wavers. The dragged icon's
    /// own preview place lands back in it. An empty
    /// slot is landed in, whichever half of it the
    /// finger is over (see previewItems), and a free
    /// cell -- a packing hole, or past the page's
    /// icons -- inserts before the first other whose
    /// packed anchor lies past the finger's slot, so
    /// the icon lands in the hole it was dropped in
    /// instead of at the page's end. Held over a
    /// block, or holding one, the two trade places
    /// by origin side (old zc's slot(beside:) widget
    /// rule): the x-sign rule flipped the target
    /// before/after as the finger crossed a block's
    /// centre, resetting the reflow beat each time,
    /// so the neighbours waited, then jumped.
    ///
    /// One retained deviation from zc's plain x-sign
    /// rule: outside the spot's merge row band, a
    /// mergeable spot keeps the origin-side insert,
    /// so a slow approach from above or below does
    /// not slide the aimed-at icon away 110ms before
    /// the finger reaches its middle (zc dodges
    /// there; sim/folder_drag_sim.py slow_down). A
    /// spot that cannot take a folder (Settings) and
    /// a drag that cannot fold (Settings, a folder)
    /// keep the plain beside rule: there is no hold
    /// to protect.
    private func dropIndex(at location: CGPoint, draggingID: String,
                           spot: NearestSpot?) -> Int {
        let others = dragCoordinator.source == .desktop
            ? items.filter { $0.id != draggingID }
            : items
        guard let spot else {
            // By packed anchor, not by count: a page
            // with a block or empties on it has fewer
            // items than slots, and reading the page
            // start as an index into the others put
            // the landing a span's width of places
            // from the finger (past the next page's
            // head, on a page held open by empties).
            let fingerSlot = nearestSlot(at: location)
            let packed = lcHomePack(items: others, columns: columns,
                                    rows: rows)
            if let place = packed.anchors.firstIndex(
                where: { $0 > fingerSlot }) {
                return place
            }
            // The sparse tail of the last page: no
            // item — and no empty — stands at or past
            // the finger's slot, so there is nothing
            // to insert beside. Returning the end
            // landed the icon right after the last
            // one whatever row the finger chose, which
            // is why a second page's lower rows would
            // not take a free placement while its top
            // rows (and a full first page, empties and
            // all) would. Instead the hover encodes
            // the empty slots that pad the order out
            // to the finger's slot: others.count + 1
            // plus the pad, which previewItems and
            // the commit both read. A block keeps the
            // plain end: its anchor must sit on an
            // even column, so it cannot take an
            // arbitrary slot anyway.
            let dragged = snapshot.itemByID[draggingID]
            guard (dragged?.spanCols ?? 1) == 1,
                  (dragged?.spanRows ?? 1) == 1 else {
                return others.count
            }
            // The pad is worked out against the
            // standing order — a desktop drag's origin
            // held by an empty — so no neighbour's
            // anchor moves. A slot the pad cannot
            // reach exactly (the origin itself stands
            // past it) keeps the plain end.
            let standing = dragCoordinator.source == .desktop
                ? items.map {
                    $0.id == draggingID ? .empty("free-origin") : $0
                  }
                : others
            let standingPacked = lcHomePack(items: standing,
                                            columns: columns, rows: rows)
            guard let pad = freeSlotPad(
                others: standing, anchors: standingPacked.anchors,
                fingerSlot: fingerSlot) else {
                return others.count
            }
            return others.count + 1 + pad
        }
        if spot.item.id == draggingID {
            // The standing hover is the place the
            // preview already shows it in. Its
            // preview index reads the same for an
            // insertion, but not for an empty-slot
            // swap, where the dragged icon stands in
            // the empty's slot while the hover names
            // the empty among the others: returning
            // the preview index there re-armed the
            // reflow to a plain insertion and the
            // neighbours jumped a beat after settling.
            return hoverIndex ?? min(spot.previewIndex, others.count)
        }
        guard let index = others.firstIndex(
            where: { $0.id == spot.item.id }) else {
            return min(spot.previewIndex, others.count)
        }
        let before = index
        let after = index + 1
        if spot.item.isEmpty {
            return before
        }
        let dragged = snapshot.itemByID[draggingID]
        if (dragged?.spanCols ?? 1) > 1 || (dragged?.spanRows ?? 1) > 1
            || spot.item.spanCols > 1 || spot.item.spanRows > 1,
           let dragIndex = snapshot.indexByID[draggingID] {
            return dragIndex <= index ? after : before
        }
        if isOverIcon(spot.center, at: location, item: spot.item),
           let hoverIndex, hoverIndex == before || hoverIndex == after {
            return hoverIndex
        }
        let reach = spot.item.spanRows > 1
            ? layout.rowPitch * CGFloat(spot.item.spanRows) * 0.4
            : layout.iconSize * CGFloat(LCHomeDesign.mergeZone)
        let spotMergeable = spot.item.appID != nil
            || spot.item.folder != nil
        let draggedMergeable =
            snapshot.itemByID[draggingID]?.appID != nil
            || dragCoordinator.source.folderID != nil
        if spotMergeable, draggedMergeable,
           abs(location.y - spot.center.y) > reach {
            let dragIndex = snapshot.indexByID[draggingID]
            let fromLeft = dragIndex.map { $0 <= index } ?? false
            return fromLeft ? before : after
        }
        // Deadband around the spot centre: while the
        // standing hover is one side of this spot,
        // crossing the centre by a tremor does not
        // flip the insertion side.
        if let hoverIndex, hoverIndex == before || hoverIndex == after,
           abs(location.x - spot.center.x) <= layout.iconSize * 0.5 {
            return hoverIndex
        }
        return location.x < spot.center.x ? before : after
    }

    /// How many empty slots pad the others' order
    /// out so a 1x1 icon appended after them anchors
    /// exactly at `fingerSlot`: simulated against
    /// the packing (a single takes the first free
    /// cell after the last single, wrapping to the
    /// next page's first cell past a page's last
    /// row), so holes beside a block at the tail
    /// are filled by the pad first and the icon
    /// still lands on the chosen slot.
    private func freeSlotPad(others: [LCHomeLayoutItem],
                             anchors: [Int],
                             fingerSlot: Int) -> Int? {
        var occupied = Set<Int>()
        var lastSingle = -1
        for (index, item) in others.enumerated()
        where index < anchors.count {
            let anchor = anchors[index]
            for dy in 0..<min(item.spanRows, rows) {
                for dx in 0..<min(item.spanCols, columns) {
                    occupied.insert(anchor + dy * columns + dx)
                }
            }
            if item.spanCols == 1, item.spanRows == 1 {
                lastSingle = anchor
            }
        }
        func nextSingle() -> Int {
            var anchor = lastSingle + 1
            while true {
                let local = ((anchor % perPage) + perPage) % perPage
                let column = local % columns
                let row = local / columns
                if row > rows - 1 {
                    anchor += columns - column
                    continue
                }
                if occupied.contains(anchor) {
                    anchor += 1
                    continue
                }
                return anchor
            }
        }
        var pad = 0
        while nextSingle() < fingerSlot, pad <= perPage * 2 {
            let anchor = nextSingle()
            occupied.insert(anchor)
            lastSingle = anchor
            pad += 1
        }
        // Exactly reachable, or not at all: a pad
        // that overshoots the chosen slot would land
        // the icon somewhere the finger never chose.
        return nextSingle() == fingerSlot ? pad : nil
    }

    /// The preview's packed anchors by item id:
    /// the preview order (previewItems) packed the
    /// same way the standing layout packs, so a
    /// neighbour making room travels to its packed
    /// place around a 2x2 block instead of shifting
    /// one slot into it. Standing still (no drag,
    /// no hover yet, landing) the preview is the
    /// layout as it stands -- and while a folder
    /// candidate is held the hover stands frozen
    /// (scheduleReflow refuses to move it), so the
    /// target stays where the finger sees it. Over
    /// the Dock, or on the fresh page past the
    /// last, a desktop icon's preview is the
    /// desktop without it: the neighbours close
    /// its gap while it hovers there, as old zc's
    /// preview (the layout moving it to the Dock
    /// slot) shows, instead of closing all at once
    /// under the drop.
    private func previewAnchorsByID() -> [String: Int] {
        // Resizing: the neighbours pack around the
        // room level, as the drag preview packs
        // around the hover. The live tile itself
        // stands at its live frame, not its anchor.
        if let resizeSession {
            let preview = items.map {
                $0.id == resizeSession.itemID
                    ? itemWithLevel($0, resizeSession.roomLevel) : $0
            }
            let packed = lcHomePack(items: preview, columns: columns,
                                    rows: rows)
            return Dictionary(uniqueKeysWithValues:
                zip(preview.map { $0.id }, packed.anchors))
        }
        guard dragCoordinator.isDragging,
              dragCoordinator.landing == nil,
              let draggingID = dragCoordinator.draggingItemID else {
            return Dictionary(uniqueKeysWithValues:
                zip(items.map { $0.id }, snapshot.anchors))
        }
        if dragCoordinator.source == .desktop,
           dragCoordinator.dockHoverIndex != nil
            || (showsExtraPage
                && currentPage == normalPageCount) {
            let preview = items.filter { $0.id != draggingID }
            let packed = lcHomePack(items: preview, columns: columns,
                                    rows: rows)
            return Dictionary(uniqueKeysWithValues:
                zip(preview.map { $0.id }, packed.anchors))
        }
        guard dragCoordinator.dockHoverIndex == nil,
              hoverIndex != nil else {
            return Dictionary(uniqueKeysWithValues:
                zip(items.map { $0.id }, snapshot.anchors))
        }
        let preview = previewItems(draggingID: draggingID)
        let packed = lcHomePack(items: preview, columns: columns,
                                rows: rows)
        return Dictionary(uniqueKeysWithValues:
            zip(preview.map { $0.id }, packed.anchors))
    }

    /// Where placement puts a cell: its preview
    /// anchor's block centre. A preview across the
    /// page boundary reads as sliding off the
    /// page's edge (the wrap term), as the offset
    /// rendering did.
    private func previewCellCenter(index: Int, page: Int,
                                   previewAnchors: [String: Int]? = nil)
        -> CGPoint {
        let item = index < items.count ? items[index] : nil
        let anchor = item.flatMap {
            (previewAnchors ?? previewAnchorsByID())[$0.id]
        } ?? (index < snapshot.anchors.count
              ? snapshot.anchors[index] : index)
        var center = blockCellCenter(anchor: anchor,
                                     cols: item?.spanCols ?? 1,
                                     rows: item?.spanRows ?? 1,
                                     page: page)
        let wrap = anchor / perPage - page
        center.x += CGFloat(wrap) * screenSize.width
        return center
    }

    /// Picking an icon up feeds the shared drag; the
    /// hover math runs in updateDragHover as the
    /// finger moves, and the drop resolves when it
    /// lifts. The Dock's icons feed the same drag
    /// from LCAppListView.
    /// Whether a touch starts in a resizable tile's
    /// bottom-right arc square (the arc's hit area,
    /// corner radius + outset from each edge).
    private func isResizeArcTouch(item: LCHomeLayoutItem,
                                  location: CGPoint) -> Bool {
        guard isEditMode, resizeLevels(item) != nil else { return false }
        let frame = tileFrame(item: item, level: itemLevel(item),
                              anchors: previewAnchorsByID())
        let outset = LCHomeDesign.resizeHandleHitOutset
        let reach = tileCornerRadius(item: item,
                                     level: itemLevel(item)) + outset
        return location.x >= frame.maxX - reach
            && location.x <= frame.maxX + outset
            && location.y >= frame.maxY - reach
            && location.y <= frame.maxY + outset
    }

    private func dragGesture(item: LCHomeLayoutItem, index: Int, page: Int) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .updating($dragTouchActive) { _, active, _ in
                active = true
            }
            .onChanged { value in
                // A touch that starts on the resize arc
                // belongs to the arc (its gesture is
                // simultaneous so it hears it too); the
                // move drag never picks the tile up
                // under it, however fast the pull.
                if dragCoordinator.draggingItemID != item.id,
                   isResizeArcTouch(item: item,
                                    location: value.startLocation) {
                    return
                }
                if dragCoordinator.draggingItemID != item.id {
                    // The preview starts as the layout
                    // stands (old zc's drag target =
                    // origin, preview = layout), so the
                    // first hover judgement's hysteresis
                    // reference is the icon's own place,
                    // not an empty hover the first reflow
                    // timer has to fill in.
                    withAnimation(LCHomeDesign.reflow) {
                        hoverIndex = index
                    }
                    pendingHoverIndex = nil
                    reflowWorkItem?.cancel()
                    reflowWorkItem = nil
                    dragCoordinator.begin(itemID: item.id, source: .desktop,
                                          location: value.location,
                                          iconCenter: visualCenter(index: index, page: page))
                    updateDragHover(at: dragCoordinator.location)
                } else {
                    dragCoordinator.update(location: value.location)
                    queueDragHover(at: dragCoordinator.location)
                }
            }
            .onEnded { value in
                dragEndedNormally = true
                dragCoordinator.end(location: value.location)
            }
    }

    /// What the dragged icon hovers, from the finger's
    /// place: inside the open folder, the folder slot
    /// it would land in (held outside the panel, the
    /// folder lets it out); on the desktop, the Dock
    /// (its rect, a little grown, so dropping near it
    /// counts), a folder candidate (the middle of
    /// another desktop icon, held), a screen edge
    /// (held, it turns the page), or otherwise the
    /// slot it would land in.
    /// Hover judgement coalesced to once per
    /// runloop turn: the ghost publishes first and
    /// renders, the packing/candidate math runs
    /// after, with the latest place only. Running
    /// it inline in every onChanged taxed the very
    /// frame the ghost had to move in -- the icon
    /// trailed the finger whenever judgement and
    /// rendering landed in the same beat.
    private func queueDragHover(at location: CGPoint) {
        hoverBox.queuedHoverLocation = location
        guard !hoverBox.hoverQueued else { return }
        hoverBox.hoverQueued = true
        DispatchQueue.main.async {
            hoverBox.hoverQueued = false
            if let place = hoverBox.queuedHoverLocation {
                hoverBox.queuedHoverLocation = nil
                updateDragHover(at: place)
            }
        }
    }

    private func updateDragHover(at location: CGPoint) {
        // A dropped icon in flight hovers nothing:
        // its landing is already resolved.
        guard dragCoordinator.landing == nil,
              let draggingID = dragCoordinator.draggingItemID else { return }
        // An entered folder belongs to a desktop /
        // Dock drag only. A folder drag picking up
        // mid-flight of the drop that committed into
        // the entered folder supersedes its cleanup,
        // so the stale entered state goes here.
        if dragCoordinator.source.folderID != nil, dragEnteredFolderID != nil {
            dragEnteredFolderID = nil
        }
        let desktopItem = snapshot.itemByID[draggingID]
        // An icon picked up inside a folder lives in
        // that folder, not in items, until let out.
        // Settings folds like an app, so the judgement
        // reads members, not apps alone.
        let draggingMemberID = desktopItem.flatMap { memberID(of: $0) }
            ?? (dragCoordinator.source.folderID != nil
                ? memberID(forItemID: draggingID)
                : nil)
        let isDockable = desktopItem?.isDockable ?? (draggingMemberID != nil)

        // Inside the open folder — picked up in it,
        // or carried into it by the hover-open: its
        // icons make room at the hovered slot (after
        // the same reflow delay the desktop waits),
        // and held with its centre past the centred
        // block's edge (folderContainsDrag) for
        // folderLeaveDelay, the folder shrinks back
        // into its tile and lets the icon out onto
        // the desktop; moving back inside cancels
        // the beat. Judged once settled — mid-zoom
        // the finger may legitimately stand outside
        // the block it is zooming to (over the tile)
        // — and the settle itself rechecks
        // (checkFolderLeaveAfterSettle), so an icon
        // held outside through the zoom still lets
        // out a beat after it lands.
        let insideFolderID = dragCoordinator.source.folderID
            ?? (folderLetOut ? nil : dragEnteredFolderID)
        if let insideFolderID, !folderLetOut {
            if folderContainsDrag(location) {
                if folderLeaveWorkItem != nil {
                    folderLeaveWorkItem?.cancel()
                    folderLeaveWorkItem = nil
                }
                scheduleFolderHover(
                    to: folderSlotIndex(at: location,
                                        folderID: insideFolderID))
            } else if folderLeaveWorkItem == nil, folderSettled {
                let work = DispatchWorkItem { letOutOfFolder() }
                folderLeaveWorkItem = work
                DispatchQueue.main.asyncAfter(
                    deadline: .now() + LCHomeDesign.folderLeaveDelay, execute: work)
            }
            if dragCoordinator.dockHoverIndex != nil {
                dragCoordinator.dockHoverIndex = nil
            }
            setFolderCandidate(nil)
            setEdgeDirection(0)
            reportDiagnostics(at: location, dropIndex: folderHoverIndex)
            return
        }

        // The Dock first: over it, nothing else
        // hovers. No haptic as the gap moves along
        // the Dock — the Dock is not special, and
        // sliding between desktop slots ticks
        // nothing either (the merge and page-turn
        // ticks stay: those are events, not places).
        if isDockable, let dockIndex = dockHoverIndex(at: location) {
            if dragCoordinator.dockHoverIndex != dockIndex {
                // Under the reflow spring: entering the
                // Dock closes the icon's desktop gap in
                // the preview (previewAnchorsByID), and
                // the neighbours travel there instead
                // of snapping. The standing hoverIndex
                // is kept, not cleared: carried back
                // onto the desktop, the preview resumes
                // where it stood until the reflow beat
                // moves it, instead of reopening the
                // origin gap and closing it again.
                withAnimation(LCHomeDesign.reflow) {
                    dragCoordinator.dockHoverIndex = dockIndex
                }
            }
            if pendingHoverIndex != nil { pendingHoverIndex = nil }
            if reflowWorkItem != nil {
                reflowWorkItem?.cancel()
                reflowWorkItem = nil
            }
            setFolderCandidate(nil)
            setEdgeDirection(0)
            reportDiagnostics(at: location, dropIndex: nil)
            return
        }
        if dragCoordinator.dockHoverIndex != nil {
            withAnimation(LCHomeDesign.reflow) {
                dragCoordinator.dockHoverIndex = nil
            }
        }

        // A screen edge, held, turns the page — past
        // the last desktop page it makes a new one.
        // Only over the desktop itself, not down by
        // the Dock or the pill.
        let dockTop = layout.dockRect(screenSize: screenSize).minY
        if location.y < dockTop - 30 {
            if location.x < CGFloat(LCHomeDesign.pageTurnEdge), currentPage > 0 {
                setEdgeDirection(-1)
            } else if location.x > screenSize.width - CGFloat(LCHomeDesign.pageTurnEdge),
                      currentPage < normalPageCount,
                      !(showsExtraPage && currentPage == normalPageCount) {
                setEdgeDirection(1)
            } else {
                setEdgeDirection(0)
            }
        } else {
            setEdgeDirection(0)
        }

        // A folder forms over the middle of another
        // icon on this page. The folder that just let
        // the icon out does not take it straight back:
        // it is blocked until the finger moves off it.
        // Judged once for this move: the candidate,
        // the drop slot and the diagnostics all read
        // the same spot. Each used to search (and
        // re-pack the preview) for itself, three
        // times a move. The spot and the drop slot
        // are judged by the dragged item's judgement
        // point (a block's top-left cell, old zc's
        // gridPoint); the candidate keeps the icon
        // centre, which for the 1x1 apps that can
        // fold is the same point.
        let judged = judgementLocation(location, draggingID: draggingID)
        let spot = currentPage < normalPageCount
            ? nearestSpot(at: judged, draggingID: draggingID) : nil
        var candidate: String?
        if draggingMemberID != nil,
           dragCoordinator.source == .desktop
               || dragCoordinator.source == .dock || folderLetOut,
           currentPage < normalPageCount {
            candidate = mergeCandidate(at: location, draggingID: draggingID,
                                       spot: spot)
        }
        // The blocked folder does not take the icon
        // straight back (old zc's blockedMerge check:
        // candidate != blockedMerge clears the block).
        // The folder id must be unwrapped before the
        // comparison: comparing the optional directly
        // read nil == nil for every app candidate
        // while nothing was blocked, and nulled them
        // all -- run#21's diagnostics showed cand=-
        // with the ghost centred on the target icon,
        // and only folder candidates ever survived.
        if let candidateID = candidate,
           let blockedMergeFolderID,
           snapshot.itemByID[candidateID]?.folder?.id
               == blockedMergeFolderID {
            candidate = nil
        } else if blockedMergeFolderID != nil {
            blockedMergeFolderID = nil
        }
        setFolderCandidate(candidate)

        // The slot it would land in, made room for
        // after a beat — and not at all while a folder
        // candidate is held. On a hidden-apps page
        // there is no desktop slot: the preview used
        // to make room at the desktop's end (invisible
        // behind the hidden page) and the drop
        // committed there, so an icon carried over a
        // hidden page landed somewhere the finger
        // never showed. No hover there now, and the
        // drop returns the icon where it came from —
        // the Dock hover above still takes it, as the
        // Dock shows over every page. The fresh page
        // past the last keeps its end-of-desktop
        // preview: that page is the drop's own.
        let onExtraPage = showsExtraPage
            && currentPage == normalPageCount
        if currentPage >= normalPageCount, !onExtraPage {
            if pendingHoverIndex != nil { pendingHoverIndex = nil }
            reflowWorkItem?.cancel()
            reflowWorkItem = nil
            if hoverIndex != nil {
                withAnimation(LCHomeDesign.reflow) {
                    hoverIndex = nil
                }
            }
            reportDiagnostics(at: location, dropIndex: nil, spot: spot)
            return
        }
        let drop = currentPage < normalPageCount
            ? dropIndex(at: judged, draggingID: draggingID, spot: spot)
            : items.count
        scheduleReflow(to: drop)
        reportDiagnostics(at: location, dropIndex: drop, spot: spot)
    }

    /// The diagnostics readout for this hover, written
    /// only while Settings' toggle is on: the judged
    /// centre, the candidate/preview/target stage, the
    /// standing and pending hover, and the drop index
    /// just computed -- plus, on a second line, the
    /// nearest preview spot with its signed distance
    /// and each candidate condition as a boolean, so
    /// one screenshot tells a coordinate offset from
    /// a judgement bug from a condition that never
    /// held (run#21's cand=- at a centred ghost was
    /// the last of those, and the old line could not
    /// show it).
    private func reportDiagnostics(at location: CGPoint, dropIndex: Int?,
                                   spot precomputedSpot: NearestSpot? = nil) {
        guard dragCoordinator.diagnosticsEnabled else { return }
        func num(_ value: CGFloat) -> String {
            String(format: "%.0f", Double(value))
        }
        func opt(_ value: Int?) -> String {
            value.map { "\($0)" } ?? "-"
        }
        func bit(_ value: Bool) -> String { value ? "1" : "0" }
        let source: String
        switch dragCoordinator.source {
        case .desktop: source = "desktop"
        case .dock: source = "dock"
        case .folder: source = folderLetOut ? "letout" : "folder"
        }
        let draggingID = dragCoordinator.draggingItemID ?? "-"
        let draggedApp = snapshot.itemByID[draggingID]?.appID != nil
            || dragCoordinator.source.folderID != nil
        let sourceOK = dragCoordinator.source == .desktop
            || dragCoordinator.source == .dock || folderLetOut
        let pageOK = currentPage < normalPageCount
        let spot = precomputedSpot
            ?? nearestSpot(at: location, draggingID: draggingID)
        let spotMergeable = spot.map {
            $0.item.appID != nil || $0.item.folder != nil
        } ?? false
        let over = spot.map { isOverIcon($0.center, at: location, item: $0.item) }
            ?? false
        let blockedHit = spot.flatMap { $0.item.folder?.id } != nil
            && spot?.item.folder?.id == blockedMergeFolderID
        let near = spot.map {
            "\($0.item.id)@\(num(location.x - $0.center.x)),"
                + "\(num(location.y - $0.center.y))"
        } ?? "-"
        dragCoordinator.diagnostics.set(
            "drag \(num(location.x)),\(num(location.y)) src=\(source) "
            + "page=\(currentPage) cand=\(dragCoordinator.folderCandidateID ?? "-") "
            + "prev=\(dragCoordinator.folderPreviewID ?? "-") "
            + "tgt=\(dragCoordinator.folderTargetID ?? "-") "
            + "hover=\(opt(hoverIndex)) pend=\(opt(pendingHoverIndex)) "
            + "drop=\(opt(dropIndex)) dock=\(opt(dragCoordinator.dockHoverIndex))\n"
            + "near=\(near) app=\(bit(draggedApp)) "
            + "srcOK=\(bit(sourceOK)) pageOK=\(bit(pageOK)) "
            + "mergeable=\(bit(spotMergeable)) over=\(bit(over)) "
            + "blocked=\(bit(blockedHit))")
    }

    /// The icon a dragged one is held over closely
    /// enough to fold into, old zc's mergeCandidate
    /// ported: the nearest preview spot alone, an
    /// app or a folder (Settings holds no folder in
    /// this layout, so it never candidates -- zc's
    /// folders hold Settings too, a model gap), with
    /// the dragged centre over its middle
    /// (isOverIcon). The spot's centre is where the
    /// icon shows in the preview, which the make-way
    /// shift may have moved a column from its slot;
    /// a candidate standing cancels the pending
    /// reflow and leaves the hover where it is
    /// (setFolderCandidate), so that centre cannot
    /// move under the finger while the merge timer
    /// runs -- zc's preview layout standing still
    /// for the same reason. No wider exit zone: zc
    /// has none, and moving off the middle cancels
    /// the merge back to a plain reorder.
    private func mergeCandidate(at location: CGPoint, draggingID: String,
                                spot: NearestSpot?) -> String? {
        guard let spot,
              spot.item.id != draggingID,
              spot.item.appID != nil || spot.item.isSettings
                || spot.item.folder != nil else {
            return nil
        }
        // Exit hysteresis: a standing candidate holds
        // until the finger leaves 1.4x the entry
        // zone, so boundary tremor does not freeze /
        // unfreeze the make-way repeatedly (the
        // neighbours walking, stopping, walking).
        let scale: CGFloat =
            dragCoordinator.folderCandidateID == spot.item.id ? 1.4 : 1
        guard isOverIcon(spot.center, at: location,
                         item: spot.item, scale: scale) else {
            return nil
        }
        return spot.item.id
    }

    /// Makes room for the dragged icon at `target`
    /// once it has hovered there a beat (old zc's
    /// scheduleReflow): passing over icons on the way
    /// somewhere else does not shuffle them, and the
    /// icon being aimed at does not dodge before the
    /// finger reaches its middle. Every target change
    /// waits the beat, the first hover included, as
    /// in old zc; a quick drop recomputes its place
    /// at release instead. While a folder candidate
    /// is held no room is made at all, and the
    /// preview stays as displayed.
    private func scheduleReflow(to target: Int) {
        guard dragCoordinator.folderCandidateID == nil else {
            // The preview is frozen as displayed while
            // a candidate stands; only the pending
            // make-way is dropped, once.
            if pendingHoverIndex != nil { pendingHoverIndex = nil }
            if reflowWorkItem != nil {
                reflowWorkItem?.cancel()
                reflowWorkItem = nil
            }
            return
        }
        guard target != pendingHoverIndex else { return }
        pendingHoverIndex = target
        reflowWorkItem?.cancel()
        reflowWorkItem = nil
        // Already standing there: no timer, and the
        // pending target stands as old zc's
        // pendingTarget does, so passing back over
        // the same place does not re-arm the beat.
        guard target != hoverIndex else { return }
        let work = DispatchWorkItem {
            if pendingHoverIndex == target, dragCoordinator.isDragging,
               dragCoordinator.folderCandidateID == nil {
                hoverBox.lastReflowCommitAt = Date()
                withAnimation(LCHomeDesign.reflow) {
                    hoverIndex = target
                }
            }
        }
        reflowWorkItem = work
        // Commit rate limit: at most one make-way
        // commit per 180ms, so a trembling boundary
        // cannot shuffle the chain back and forth.
        var delay = LCHomeDesign.reflowDelay
        if let last = hoverBox.lastReflowCommitAt {
            delay = max(delay, 0.18 - Date().timeIntervalSince(last))
        }
        DispatchQueue.main.asyncAfter(
            deadline: .now() + delay, execute: work)
    }

    /// Makes room inside the open folder at `target`
    /// once it has been hovered reflowDelay, the
    /// desktop's own beat: passing over slots on the
    /// way somewhere else does not shuffle the
    /// folder's icons. A drag's starting hover (its
    /// own slot in the folder, or the entered
    /// folder's end slot) is set at once by the
    /// caller; a quick drop recomputes its slot at
    /// release instead. Hysteresis lives in
    /// folderSlotIndex, which keeps the standing
    /// hover while the finger is in its middle.
    private func scheduleFolderHover(to target: Int) {
        guard target != pendingFolderHoverIndex else { return }
        pendingFolderHoverIndex = target
        folderReflowWorkItem?.cancel()
        folderReflowWorkItem = nil
        guard target != folderHoverIndex else {
            pendingFolderHoverIndex = nil
            return
        }
        let work = DispatchWorkItem {
            if pendingFolderHoverIndex == target,
               dragCoordinator.isDragging, !folderLetOut {
                withAnimation(LCHomeDesign.reflow) {
                    folderHoverIndex = target
                }
            }
        }
        folderReflowWorkItem = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + LCHomeDesign.reflowDelay, execute: work)
    }

    /// Sends the open folder back into its tile while
    /// the icon dragged out of it carries on over the
    /// desktop in edit mode (old zc's letOutOfFolder).
    /// The panel stays mounted, hidden once shrunk,
    /// because the drag gesture lives in it; the Dock
    /// and pill come back so the icon can land there.
    private func letOutOfFolder() {
        folderLeaveWorkItem = nil
        // The folder the icon was picked up in, or
        // the one it was carried into and not yet
        // committed to: both let it out the same
        // way, and the drop afterwards commits from
        // wherever the icon really stands (the
        // folder, the desktop, or the Dock).
        guard let openFolderID,
              dragCoordinator.source.folderID == openFolderID
                || dragEnteredFolderID == openFolderID,
              folderZoomedOut, !folderLetOut else { return }
        layoutStore.renameFolder(folderID: openFolderID, name: folderNameDraft)
        folderSettled = false
        folderLetOut = true
        folderPhase = .letOut
        blockedMergeFolderID = openFolderID
        withAnimation(LCHomeDesign.reflow) {
            folderHoverIndex = nil
            hoverIndex = nil
        }
        pendingFolderHoverIndex = nil
        folderReflowWorkItem?.cancel()
        folderReflowWorkItem = nil
        pendingHoverIndex = nil
        // The Dock, pill and tile come back only when
        // the shrink has landed (the work below), in
        // one short fade with the zoom minis fading
        // out — they used to return at the shrink's
        // start, under a panel still travelling home.
        onFolderOpenChanged(false)
        withAnimation(LCHomeDesign.folderZoom) {
            folderZoomedOut = false
        }
        folderZoomWorkItem?.cancel()
        let work = DispatchWorkItem {
            if folderLetOut, !folderZoomedOut {
                folderLetOutHidden = true
                folderTileHidden = false
            }
        }
        folderZoomWorkItem = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + 0.42,
            execute: work)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        updateDragHover(at: dragCoordinator.location)
    }

    /// The Dock slot under the finger, or nil away
    /// from the Dock. With room in the Dock it is an
    /// insertion index (a gap opens there); full, it
    /// is the slot the drop would swap with. An icon
    /// already in the Dock hovers insertion places
    /// among the others.
    private func dockHoverIndex(at location: CGPoint) -> Int? {
        let rect = layout.dockRect(screenSize: screenSize)
        let grown = rect.insetBy(dx: -12, dy: -28)
        guard grown.contains(location) else { return nil }
        let dockCount = layoutStore.dockItems.count
        let fromDock = dragCoordinator.source == .dock
        let full = !fromDock && dockCount >= LCHomeLayoutStore.dockCapacity
        let slotCount = full ? dockCount : max(dockCount + (fromDock ? 0 : 1), 1)
        let centers = layout.dockSlotCenters(screenSize: screenSize, count: slotCount)
        guard !centers.isEmpty else { return 0 }
        // Origin hysteresis, as on the desktop: held
        // over its own Dock slot's middle, the icon
        // lands back in it instead of reading as
        // beside itself and swapping.
        if fromDock,
           let origin = layoutStore.dockItems.firstIndex(
               where: { $0.id == dragCoordinator.draggingItemID }),
           origin < centers.count {
            let reach = layout.iconSize * CGFloat(LCHomeDesign.mergeZone)
            if abs(location.x - centers[origin].x) <= reach,
               abs(location.y - centers[origin].y) <= reach {
                return origin
            }
        }
        if full {
            return centers.indices.min { abs(centers[$0].x - location.x) < abs(centers[$1].x - location.x) }
        }
        // Insertion: past a slot's center means after it.
        var index = 0
        for center in centers where location.x > center.x {
            index += 1
        }
        return min(index, fromDock ? max(dockCount - 1, 0) : dockCount)
    }

    /// A hold over an icon: the candidate takes hold
    /// at once (the neighbors stop yielding where
    /// they stand), and held there
    /// mergeDelay the folder forms behind it — glass
    /// grown, target shrunk in it — and letting go
    /// then makes or joins the folder (old zc's
    /// scheduleMerge). Moving off the icon cancels
    /// back to a plain reorder. Small movements
    /// within the same candidate do not restart the
    /// timer: the finger resting is never still.
    private func setFolderCandidate(_ candidate: String?) {
        guard candidate != dragCoordinator.folderCandidateID else { return }
        if candidate != nil {
            // Freeze the preview exactly as displayed:
            // cancel only the pending reflow, and leave
            // hoverIndex standing, so the target stays
            // at the seen centre mergeCandidate judged.
            // Resetting hoverIndex home here slid the
            // target a column away from the finger the
            // moment a candidate took hold, the judged
            // centre jumped with it, and the candidate
            // died as the finger chased it — the pair
            // (seen-centre judgement, frozen preview)
            // is what keeps the hold stable, and
            // scheduleReflow refusing to move hoverIndex
            // while a candidate stands keeps it frozen.
            if pendingHoverIndex != nil { pendingHoverIndex = nil }
            if reflowWorkItem != nil {
                reflowWorkItem?.cancel()
                reflowWorkItem = nil
            }
        }
        dragCoordinator.folderCandidateID = candidate
        if dragCoordinator.folderTargetID != nil {
            // Clearing an armed target: the merge
            // glass shrinks away under its own curve.
            // Every other candidate change renders
            // nothing, so it opens no transaction —
            // one here restarted the neighbours'
            // springs for a state no cell draws.
            withAnimation(LCHomeDesign.mergeHighlight) {
                dragCoordinator.folderPreviewID = nil
                dragCoordinator.folderTargetID = nil
            }
        } else {
            dragCoordinator.folderPreviewID = nil
            dragCoordinator.folderTargetID = nil
        }
        folderMergeWorkItem?.cancel()
        folderMergeWorkItem = nil
        folderHoverOpenWorkItem?.cancel()
        folderHoverOpenWorkItem = nil
        guard let candidate else { return }
        let work = DispatchWorkItem {
            if dragCoordinator.folderCandidateID == candidate,
               dragCoordinator.isDragging {
                withAnimation(LCHomeDesign.mergeHighlight) {
                    dragCoordinator.folderPreviewID = candidate
                    dragCoordinator.folderTargetID = candidate
                }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                scheduleFolderHoverOpen(candidate: candidate)
            }
        }
        folderMergeWorkItem = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + LCHomeDesign.mergeDelay, execute: work)
    }

    /// Held over an existing folder past its merge
    /// target folderHoverOpenDelay more, the folder
    /// opens under the drag (zc's timing) so the
    /// icon can be placed inside without letting
    /// go. A new folder (an app target) never opens
    /// this way: letting go still makes it, as
    /// before. Nor does a second folder open for a
    /// drag that came out of an open one — that
    /// panel is the one mounted, shrunk home in the
    /// let-out, so the hover stays a plain merge
    /// target. The one exception is the entered
    /// folder itself after a let-out: held over it
    /// again, it reopens around the icon.
    private func scheduleFolderHoverOpen(candidate: String) {
        guard let folder = snapshot.itemByID[candidate]?.folder,
              dragCoordinator.source.folderID == nil,
              openFolderID == nil
                || (dragEnteredFolderID == folder.id && folderLetOut)
        else { return }
        folderHoverOpenWorkItem?.cancel()
        let work = DispatchWorkItem {
            if dragCoordinator.folderTargetID == candidate,
               dragCoordinator.isDragging {
                enterFolderDuringDrag(folderID: folder.id)
            }
        }
        folderHoverOpenWorkItem = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + LCHomeDesign.folderHoverOpenDelay,
            execute: work)
    }

    /// The hover-open itself: the panel zooms out
    /// of the folder's tile with the dragged icon
    /// as a preview slot at the folder's end, its
    /// hover starting there. The layout is not
    /// touched — the icon still stands where it was
    /// picked up (desktop or Dock) until the drop
    /// commits it inside, lets it out, or leaves it
    /// where it was. The desktop preview and merge
    /// state clear behind the panel, so the
    /// neighbors settle back under the backdrop.
    private func enterFolderDuringDrag(folderID: String) {
        guard let folder = layoutStore.folder(withID: folderID),
              let draggingID = dragCoordinator.draggingItemID,
              let draggedMemberID = memberID(forItemID: draggingID),
              !folder.appIDs.contains(draggedMemberID),
              dragCoordinator.source.folderID == nil,
              openFolderID == nil
                || (dragEnteredFolderID == folderID && folderLetOut)
        else { return }
        folderHoverOpenWorkItem = nil
        folderMergeWorkItem?.cancel()
        folderMergeWorkItem = nil
        dragCoordinator.folderCandidateID = nil
        dragCoordinator.folderPreviewID = nil
        dragCoordinator.folderTargetID = nil
        pendingHoverIndex = nil
        reflowWorkItem?.cancel()
        reflowWorkItem = nil
        setEdgeDirection(0)
        dragEnteredFolderID = folderID
        // The preview slot at the folder's end is
        // where the icon starts inside.
        withAnimation(LCHomeDesign.reflow) {
            folderHoverIndex = folder.appIDs.count
        }
        pendingFolderHoverIndex = nil
        folderReflowWorkItem?.cancel()
        folderReflowWorkItem = nil
        folderLeaveWorkItem?.cancel()
        folderLeaveWorkItem = nil
        withAnimation(LCHomeDesign.reflow) {
            hoverIndex = nil
            if dragCoordinator.dockHoverIndex != nil {
                dragCoordinator.dockHoverIndex = nil
            }
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        openFolder(folder, editing: isEditMode)
    }

    /// Holding the dragged icon at a screen edge
    /// turns the page after a beat, and keeps turning
    /// while it stays there. Past the last desktop
    /// page, the turn makes the fresh page the icon
    /// can be dropped on.
    private func setEdgeDirection(_ direction: Int) {
        guard direction != edgeDirection else { return }
        edgeDirection = direction
        edgeWorkItem?.cancel()
        edgeWorkItem = nil
        guard direction != 0 else { return }
        let work = DispatchWorkItem {
            guard dragCoordinator.isDragging, edgeDirection == direction else { return }
            if direction > 0, currentPage == normalPageCount - 1 {
                showsExtraPage = true
            }
            let target = min(max(currentPage + direction, 0), normalPageCount)
            guard target != currentPage else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onPagingChanged(true)
            // The hover was worked out against the
            // page leaving: clear it (and any pending
            // reflow / merge candidate from that
            // page) so the recompute below starts
            // from the finger's place on the new
            // page, not a stale slot on the old one.
            withAnimation(LCHomeDesign.reflow) { hoverIndex = nil }
            pendingHoverIndex = nil
            reflowWorkItem?.cancel()
            reflowWorkItem = nil
            setFolderCandidate(nil)
            withAnimation(LCHomeDesign.pageSettle) {
                currentPage = target
                pagingModel.update(
                    offset: -CGFloat(target) * screenSize.width,
                    progress: Double(target))
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                onPagingChanged(false)
            }
            // Still at the edge: turn again after
            // another beat, so one hold can cross
            // several pages.
            edgeDirection = 0
            updateDragHover(at: dragCoordinator.location)
        }
        edgeWorkItem = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + LCHomeDesign.pageTurnDelay, execute: work)
    }

    /// The finger lifted: land the icon where it
    /// hovers — in the open folder, the Dock, a
    /// folder, the fresh page, or a desktop slot —
    /// or put it back if it was let go over neither
    /// (the pill, the Dock with a folder in hand).
    /// An icon let out of a folder lands on the
    /// desktop still in edit mode, the folder shrunk
    /// home behind it; a folder newly made by the
    /// drop opens, as on iOS and in old zc.
    private func resolveDrop() {
        // Judge the finger's last place before
        // resolving, if its hover was still queued.
        if let place = hoverBox.queuedHoverLocation {
            hoverBox.queuedHoverLocation = nil
            updateDragHover(at: place)
        }
        guard let draggingID = dragCoordinator.draggingItemID else { return }
        let location = dragCoordinator.dropLocation
        let source = dragCoordinator.source
        let dockIndex = dragCoordinator.dockHoverIndex
        var folderTarget = dragCoordinator.folderTargetID
        let dockTop = layout.dockRect(screenSize: screenSize).minY
        // Unless a folder target (or the Dock) takes
        // the drop, the landing place is always
        // recomputed from where the finger let go:
        // the standing hover is only dropIndex's
        // hysteresis reference. A quick drop beats
        // the reflow delay, and a hover left standing
        // from before a page turn or a fast carry
        // would land the icon a slot from the finger.
        let judged = judgementLocation(location, draggingID: draggingID)
        let hover = (dockIndex == nil && folderTarget == nil
                     && currentPage < normalPageCount
                     && location.y < dockTop - 10)
            ? dropIndex(at: judged, draggingID: draggingID,
                        spot: nearestSpot(at: judged,
                                          draggingID: draggingID))
            : nil
        // The empty slot this drop lands in, if the
        // hover names one (see previewItems): the
        // commit trades with it or consumes it by
        // identity, and the neighbours do not move.
        let emptyTargetID = hover.flatMap {
            hoverEmptyID(draggingID: draggingID, hover: $0)
        }
        // A free slot in the sparse tail of the last
        // page (dropIndex): the hover past the
        // others' count encodes the empty slots that
        // pad the order out to the chosen slot. The
        // commit pads the same empties in, so the
        // icon stands on the row the finger chose on
        // every page, neighbours unmoved.
        let othersCount = source == .desktop
            ? items.filter { $0.id != draggingID }.count : items.count
        let freeSlotPadCount: Int? = hover.flatMap {
            $0 > othersCount ? $0 - othersCount - 1 : nil
        }
        let onExtraPage = showsExtraPage && currentPage == normalPageCount
        let sourceFolderID = source.folderID
        // A target that no longer stands, or the very
        // folder the icon was let out of, is no merge
        // target: dropping back onto its own folder
        // used to remove the icon from it first
        // (dissolving it at one app) and then drop
        // onto the folder that no longer existed.
        // Cleared, the drop takes the let-out path
        // below — nothing lands, the ghost flies back
        // into the tile and the folder reopens around
        // it, as a cancel does.
        if let folderTargetID = folderTarget,
           snapshot.itemByID[folderTargetID] == nil
            || (folderLetOut
                && snapshot.itemByID[folderTargetID]?.folder?.id
                    == sourceFolderID) {
            folderTarget = nil
        }
        let draggedMemberID = snapshot.itemByID[draggingID]
            .flatMap { memberID(of: $0) }
            ?? (sourceFolderID != nil
                ? memberID(forItemID: draggingID)
                : nil)
        // A folder made from two single icons opens
        // for naming once the ghost lands; joining an
        // existing folder does not.
        let targetWasSingle = folderTarget.flatMap { target in
            snapshot.itemByID[target]
        }.map { $0.appID != nil || $0.isSettings } ?? false
        var madeFolderID: String?
        var landed = false

        // Dropped inside the folder it came from —
        // including beside the content before the
        // folder let it out, where it stays in (old
        // zc): it lands at the hovered place in the
        // folder, the ghost flying to that slot. One
        // transaction for the whole landing: the
        // hover rewritten to the recomputed slot,
        // the layout committed, the hover cleared
        // and the flight begun, so the neighbours
        // travel once from the preview they showed
        // to the order the commit wrote.
        if let sourceFolderID, !folderLetOut, let draggedMemberID {
            let count = layoutStore.folder(withID: sourceFolderID)?.appIDs.count ?? 1
            let slot = min(folderSlotIndex(at: location, folderID: sourceFolderID),
                           max(count - 1, 0))
            withAnimation(LCHomeDesign.reflow) {
                folderHoverIndex = slot
                layoutStore.moveInFolder(
                    appID: draggedMemberID, folderID: sourceFolderID,
                    toIndex: slot)
                finishDrop(center: folderSlotCenter(index: slot,
                                                    scrolled: true))
            }
            return
        }

        // Dropped in a folder opened under the drag:
        // inside the folder's content it commits at
        // the slot the finger is over (recomputed
        // here, the hover only its hysteresis
        // reference), the folder staying open around
        // it as on iOS. Let go outside it before the
        // folder let it out, the drop is empty: the
        // folder shrinks home and the icon flies
        // back to where it was picked up, its layout
        // place never having moved. The same
        // folderContainsDrag the hover judgement
        // reads decides inside, and each way out is
        // one reflow transaction, as above.
        if let enteredFolderID = dragEnteredFolderID, !folderLetOut,
           let draggedMemberID {
            guard folderContainsDrag(location) else {
                withAnimation(LCHomeDesign.reflow) {
                    dragEnteredFolderID = nil
                    // The chrome returns when the
                    // shrink lands (closeFolder), not
                    // at its start.
                    closeFolder()
                    finishDrop(center: dragCoordinator.originCenter)
                }
                return
            }
            let count = layoutStore.folder(withID: enteredFolderID)?
                .appIDs.count ?? 0
            let slot = min(max(folderSlotIndex(at: location,
                                               folderID: enteredFolderID), 0),
                           count)
            withAnimation(LCHomeDesign.reflow) {
                folderHoverIndex = slot
                if layoutStore.insertMember(
                    draggedMemberID, intoFolder: enteredFolderID, at: slot) {
                    // The entered state stands through
                    // the flight so the committed cell
                    // stays hidden until the ghost
                    // arrives, then clears; the folder
                    // stays open.
                    finishDrop(center: folderSlotCenter(index: slot,
                                                        scrolled: true)) {
                        if dragEnteredFolderID == enteredFolderID {
                            dragEnteredFolderID = nil
                        }
                    }
                } else {
                    dragEnteredFolderID = nil
                    closeFolder()
                    finishDrop(center: dragCoordinator.originCenter)
                }
            }
            return
        }

        // Where the ghost flies, worked out before the
        // layout commits (the commit shifts the very
        // indices this reads): the slot centre it
        // lands in, the Dock slot's centre, or the
        // folder tile it shrinks into. Let go over
        // nothing, it flies back to where it was
        // picked up — or into the folder that let it
        // out, which then opens again around it.
        // Let out of its folder, the icon is not on
        // the desktop yet: hover names a gap in the
        // preview (neighbors from hover on shifted
        // one slot), and the commit first inserts
        // the icon after its folder, shifting every
        // later place by one. So the landing is
        // worked out from the item the gap stands
        // before, by id, not from the raw hover
        // index: the final place is that item's
        // place once the icon is on the desktop,
        // less one when the icon's inserted place
        // is before it (move removes before it
        // inserts). Past the last item the final
        // place is the desktop's end, one past the
        // pre-commit count. The ghost flies to that
        // final index's slot, and the commit below
        // recomputes the same index by id.
        let letOutTargetID: String? = (sourceFolderID != nil && folderLetOut)
            ? hover.flatMap { $0 < items.count ? items[$0].id : nil }
            : nil
        let letOutFinalIndex: Int? = (sourceFolderID != nil && folderLetOut)
            ? hover.map { min(max($0, 0), items.count) }
            : nil
        var landingCenter = dragCoordinator.originCenter
        var intoFolder = false
        var intoDock = false
        if let dockIndex {
            let dockCount = layoutStore.dockItems.count
            let finalCount = dockCount
                + (source == .dock || dockCount >= LCHomeLayoutStore.dockCapacity ? 0 : 1)
            let centers = layout.dockSlotCenters(screenSize: screenSize,
                                                 count: max(finalCount, 1))
            landingCenter = centers[min(max(dockIndex, 0), centers.count - 1)]
            intoDock = true
        } else if let folderTarget, draggedMemberID != nil,
                  let targetIndex = snapshot.indexByID[folderTarget] {
            // The tile as it stands in the frozen
            // preview is the aim point (a large
            // folder's block centre included).
            landingCenter = visualCenter(index: targetIndex, page: currentPage)
            intoFolder = true
        } else if onExtraPage {
            // The first slot of the fresh page, which
            // is the page showing.
            landingCenter = slotCenter(index: currentPage * perPage,
                                       page: currentPage)
        } else if location.y < dockTop - 10, let hover {
            // The dragged item's packed place in the
            // preview order at the recomputed hover
            // is where it lands (its block centre for
            // a 2x2) -- the same order the commit
            // writes, so the ghost arrives where the
            // real icon stands. Reading the standing
            // preview's anchor instead flew a quick
            // drop's ghost to the slot the neighbours
            // last showed, and the icon popped at the
            // committed slot when the flight ended.
            let preview = previewItems(draggingID: draggingID, at: hover)
            let packed = lcHomePack(items: preview, columns: columns,
                                    rows: rows)
            if let place = preview.firstIndex(
                where: { $0.id == draggingID }) {
                let anchor = packed.anchors[place]
                let dragged = snapshot.itemByID[draggingID]
                landingCenter = blockIconCenter(
                    anchor: anchor, cols: dragged?.spanCols ?? 1,
                    rows: dragged?.spanRows ?? 1, page: currentPage)
                landingCenter.x += CGFloat(anchor / perPage - currentPage)
                    * screenSize.width
            }
        } else if let sourceFolderID, folderLetOut,
                  let folderIndex = snapshot.indexByID["folder:\(sourceFolderID)"] {
            landingCenter = visualCenter(index: folderIndex, page: currentPage)
            intoFolder = true
        }

        // Whether a landing takes it at all: let go
        // over nothing, a let-out icon goes back into
        // its folder untouched, so nothing is removed
        // from the folder before this is known.
        let willLand = dockIndex != nil
            || (folderTarget != nil && draggedMemberID != nil)
            || onExtraPage
            || (location.y < dockTop - 10 && hover != nil)
        var reopenFolderID: String?
        // One transaction for the whole landing: the
        // hover rewritten to the recomputed place,
        // the layout committed, the hover cleared
        // and the ghost's flight begun (finishDrop,
        // inside). Split across transactions, the
        // neighbours first travelled to an
        // intermediate layout — the standing preview
        // read against the committed items — then
        // again to the landing, which read as a
        // flash and a jump as the finger lifted. The
        // ghost's own flight curve is its implicit
        // drop animation on the landing value, so it
        // flies on drop while the neighbours reflow.
        withAnimation(LCHomeDesign.reflow) {
            // The preview the neighbours travel to is
            // the recomputed hover's, in the same
            // transaction as the commit that writes
            // that order: one spring from where they
            // stand to where they land, no intermediate
            // layout from the standing hover read
            // against the committed items.
            if dockIndex == nil, folderTarget == nil, let hover {
                hoverIndex = hover
            }
            // Let out of a folder, the icon first takes
            // its place on the desktop after the folder
            // (dissolving it if it is left with one app),
            // then lands wherever it was dropped, like
            // any desktop icon. Landing in an empty
            // slot is the exception: placeFromFolder
            // consumes the empty and rewrites the
            // folder in place, so no neighbour shifts.
            if willLand, let sourceFolderID, let draggedMemberID,
               (emptyTargetID == nil && freeSlotPadCount == nil)
                || dockIndex != nil
                || folderTarget != nil || onExtraPage {
                layoutStore.removeFromFolder(appID: draggedMemberID,
                                             folderID: sourceFolderID)
            }
            if let dockIndex {
                if source == .dock {
                    layoutStore.moveWithinDock(itemID: draggingID, toIndex: dockIndex)
                } else {
                    layoutStore.moveToDock(itemID: draggingID, at: dockIndex)
                }
                landed = true
            } else if let folderTarget, let draggedMemberID {
                madeFolderID = layoutStore.dropMember(draggedMemberID,
                                                   ontoItemID: folderTarget)
                landed = madeFolderID != nil
            } else if onExtraPage {
                layoutStore.moveToNewPage(itemID: draggingID, fromDock: source == .dock, perPage: perPage)
                landed = true
            } else if location.y < dockTop - 10, let hover {
                if let freeSlotPadCount {
                    // The sparse tail's free slot: pad
                    // the empties in and stand there,
                    // from whichever source.
                    if source == .dock {
                        landed = layoutStore.moveFromDockToFreeSlot(
                            itemID: draggingID, padCount: freeSlotPadCount)
                    } else if let sourceFolderID, folderLetOut,
                              let draggedMemberID {
                        landed = layoutStore.placeFromFolderToFreeSlot(
                            appID: draggedMemberID, folderID: sourceFolderID,
                            padCount: freeSlotPadCount)
                    } else {
                        landed = layoutStore.moveToFreeSlot(
                            itemID: draggingID, padCount: freeSlotPadCount)
                    }
                } else if source == .dock {
                    // Fills the empty slot when the
                    // hover names one, inserts beside
                    // an icon otherwise -- the preview
                    // showed the same.
                    layoutStore.moveFromDock(itemID: draggingID, toIndex: hover)
                    landed = true
                } else if let emptyTargetID, let sourceFolderID,
                          folderLetOut, let draggedMemberID {
                    landed = layoutStore.placeFromFolder(
                        appID: draggedMemberID, folderID: sourceFolderID,
                        ontoEmptyID: emptyTargetID)
                } else if let emptyTargetID, source == .desktop {
                    landed = layoutStore.swapWithEmpty(
                        itemID: draggingID, emptyID: emptyTargetID)
                } else if let letOutFinalIndex {
                    // Recomputed by target id against
                    // the layout as the let-out
                    // insertion left it (see above);
                    // the pre-commit final index is
                    // the fallback when the gap stood
                    // past the last item.
                    var target = letOutFinalIndex
                    if let letOutTargetID,
                       let targetPlace = layoutStore.items.firstIndex(
                           where: { $0.id == letOutTargetID }),
                       let dragPlace = layoutStore.items.firstIndex(
                           where: { $0.id == draggingID }) {
                        target = targetPlace - (dragPlace < targetPlace ? 1 : 0)
                    }
                    layoutStore.move(itemID: draggingID, toIndex: target)
                    landed = true
                } else {
                    layoutStore.move(itemID: draggingID, toIndex: hover)
                    landed = true
                }
            }
            // else: let go over nothing that takes it —
            // the icon simply stands where it was, and
            // the ghost flies back to it.
            if onExtraPage {
                // The drop made the page real (or the
                // icon went to the Dock instead):
                // either way the temporary page goes.
                // If no page was made, step back to
                // the last desktop page rather than
                // landing on a hidden-apps page. The
                // made-page case must not read
                // normalPageCount for that: it comes
                // from the snapshot the body last
                // built, which does not know the new
                // page yet, so the drop bounced
                // straight back to the page before.
                showsExtraPage = false
                let madePage = landed && dockIndex == nil
                    && folderTarget == nil
                if !madePage, currentPage >= normalPageCount {
                    currentPage = max(normalPageCount - 1, 0)
                    pagingModel.update(
                        offset: -CGFloat(currentPage) * screenSize.width,
                        progress: Double(currentPage))
                }
            }
            reopenFolderID = (sourceFolderID != nil && folderLetOut && !landed
                && layoutStore.folder(withID: sourceFolderID!) != nil)
                ? sourceFolderID : nil
            if folderLetOut, reopenFolderID == nil {
                // Landed (or the folder is gone): the
                // let-out folder closes for good now,
                // so its tile stands while the ghost
                // flies.
                closeLetOutFolder()
            }
            // The real icon stays hidden until the
            // ghost arrives. Only then does a folder
            // the drop just made open out of its tile
            // (ready to rename in edit mode), or the
            // folder that let the icon out open again
            // with it inside — opening either sooner
            // would zoom the folder out from under a
            // ghost still in the air.
            finishDrop(center: landingCenter, intoFolder: intoFolder,
                       intoDock: intoDock) {
                if reopenFolderID != nil {
                    folderLetOut = false
                    folderLetOutHidden = false
                    folderEditing = isEditMode
                    folderPhase = .opening
                    folderZoomFadingOut = false
                    withAnimation(LCHomeDesign.folderZoom) {
                        folderZoomedOut = true
                        folderTileHidden = true
                    }
                    onFolderOpenChanged(true)
                    folderZoomWorkItem?.cancel()
                    let work = DispatchWorkItem {
                        if folderZoomedOut {
                            folderSettled = true
                            folderPhase = .open
                        }
                    }
                    folderZoomWorkItem = work
                    DispatchQueue.main.asyncAfter(
                        deadline: .now() + LCHomeDesign.folderZoomSettledDelay,
                        execute: work)
                } else if targetWasSingle, let madeFolderID,
                          let folder = layoutStore.folder(withID: madeFolderID) {
                    openFolder(folder, editing: isEditMode)
                }
            }
        }
    }

    /// Ends a drag with the ghost's flight: hover
    /// state and timers go now, the ghost flies to
    /// `center` (shrinking into a folder, losing its
    /// name into the Dock), and when it arrives the
    /// real icon takes over in the same frame and
    /// `completion` runs. A new pickup mid-flight
    /// supersedes it — the generation check keeps
    /// this flight's timer from clearing that drag
    /// or running its completion. Opens no
    /// transaction of its own: the caller wraps the
    /// whole landing (hover rewrite, layout commit,
    /// this) in one reflow transaction, and the
    /// ghost's flight curve is its implicit drop
    /// animation on the landing value changing.
    private func finishDrop(center: CGPoint, intoFolder: Bool = false,
                            intoDock: Bool = false,
                            completion: (() -> Void)? = nil) {
        // The real icon takes over when the ghost
        // has all but arrived: a short flight is
        // done in 0.3s, a long one gets 0.45s, in
        // proportion between — a fixed timer either
        // cut long flights short or left the ghost
        // sitting on the landed icon.
        let flight = hypot(center.x - dragCoordinator.location.x,
                           center.y - dragCoordinator.location.y)
        let takeover = min(max(0.30 + Double(flight) / 1200, 0.30), 0.45)
        clearDragHoverState()
        dragCoordinator.beginLanding(center: center,
                                     intoFolder: intoFolder,
                                     intoDock: intoDock)
        let generation = dragCoordinator.landingGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + takeover) {
            if dragCoordinator.finishLanding(generation: generation) {
                completion?()
            }
        }
    }

    /// A drag called off (edit mode ending under it):
    /// the ghost flies back to where the icon was
    /// picked up and the icon takes over there, as a
    /// cancelled drop does. A flight already in the
    /// air is left to land.
    private func cancelDrag() {
        // One transaction, as a drop's landing: the
        // hover cleared and the flight home begun
        // together, so the neighbours travel once
        // back to the standing layout.
        withAnimation(LCHomeDesign.reflow) {
            clearDragHoverState()
            if showsExtraPage {
                showsExtraPage = false
                if currentPage >= normalPageCount {
                    currentPage = max(normalPageCount - 1, 0)
                    pagingModel.update(
                        offset: -CGFloat(currentPage) * screenSize.width,
                        progress: Double(currentPage))
                }
            }
            // A folder that let the icon out is
            // closed for good once the drag ends,
            // landed or cancelled (old zc's
            // finishDrop / cancelDrag). A folder
            // opened under the drag and not yet let
            // out shrinks home the same way: the
            // icon was never committed to it, so
            // cancelling leaves it exactly where it
            // was picked up.
            if folderLetOut {
                closeLetOutFolder()
            } else if dragEnteredFolderID != nil {
                dragEnteredFolderID = nil
                closeFolder()
            }
            if dragCoordinator.isDragging, dragCoordinator.landing == nil {
                finishDrop(center: dragCoordinator.originCenter)
            } else if dragCoordinator.landing == nil {
                dragCoordinator.clear()
            }
        }
    }

    private func clearDragHoverState() {
        folderMergeWorkItem?.cancel()
        folderHoverOpenWorkItem?.cancel()
        folderLeaveWorkItem?.cancel()
        reflowWorkItem?.cancel()
        folderReflowWorkItem?.cancel()
        edgeWorkItem?.cancel()
        folderMergeWorkItem = nil
        folderHoverOpenWorkItem = nil
        folderLeaveWorkItem = nil
        reflowWorkItem = nil
        folderReflowWorkItem = nil
        edgeWorkItem = nil
        edgeDirection = 0
        // No transaction of its own: every caller
        // (the drop exits, cancelDrag) already wraps
        // the landing in one, and a second nested
        // reflow here split the neighbours' travel
        // from the commit it belonged with.
        if hoverIndex != nil { hoverIndex = nil }
        if folderHoverIndex != nil { folderHoverIndex = nil }
        pendingHoverIndex = nil
        pendingFolderHoverIndex = nil
        blockedMergeFolderID = nil
        // dragEnteredFolderID is not hover state: it
        // stands through a committed drop's flight
        // (keeping the landed cell hidden) and is
        // cleared by that drop, by the let-out
        // close, or by a cancel.
    }

    private func closeLetOutFolder() {
        folderZoomWorkItem?.cancel()
        folderZoomWorkItem = nil
        dragEnteredFolderID = nil
        folderLetOut = false
        folderLetOutHidden = false
        folderZoomedOut = false
        folderSettled = false
        folderPhase = .closed
        folderTileHidden = false
        folderZoomFadingOut = false
        folderEditing = false
        setOpenFolder(nil)
        // If the drop landed before the shrink did,
        // the chrome is still away; it returns now.
        onFolderOpenChanged(false)
    }

    // MARK: Open folder

    /// Mounts/unmounts the panel only. The chrome
    /// (Dock, pill, status bar) is told separately,
    /// at the phase's timing: away with the zoom on
    /// open, back only once a shrink has landed.
    private func setOpenFolder(_ id: String?) {
        openFolderID = id
    }

    /// Opens a folder out of its tile, in edit mode
    /// too (old zc's openFolder): the panel mounts at
    /// the tile's frame and zooms out to the centred
    /// block, the backdrop and name fading in, each
    /// icon growing from its small place on the tile
    /// to its place in the grid. The tile and the
    /// Dock fade away in the zoom's own transaction.
    /// One opened again while it is still shrinking
    /// home comes back out.
    private func openFolder(_ folder: LCHomeFolder, editing: Bool = false) {
        folderNameDraft = folder.name
        folderEditing = editing || isEditMode
        folderLeaveWorkItem?.cancel()
        folderLeaveWorkItem = nil
        folderPhase = .opening
        folderZoomFadingOut = false
        hoverBox.folderScrollOffset = 0
        folderPage = 0
        folderFrozenCount = folder.appIDs.count
            + (dragEnteredFolderID == folder.id ? 1 : 0)
        if openFolderID != folder.id {
            folderSettled = false
            folderZoomedOut = false
            folderLetOut = false
            folderLetOutHidden = false
            // Hidden before the panel mounts: panel glass
            // at tile size over the still-visible tile
            // flashed double glass for one frame.
            folderTileHidden = true
            setOpenFolder(folder.id)
        } else {
            folderLetOut = false
            folderLetOutHidden = false
        }
        folderZoomWorkItem?.cancel()
        // Mounted at the tile first; the zoom starts
        // on the next runloop turn so it animates
        // from there instead of arriving already out.
        DispatchQueue.main.async {
            guard openFolderID == folder.id, !folderLetOut,
                  folderPhase == .opening else { return }
            withAnimation(LCHomeDesign.folderZoom) {
                folderZoomedOut = true
                folderTileHidden = true
            }
            onFolderOpenChanged(true)
            let work = DispatchWorkItem {
                if openFolderID == folder.id, folderZoomedOut {
                    folderSettled = true
                    folderPhase = .open
                    checkFolderLeaveAfterSettle()
                }
            }
            folderZoomWorkItem = work
            DispatchQueue.main.asyncAfter(
                deadline: .now() + LCHomeDesign.folderZoomSettledDelay,
                execute: work)
        }
    }

    /// The drag-out recheck at settle: an icon
    /// carried in by the hover-open and held outside
    /// the centred block while it zoomed (over its
    /// tile, say) was not judged against the block
    /// mid-zoom; once settled, held outside it, the
    /// leave beat arms as if it had just crossed.
    private func checkFolderLeaveAfterSettle() {
        guard let openFolderID, !folderLetOut,
              dragCoordinator.isDragging,
              dragCoordinator.source.folderID == openFolderID
                || dragEnteredFolderID == openFolderID,
              !folderContainsDrag(dragCoordinator.location),
              folderLeaveWorkItem == nil else { return }
        let work = DispatchWorkItem { letOutOfFolder() }
        folderLeaveWorkItem = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + LCHomeDesign.folderLeaveDelay,
            execute: work)
    }

    /// Sends the open folder back into its tile: the
    /// icons shrink home, the backdrop and name
    /// fade, and only once the shrink has landed do
    /// the tile and Dock fade back in while the zoom
    /// minis fade out over them; the panel unmounts
    /// after that fade. A name typed in the field is
    /// kept.
    private func closeFolder() {
        guard let openFolderID, !folderLetOut,
              folderZoomedOut || folderPhase == .opening else { return }
        layoutStore.renameFolder(folderID: openFolderID, name: folderNameDraft)
        folderSettled = false
        folderPhase = .closing
        // Closed before the zoom even started, there
        // is no shrink to wait out.
        // Restore overlaps the shrink's tail instead
        // of waiting out the full settle delay: the
        // tile and Dock used to pop in ~0.55s after
        // the desktop was already exposed.
        let shrinkDelay = folderZoomedOut ? 0.48 : 0.05
        onFolderOpenChanged(false)
        withAnimation(LCHomeDesign.folderZoom) {
            folderZoomedOut = false
        }
        folderZoomWorkItem?.cancel()
        let work = DispatchWorkItem {
            guard self.openFolderID == openFolderID, !folderZoomedOut,
                  folderPhase == .closing,
                  dragCoordinator.source.folderID != openFolderID else { return }
            folderEditing = false
            folderRenaming = false
            folderPhase = .closed
            // Tile appears at full opacity under the
            // fading minis: animating a Liquid Glass
            // tile's opacity loses its backdrop and
            // it renders black until alpha reaches 1.
            // Same-frame swap: minis have landed on
            // the tile, tile shows as panel unmounts.
            // The old overlap (tile at 0.27 under
            // still-shrinking minis + fade) flashed.
            folderZoomFadingOut = false
            folderTileHidden = false
            setOpenFolder(nil)
        }
        folderZoomWorkItem = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + shrinkDelay,
            execute: work)
    }

    // The open folder's geometry, one source for
    // the title, the grid, the slot math and the
    // drag-out judgement, App Library style: four
    // columns at the desktop's own pitch over a
    // blurred wallpaper, the whole block — title
    // over grid — centred on the screen as one
    // piece, the title left-aligned with the first
    // column. No panel: the content is the block.
    // It used to hang from the desktop's first row,
    // so a small folder sat at the top of an empty
    // screen; and the keyboard shrinking the
    // geometry reader scaled the whole desktop (the
    // caller ignores the keyboard safe area now, so
    // renaming moves nothing).
    /// The count the centred geometry is worked out
    /// for: frozen as the folder opened while a drag
    /// is in hand, so the block does not re-centre
    /// under the finger; live otherwise, so a drop
    /// that changes the count settles the block
    /// around its new height.
    private var folderGeometryCount: Int {
        if dragCoordinator.isDragging, let folderFrozenCount {
            return folderFrozenCount
        }
        guard let openFolderID,
              let folder = layoutStore.folder(withID: openFolderID)
        else { return 1 }
        return folderContentMembers(folder).count
    }

    /// The block's top: title (48) and air (20) over
    /// the grid, centred; past a screenful it clamps
    /// to the desktop's first row and the grid
    /// scrolls under it.
    // iOS folder geometry: a glass panel narrower
    // than the screen, three columns of large icons
    // inside it, the folder's name large above the
    // panel's top-left — the whole block (title +
    // panel) centred in the visible area.
    private var folderColumns: Int { 3 }
    private var folderPanelWidth: CGFloat {
        min(screenSize.width - 92, 320)
    }
    private var folderPanelPadding: CGFloat { 24 }
    private var folderCellWidth: CGFloat {
        (folderPanelWidth - folderPanelPadding * 2)
            / CGFloat(folderColumns)
    }
    private var folderIconSize: CGFloat { layout.iconSize }
    private var folderCellHeight: CGFloat {
        folderIconSize + LCHomeDesign.labelSpacing
            + LCHomeDesign.labelLineHeight
    }
    private var folderRowPitch: CGFloat { layout.rowPitch }
    private var folderTitleHeight: CGFloat { 48 }
    private var folderTitleGap: CGFloat { 16 }

    /// The panel's height for the showing count,
    /// capped so title + panel stay in the visible
    /// area; past that the grid scrolls inside.
    private var folderPanelHeight: CGFloat {
        let wanted = folderContentHeight(count: 9)
            + folderPanelPadding * 2
        let visible = screenSize.height - layout.firstRowTop
            - layout.dockInset - layout.dockHeight
            - folderTitleHeight - folderTitleGap
        return min(wanted, max(visible, folderCellHeight
                               + folderPanelPadding * 2))
    }

    private var folderBlockTop: CGFloat {
        let total = folderTitleHeight + folderTitleGap
            + folderPanelHeight
        let visibleTop = layout.firstRowTop
        let visibleBottom = screenSize.height
            - layout.dockInset - layout.dockHeight
        return max(visibleTop,
                   visibleTop
                   + (visibleBottom - visibleTop - total) / 2)
    }

    private var folderPanelRect: CGRect {
        CGRect(x: (screenSize.width - folderPanelWidth) / 2,
               y: folderBlockTop + folderTitleHeight
                   + folderTitleGap,
               width: folderPanelWidth,
               height: folderPanelHeight)
    }

    private var folderTitleRect: CGRect {
        CGRect(x: folderPanelRect.minX + folderPanelPadding,
               y: folderBlockTop,
               width: folderPanelWidth - folderPanelPadding * 2,
               height: folderTitleHeight)
    }

    private var folderGridTop: CGFloat {
        folderPanelRect.minY + folderPanelPadding
    }

    private var folderFirstIconCenter: CGPoint {
        CGPoint(x: folderPanelRect.minX + folderPanelPadding
                    + folderCellWidth / 2,
                y: folderGridTop + folderIconSize / 2)
    }

    /// The panel itself: also the drag-out exit rect.
    private var folderContentRect: CGRect { folderPanelRect }

    /// How tall the folder's icons stand at three
    /// columns (inside the panel's padding).
    private func folderContentHeight(count: Int) -> CGFloat {
        let rows = max((count + folderColumns - 1)
                       / folderColumns, 1)
        return CGFloat(rows - 1) * folderRowPitch
            + folderCellHeight
    }

    /// Whether a drag is still inside the open
    /// folder: its centre within the content rect
    /// grown by the drag margin. The hover judgement
    /// and the entered folder's drop read this one
    /// predicate, so where the folder would let go
    /// is where a drop still counts as inside.
    private func folderContainsDrag(_ location: CGPoint) -> Bool {
        let margin = CGFloat(LCHomeDesign.folderDragMargin)
        return folderContentRect
            .insetBy(dx: -margin, dy: -margin)
            .contains(location)
    }

    /// The folder tile's frame on the page showing,
    /// where the folder zooms out of and back into.
    /// Off that page it falls back to a tile-sized
    /// frame at the content's centre.
    private func folderTileFrame(_ folder: LCHomeFolder) -> CGRect {
        if let index = snapshot.indexByID["folder:\(folder.id)"],
           index < snapshot.anchors.count,
           snapshot.anchors[index] / perPage == currentPage {
            let center = visualCenter(index: index, page: currentPage)
            let span = folder.size >= 2 ? 2 : 1
            let size = tileSize(cols: span, rows: span)
            return CGRect(x: center.x - size.width / 2,
                          y: center.y - size.height / 2,
                          width: size.width, height: size.height)
        }
        let content = folderContentRect
        return CGRect(x: content.midX - layout.iconSize / 2,
                      y: content.midY - layout.iconSize / 2,
                      width: layout.iconSize, height: layout.iconSize)
    }

    /// An icon centre inside the open folder at a
    /// slot, the inverse of folderSlotIndex — where
    /// a ghost picked up in the folder starts and
    /// where one dropped back in lands. Four
    /// columns from folderFirstIconCenter at the
    /// desktop pitch. `scrolled` reads the grid's
    /// live scroll offset into it (pickup and
    /// landing past a screenful); the zoom icons
    /// stand at the unscrolled places they grow to.
    private func folderSlotCenter(index: Int,
                                  scrolled: Bool = false) -> CGPoint {
        let first = folderFirstIconCenter
        return CGPoint(
            x: first.x + CGFloat((index % 9) % folderColumns)
                * folderCellWidth,
            y: first.y + CGFloat((index % 9) / folderColumns)
                * folderRowPitch
                - (scrolled ? hoverBox.folderScrollOffset : 0))
    }

    /// The place in the open folder nearest a point
    /// on screen, clamped to the folder's apps — or
    /// to the preview slot past its end while an
    /// icon carried in by the hover-open is not yet
    /// committed. Origin hysteresis: held over the
    /// middle of the slot the icon came from (its
    /// place in the folder, or the entered preview
    /// slot at the end) it lands back there; and
    /// the standing hover holds while the finger is
    /// in its middle, so neighbors do not shuffle
    /// back and forth around a slot centre. The
    /// grid's scroll offset is read in, so past a
    /// screenful the judged slot is the one under
    /// the finger, not the one a screenful up.
    private func folderSlotIndex(at location: CGPoint, folderID: String) -> Int {
        let folder = layoutStore.folder(withID: folderID)
        let count = folder?.appIDs.count ?? 0
        let isEntered = dragEnteredFolderID == folderID
            && dragCoordinator.source.folderID == nil
            && !(dragCoordinator.draggingItemID
                .flatMap { memberID(forItemID: $0) }
                .map { folder?.appIDs.contains($0) ?? false }
                ?? false)
        let maxIndex = max(count - 1 + (isEntered ? 1 : 0), 0)
        let reach = layout.iconSize * CGFloat(LCHomeDesign.mergeZone)
        func isOverMiddle(of index: Int) -> Bool {
            let center = folderSlotCenter(index: index, scrolled: true)
            return abs(location.x - center.x) <= reach
                && abs(location.y - center.y) <= reach
        }
        if let draggingID = dragCoordinator.draggingItemID {
            let origin: Int? = isEntered
                ? count
                : folder?.appIDs.firstIndex(
                    where: {
                        LCHomeFolder.memberItem($0).id == draggingID
                    })
            if let origin, origin <= maxIndex, isOverMiddle(of: origin) {
                return origin
            }
        }
        if let folderHoverIndex, folderHoverIndex <= maxIndex,
           isOverMiddle(of: folderHoverIndex) {
            return folderHoverIndex
        }
        let first = folderFirstIconCenter
        let column = min(max(Int(((location.x - first.x)
                                  / folderCellWidth).rounded()), 0),
                         folderColumns - 1)
        let row = max(Int(((location.y + hoverBox.folderScrollOffset
                            - first.y) / folderRowPitch).rounded()), 0)
        return min(folderPage * 9 + row * folderColumns + column, maxIndex)
    }

    /// The apps the folder's grid shows: the folder's
    /// own, plus — while an icon carried in by the
    /// hover-open is not yet committed — that icon
    /// as a preview slot at the end. Its cell stands
    /// empty (the ghost is under the finger) and the
    /// neighbors make room around the hovered slot;
    /// the layout itself is untouched until the
    /// drop. Once committed the app is in the
    /// folder's own list and no preview is added.
    private func folderContentMembers(_ folder: LCHomeFolder)
        -> [LCHomeFolderMember] {
        var members = folderMembers(folder)
        if dragEnteredFolderID == folder.id, !folderLetOut,
           let draggingID = dragCoordinator.draggingItemID,
           let draggedMemberID = memberID(forItemID: draggingID),
           !folder.appIDs.contains(draggedMemberID) {
            if draggedMemberID == LCHomeFolder.settingsMemberID {
                members.append(.settings)
            } else if let dragged = appByID[draggedMemberID] {
                members.append(.app(dragged))
            }
        }
        return members
    }

    /// One folder member's artwork at `size`: the
    /// app's icon, or Settings' — the zoom icons and
    /// the tile minis draw the same member the same
    /// way. Settings hides while its panel is open,
    /// as its desktop icon does.
    @ViewBuilder
    private func memberArtwork(_ member: LCHomeFolderMember,
                               size: CGFloat) -> some View {
        switch member {
        case .app(let app):
            if let icon = app.appInfo.iconIsDarkIcon(darkModeIcon) {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(
                        cornerRadius: size
                            * LCHomeDesign.iconCornerFraction))
            } else {
                RoundedRectangle(
                    cornerRadius: size
                        * LCHomeDesign.iconCornerFraction)
                    .fill(Color.white.opacity(0.22))
                    .frame(width: size, height: size)
            }
        case .settings:
            LCHomeSettingsArtwork(size: size, isDark: darkModeIcon)
                .opacity(isSettingsIconHidden ? 0 : 1)
                .animation(nil, value: isSettingsIconHidden)
        }
    }

    /// The opened folder, App Library style: the
    /// wallpaper blurred and darkened behind
    /// everything, the folder's name large over the
    /// centred block, and four columns of icons at
    /// the desktop pitch below it — no glass panel
    /// around them. The icons
    /// grow from their small places on the tile to
    /// their places here and shrink back on close
    /// (folderZoomIcons); the real icons, with their
    /// menus and drags, take over once it is out.
    /// A tap on the blank closes it. There are no
    /// buttons of its own: in edit mode the
    /// desktop's top controls show over it and the
    /// name becomes a plain field.
    private func folderContentView(_ folder: LCHomeFolder) -> some View {
        let folderMembers = folderMembers(folder)
        let contentMembers = folderContentMembers(folder)
        let tile: CGRect = folderTileFrame(folder)
        let showsContent: Bool = folderSettled && folderZoomedOut
        return ZStack(alignment: .topLeading) {
            // The blurred wallpaper, static in blur
            // and scale: only its opacity rides the
            // zoom, so opening never animates a
            // full-screen blur radius (which stuttered
            // on device when the desktop tried it).
            ZStack {
                // The whole desktop blurred, icons and
                // all (material over the pages; the
                // Dock blurs in step in the parent):
                // shrinking home, everything is still
                // there under the blur and simply
                // sharpens — nothing pops back in.
                Rectangle().fill(.ultraThinMaterial)
                Color.black.opacity(0.08)
            }
            .frame(width: screenSize.width, height: screenSize.height)
            .clipped()
            .ignoresSafeArea()
            .opacity(folderZoomedOut ? 1 : 0)
            // Own short fade, done before the panel
            // unmounts: riding the zoom spring left the
            // backdrop ~7% opaque at unmount — a pop.
            .animation(.easeInOut(duration: 0.28),
                       value: folderZoomedOut)
            .contentShape(Rectangle())
            .onTapGesture {
                if folderZoomedOut, !dragCoordinator.isDragging {
                    closeFolder()
                }
            }
            .allowsHitTesting(!folderLetOutHidden)
            .accessibilityLabel(Text("关闭文件夹"))
            .accessibilityAddTraits(.isButton)

            // iOS folder panel: glass centred on the
            // block, growing out of the tile and
            // shrinking back into it with the zoom, so
            // the glass frame travels home instead of
            // appearing after the desktop is back.
            Color.clear
                .frame(width: folderZoomedOut
                           ? folderPanelRect.width : tile.width,
                       height: folderZoomedOut
                           ? folderPanelRect.height : tile.height)
                .lcFolderGlass(cornerRadius: folderZoomedOut
                                   ? 40
                                   : tile.width * LCHomeDesign.iconCornerFraction)
                .position(x: folderZoomedOut
                              ? folderPanelRect.midX : tile.midX,
                          y: folderZoomedOut
                              ? folderPanelRect.midY : tile.midY)
                .animation(LCHomeDesign.folderZoom, value: folderZoomedOut)
                .allowsHitTesting(false)

            folderTitle(folder)
                .frame(width: folderTitleRect.width,
                       height: folderTitleRect.height,
                       alignment: .leading)
                .position(x: folderTitleRect.midX, y: folderTitleRect.midY)
                .offset(y: folderZoomedOut ? 0 : 8)
                .opacity(folderZoomedOut ? 1 : 0)
                // The name follows the icons out a
                // beat late on open; closing, it goes
                // with them at once.
                .animation(LCHomeDesign.folderZoom
                    .delay(folderZoomedOut ? 0.05 : 0),
                           value: folderZoomedOut)
                .allowsHitTesting(showsContent)

            folderGrid(contentMembers, folder: folder,
                       showsContent: showsContent)

            // The zoom icons are the folder's own
            // only: a carried-in icon is the ghost
            // under the finger, not a mini on the tile.
            folderZoomIcons(folderMembers, folder: folder, tile: tile,
                            showsContent: showsContent)
        }
        .frame(width: screenSize.width, height: screenSize.height,
               alignment: .topLeading)
    }

    /// The open folder's scrolling icon grid, split
    /// out of folderContentView so its expression
    /// stays small. Four columns at the desktop
    /// pitch, top-aligned under the title; the
    /// frame shrinks to the content when it fits
    /// (the blank below then takes the closing
    /// tap), and scrolling is off while it fits.
    private func folderGrid(_ members: [LCHomeFolderMember],
                            folder: LCHomeFolder,
                            showsContent: Bool) -> some View {
        let pageCount = max((members.count + 8) / 9, 1)
        let frameHeight = folderContentHeight(count: 9)
        return ZStack(alignment: .bottom) {
            TabView(selection: $folderPage) {
                ForEach(0..<pageCount, id: \.self) { page in
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.fixed(folderCellWidth), spacing: 0),
                                       count: folderColumns),
                        spacing: folderRowPitch - folderCellHeight
                    ) {
                        ForEach(Array(members.dropFirst(page * 9).prefix(9).enumerated()),
                                id: \.element.id) { offset, member in
                            let index = page * 9 + offset
                            Group {
                                switch member {
                                case .app(let app):
                                    folderAppCell(app, folder: folder,
                                                  index: index,
                                                  cellWidth: folderCellWidth)
                                case .settings:
                                    folderSettingsCell(folder: folder,
                                                       index: index,
                                                       cellWidth: folderCellWidth)
                                }
                            }
                            .id(member.id)
                        }
                    }
                    .frame(width: folderPanelWidth - folderPanelPadding * 2,
                           height: frameHeight, alignment: .topLeading)
                    .tag(page)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(width: folderPanelWidth, height: frameHeight)
            if pageCount > 1 {
                HStack(spacing: 6) {
                    ForEach(0..<pageCount, id: \.self) { page in
                        Circle()
                            .fill(Color.white.opacity(page == folderPage ? 0.95 : 0.4))
                            .frame(width: 6, height: 6)
                    }
                }
                .offset(y: 18)
            }
        }
        .frame(width: folderPanelWidth, height: frameHeight)
        .position(x: screenSize.width / 2,
                  y: folderGridTop + frameHeight / 2)
        .opacity(showsContent ? 1 : 0)
        // Instant swap with the zoom icons, same
        // frame: crossfading both layers flashed
        // the icons at the handover.
        .animation(nil, value: showsContent)
        .allowsHitTesting(showsContent
            || dragCoordinator.source.folderID == folder.id)
        .onChange(of: members.count) { count in
            let pages = max((count + 8) / 9, 1)
            if folderPage >= pages { folderPage = pages - 1 }
        }
    }

    /// The folder's first sixteen icons while it
    /// zooms, as old zc's HomeFolderZoom draws
    /// them: each grows from its small place on the
    /// tile to its place in the four-column grid,
    /// or shrinks back, its name fading in after
    /// it. A 1x1 tile's places are its nine minis;
    /// a 2x2 tile's are its App Library arrangement
    /// — the first three at their quadrant centres
    /// at quadrant size, the next four at the
    /// cluster's minis — so the zoom starts exactly
    /// where the tile shows them. Icons past the
    /// tile's own start at its centre, fading in as
    /// they travel out. Opening, each icon follows
    /// the one before by a beat (stagger); the
    /// settled handover crossfades with the grid's
    /// real icons in the same places, and at a
    /// close's end the minis fade out over the
    /// returning tile before the panel unmounts.
    /// Icons only, no gestures; the icon being
    /// dragged out keeps its place empty: the ghost
    /// is under the finger.
    private func folderZoomIcons(_ members: [LCHomeFolderMember],
                                 folder: LCHomeFolder, tile: CGRect,
                                 showsContent: Bool) -> some View {
        let isLarge = folder.size >= 2
        let tileScale = max(tile.width / 68, 1)
        let mini = LCHomeDesign.folderMiniSize * tileScale
        let gap = LCHomeDesign.folderMiniGap * tileScale
        let grid = 3 * mini + 2 * gap
        let tileInset = (tile.width - grid) / 2
        let tileInsetY = (tile.height - grid) / 2
        let large = LCHomeFolderTile.largeGeometry(tileSize: tile.size)
        // How many icons the tile itself shows: past
        // these, a zoom icon starts at the centre,
        // invisible until it travels out.
        let onTileCount = isLarge ? 7 : 9
        return ZStack(alignment: .topLeading) {
            ForEach(Array(members.prefix(9).enumerated()), id: \.element.id) { index, member in
                let start = zoomStart(index: index, isLarge: isLarge,
                                      tile: tile, mini: mini, gap: gap,
                                      tileInset: tileInset,
                                      tileInsetY: tileInsetY, large: large)
                let gridCenter = folderSlotCenter(index: index)
                let center = folderZoomedOut ? gridCenter : start.center
                let isDragged = dragCoordinator.draggingItemID == member.id
                    && dragCoordinator.source.folderID != nil
                let stagger = Double(min(index, 8)) * 0.012
                VStack(spacing: LCHomeDesign.labelSpacing) {
                    memberArtwork(member, size: folderIconSize)
                    Text(member.app?.displayName
                         ?? "lc.tabView.settings".loc)
                        .font(.system(size: LCHomeDesign.labelFontSize,
                                      weight: .medium))
                        .foregroundStyle(.white)
                        .shadow(color: LCHomeDesign.labelShadow,
                                radius: LCHomeDesign.labelShadowRadius, y: 1)
                        .lineLimit(1)
                        .frame(minHeight: LCHomeDesign.labelLineHeight,
                               alignment: .top)
                        .opacity(folderZoomedOut ? 1 : 0)
                        // The name arrives after its
                        // icon, not with it.
                        .animation(.easeInOut(duration: 0.2)
                            .delay(folderZoomedOut ? 0.08 + stagger : 0),
                                   value: folderZoomedOut)
                }
                .frame(width: folderCellWidth,
                       height: folderCellHeight, alignment: .top)
                .scaleEffect(folderZoomedOut ? 1 : start.scale,
                             anchor: UnitPoint(
                                x: 0.5,
                                y: folderIconSize / 2
                                    / folderCellHeight))
                .opacity(showsContent || folderLetOutHidden || isDragged
                         || folderZoomFadingOut
                         || (index >= onTileCount && !folderZoomedOut) ? 0 : 1)
                .animation(nil, value: showsContent)
                .animation(.easeOut(duration: 0.13),
                           value: folderZoomFadingOut)
                .animation(.easeOut(duration: 0.13),
                           value: folderLetOutHidden)
                .position(x: center.x,
                          y: center.y - folderIconSize / 2 + folderCellHeight / 2)
                // Opening, each icon follows the one
                // before it; shrinking home they travel
                // together, so they land together.
                .animation(LCHomeDesign.folderZoom
                    .delay(folderZoomedOut ? stagger : 0),
                           value: folderZoomedOut)
            }
        }
        .frame(width: screenSize.width, height: screenSize.height,
               alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Where a zoom icon starts on the tile, and at
    /// what scale: a 1x1 folder's nine minis, or a
    /// 2x2 folder's quadrants and cluster (the same
    /// geometry LCHomeFolderTile draws, so the zoom
    /// and the tile cannot disagree). Past the
    /// tile's own icons, the centre at mini scale.
    private func zoomStart(index: Int, isLarge: Bool, tile: CGRect,
                           mini: CGFloat, gap: CGFloat,
                           tileInset: CGFloat, tileInsetY: CGFloat,
                           large: (quadrant: CGFloat, insetX: CGFloat,
                                   insetY: CGFloat, spacing: CGFloat,
                                   clusterMini: CGFloat,
                                   clusterSpacing: CGFloat))
        -> (center: CGPoint, scale: CGFloat) {
        if isLarge {
            if index < 3 {
                let column = CGFloat(index % 2)
                let row = CGFloat(index / 2)
                return (CGPoint(
                    x: tile.minX + large.insetX + large.quadrant / 2
                        + column * (large.quadrant + large.spacing),
                    y: tile.minY + large.insetY + large.quadrant / 2
                        + row * (large.quadrant + large.spacing)),
                    large.quadrant / folderIconSize)
            }
            if index < 7 {
                let clusterIndex = index - 3
                let column = CGFloat(clusterIndex % 2)
                let row = CGFloat(clusterIndex / 2)
                let clusterX = tile.minX + large.insetX
                    + large.quadrant + large.spacing
                let clusterY = tile.minY + large.insetY
                    + large.quadrant + large.spacing
                return (CGPoint(
                    x: clusterX + large.clusterMini / 2
                        + column * (large.clusterMini
                                    + large.clusterSpacing),
                    y: clusterY + large.clusterMini / 2
                        + row * (large.clusterMini
                                 + large.clusterSpacing)),
                    large.clusterMini / folderIconSize)
            }
            return (CGPoint(x: tile.midX, y: tile.midY),
                    large.clusterMini / folderIconSize)
        }
        if index < 9 {
            let column = CGFloat(index % 3)
            let row = CGFloat(index / 3)
            return (CGPoint(
                x: tile.minX + tileInset + mini / 2
                    + column * (mini + gap),
                y: tile.minY + tileInsetY + mini / 2
                    + row * (mini + gap)),
                mini / folderIconSize)
        }
        return (CGPoint(x: tile.midX, y: tile.midY),
                mini / folderIconSize)
    }

    /// The folder's name over its content: plain
    /// large type, left-aligned with the first
    /// column, and in edit mode a plain field in
    /// the same place — no glass behind it, the
    /// blurred wallpaper is ground enough — with a
    /// clear button at its end.
    @ViewBuilder
    private func folderTitle(_ folder: LCHomeFolder) -> some View {
        if folderEditing {
            // Isolated field: the draft lives in the
            // field's own state, so a keystroke no
            // longer invalidates the whole desktop
            // (snapshot, every page, blurred folder
            // backdrop) — that was the rename freeze.
            LCHomeFolderTitleField(
                initialName: folder.name,
                onCommit: { name in
                    folderNameDraft = name
                    layoutStore.renameFolder(folderID: folder.id,
                                             name: name)
                },
                onFocusChange: { folderRenaming = $0 })
        } else {
            Text(folder.name)
                .font(.system(size: LCHomeDesign.folderTitleSize, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func folderAppCell(_ app: LCAppModel, folder: LCHomeFolder,
                               index: Int, cellWidth folderCellWidth: CGFloat) -> some View {
        // Dragged from inside this folder, or carried
        // into it by the hover-open (its preview slot,
        // and its committed cell through the landing
        // flight): the ghost is the icon, the cell
        // stands empty.
        let isDragging = dragCoordinator.draggingItemID == "app:\(appID(app))"
            && (dragCoordinator.source.folderID == folder.id
                || dragEnteredFolderID == folder.id)
        // Launching from inside a folder closes it
        // first; entering edit mode from its menu edits
        // the folder as well as the desktop behind it.
        let cellActions = LCAppGridActions(
            onLaunch: { launched, rect in
                closeFolder()
                actions.onLaunch(launched, rect)
            },
            onLaunchMultitaskToggle: { launched, rect in
                closeFolder()
                actions.onLaunchMultitaskToggle(launched, rect)
            },
            onLaunchSmallWindow: { launched, rect in
                closeFolder()
                actions.onLaunchSmallWindow(launched, rect)
            },
            onOpenSettings: actions.onOpenSettings,
            onOpenDataFolder: actions.onOpenDataFolder,
            onCopyLaunchUrl: actions.onCopyLaunchUrl,
            onSaveIcon: actions.onSaveIcon,
            onCreateAppClip: actions.onCreateAppClip,
            onUninstall: actions.onUninstall,
            onError: actions.onError,
            onEnterEditMode: {
                // The folder follows the desktop into
                // edit mode once the menu has closed;
                // jiggling it at once would start the
                // swing under the menu's preview.
                actions.onEnterEditMode()
            }
        )
        return LCAppGridCell(
            app: app,
            iconSize: folderIconSize,
            darkModeIcon: darkModeIcon,
            actions: cellActions,
            isEditMode: folderEditing,
            isJiggling: folderEditing && !isDragging && !folderRenaming,
            minusLeading: (folderCellWidth - folderIconSize) / 2 - 8,
            // Dragging out of its long-press menu picks
            // the icon up into edit mode inside the
            // folder, as on the desktop; carried past
            // the panel's edge, the folder lets it out.
            onMenuDragOffer: { itemID in
                dragCoordinator.offerMenuDrag(
                    itemID: itemID, folderID: folder.id,
                    iconCenter: folderSlotCenter(index: index,
                                                 scrolled: true))
            },
            onUninstall: { runUninstallFlow(app) }
        )
        .frame(width: folderCellWidth, height: folderCellHeight)
        // The dragged icon is the ghost above
        // everything; its place stands empty while the
        // neighbors slide to make room at the hovered
        // place.
        .opacity(isDragging ? 0 : 1)
        .animation(nil, value: isDragging)
        .offset(folderPreviewOffset(index: index, folder: folder))
        // No implicit animation on the offset, as on
        // the desktop: folderHoverIndex writes carry
        // their reflow transaction.
        .zIndex(isDragging ? 10 : 0)
        .highPriorityGesture(folderDragGesture(itemID: "app:\(appID(app))",
                                                   memberID: appID(app),
                                                   folder: folder),
                             including: folderEditing ? .all : .none)
    }

    /// Where a neighbor in the open folder slides
    /// while a drag previews landing at
    /// folderHoverIndex: everything between the
    /// dragged icon's place and the hovered place
    /// shifts one slot toward the gap, as on the
    /// desktop.
    private func folderPreviewOffset(index: Int, folder: LCHomeFolder) -> CGSize {
        // The dragged icon's place: its own slot when
        // picked up inside, or the preview slot past
        // the end when carried in by the hover-open
        // and not yet committed.
        let isEntered = dragEnteredFolderID == folder.id
            && dragCoordinator.source.folderID == nil
            && !(dragCoordinator.draggingItemID
                .flatMap { memberID(forItemID: $0) }
                .map { folder.appIDs.contains($0) } ?? false)
        guard dragCoordinator.source.folderID == folder.id || isEntered,
              !folderLetOut,
              let hover = folderHoverIndex,
              let dragIndex = isEntered
                ? folder.appIDs.count
                : folder.appIDs.firstIndex(
                    where: {
                        LCHomeFolder.memberItem($0).id
                            == dragCoordinator.draggingItemID
                    }),
              index != dragIndex else { return .zero }
        var preview = index
        if dragIndex < hover, index > dragIndex, index <= hover {
            preview = index - 1
        } else if hover < dragIndex, index >= hover, index < dragIndex {
            preview = index + 1
        }
        guard preview != index else { return .zero }
        return CGSize(
            width: CGFloat(preview % folderColumns
                           - index % folderColumns)
                * folderCellWidth,
            height: CGFloat(preview / folderColumns
                            - index / folderColumns)
                * folderRowPitch)
    }

    /// Settings inside the open folder: the same
    /// artwork and label as an app cell, opening
    /// Settings zooming out of this slot (the folder
    /// stays open behind the panel, so closing lands
    /// back in it), the same long-press menu as the
    /// desktop's Settings, and no minus badge — in a
    /// folder as out of one, it can move, never be
    /// removed.
    private func folderSettingsCell(folder: LCHomeFolder, index: Int,
                                    cellWidth folderCellWidth: CGFloat)
        -> some View {
        let isDragging = dragCoordinator.draggingItemID == "settings"
            && (dragCoordinator.source.folderID == folder.id
                || dragEnteredFolderID == folder.id)
        let content = VStack(spacing: LCHomeDesign.labelSpacing) {
            LCGridSettingsIconHost(
                iconSize: folderIconSize,
                darkModeIcon: darkModeIcon,
                isEditMode: folderEditing,
                menuDragItemID: "settings",
                onMenuDragOffer: { itemID in
                    dragCoordinator.offerMenuDrag(
                        itemID: itemID, folderID: folder.id,
                        iconCenter: folderSlotCenter(index: index,
                                                     scrolled: true))
                },
                onOpen: {
                    let center = folderSlotCenter(index: index,
                                                  scrolled: true)
                    openSettings(from: CGRect(
                        x: center.x - folderIconSize / 2,
                        y: center.y - folderIconSize / 2,
                        width: folderIconSize,
                        height: folderIconSize))
                },
                onEnterEditMode: { actions.onEnterEditMode() })
                .frame(width: folderIconSize, height: folderIconSize)
                .opacity(isSettingsIconHidden ? 0 : 1)
                .animation(nil, value: isSettingsIconHidden)
            Text("lc.tabView.settings".loc)
                .font(.system(size: LCHomeDesign.labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: LCHomeDesign.labelShadow, radius: LCHomeDesign.labelShadowRadius, y: 1)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: LCHomeDesign.labelLineHeight, alignment: .top)
        }
        .accessibilityLabel(Text("lc.tabView.settings".loc))
        .accessibilityAddTraits(.isButton)
        return content
            .lcHomeJiggle(isActive: folderEditing && !isDragging,
                          seed: 7, tileHeight: folderIconSize)
            .frame(width: folderCellWidth, height: folderCellHeight)
            .opacity(isDragging ? 0 : 1)
            .animation(nil, value: isDragging)
            .offset(folderPreviewOffset(index: index, folder: folder))
            .zIndex(isDragging ? 10 : 0)
            .highPriorityGesture(
                folderDragGesture(
                    itemID: "settings",
                    memberID: LCHomeFolder.settingsMemberID,
                    folder: folder),
                including: folderEditing ? .all : .none)
    }

    /// Dragging inside the open folder, feeding the
    /// shared drag like a desktop icon: reorder
    /// inside, or carry it past the panel's edge and
    /// the folder shrinks home and lets it out onto
    /// the desktop, still in edit mode. The grid
    /// resolves the drop in resolveDrop.
    private func folderDragGesture(itemID: String, memberID: String,
                                   folder: LCHomeFolder) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                if dragCoordinator.draggingItemID != itemID {
                    // Freeze the centred geometry's
                    // count for this drag.
                    folderFrozenCount = folderContentMembers(folder).count
                    dragCoordinator.begin(
                        itemID: itemID,
                        source: .folder(folder.id),
                        location: value.location,
                        iconCenter: folderSlotCenter(
                            index: folder.appIDs.firstIndex(of: memberID) ?? 0,
                            scrolled: true))
                    // Its own slot is the starting
                    // hover; neighbors make room only
                    // once another slot is hovered a
                    // beat (scheduleFolderHover).
                    withAnimation(LCHomeDesign.reflow) {
                        folderHoverIndex = folder.appIDs.firstIndex(of: memberID)
                    }
                    // The icon's centre, as every later
                    // move judges — not the raw finger.
                    updateDragHover(at: dragCoordinator.location)
                } else {
                    dragCoordinator.update(location: value.location)
                    queueDragHover(at: dragCoordinator.location)
                }
            }
            .onEnded { value in
                dragCoordinator.end(location: value.location)
            }
    }

    /// Uninstall asks exactly like the list used to
    /// (Ann 2026-11-27): a destructive confirm / cancel
    /// alert, then — only when the app has data
    /// containers — the delete-data alert whose two
    /// answers are Delete and No (No keeps the data and
    /// still uninstalls).
    func runUninstallFlow(_ app: LCAppModel) {
        lcHomeRunUninstallFlow(app: app, actions: actions)
    }
}

extension View {
    /// scrollDisabled is iOS 16+; the deployment
    /// target is 15, where the panel keeps scrolling
    /// and the cells' high-priority drag gestures
    /// carry the edit drags as they did before.
    @ViewBuilder
    func lcScrollDisabled(_ disabled: Bool) -> some View {
        if #available(iOS 16.0, *) {
            scrollDisabled(disabled)
        } else {
            self
        }
    }
}

/// The one uninstall flow, shared by the desktop
/// icons, the Dock icons and their minus badges:
/// a destructive confirm / cancel alert, then —
/// only when the app has data containers — the
/// delete-data alert whose two answers are Delete
/// and No (No keeps the data and still uninstalls).
func lcHomeRunUninstallFlow(app: LCAppModel, actions: LCAppGridActions) {
    Task {
        guard let presenter = LCIconExportHelper.topViewController() else { return }
        let displayName = app.appInfo.displayName() ?? app.displayName
        let confirmed = await presenter.presentConfirmation(
            title: "lc.appBanner.confirmUninstallTitle".loc,
            message: "lc.appBanner.confirmUninstallMsg %@".localizeWithFormat(displayName),
            confirmTitle: "lc.appBanner.uninstall".loc,
            cancelTitle: "lc.common.cancel".loc
        )
        guard confirmed == true else { return }
        var deleteData = false
        if !app.appInfo.containers.isEmpty {
            deleteData = await presenter.presentConfirmation(
                title: "lc.appBanner.deleteDataTitle".loc,
                message: "lc.appBanner.deleteDataMsg %@".localizeWithFormat(displayName),
                confirmTitle: "lc.common.delete".loc,
                cancelTitle: "lc.common.no".loc
            ) == true
        }
        await actions.onUninstall(app, deleteData)
    }
}

/// A folder's tile on the desktop, as iOS and the
/// screenshots draw it: clear glass the size of an
/// app icon, holding its first nine apps small —
/// 13pt minis with 3pt gaps in a 3x3 grid from the
/// top left, whatever the folder holds (old zc
/// HomeFolderIcon). The same tile previews a folder
/// forming while an icon is held over another, with
/// both icons' minis inside it.
struct LCHomeFolderTile: View {
    let members: [LCHomeFolderMember]
    let iconSize: CGFloat
    var tileHeight: CGFloat? = nil
    let darkModeIcon: Bool
    /// The 2x2 large folder: the App Library
    /// arrangement instead of the 3x3 minis.
    var isLarge = false
    /// Editing: the large tile's sub-taps are off,
    /// so a tap or drag is the folder's own. (The
    /// taps themselves live in the cell's menu
    /// host, routed by place; the tile only draws.)
    var isEditMode = false
    /// Settings' mini/quadrant hides while its
    /// panel is open, as its desktop icon does.
    var isSettingsHidden = false

    var body: some View {
        Group {
            if isLarge {
                largeContent
            } else {
                smallContent
            }
        }
        .frame(width: iconSize, height: tileHeight ?? iconSize)
        .lcFolderGlass(cornerRadius: min(iconSize, tileHeight ?? iconSize) * (isLarge ? 0.17 : LCHomeDesign.iconCornerFraction))
        .clipShape(RoundedRectangle(cornerRadius: min(iconSize, tileHeight ?? iconSize) * (isLarge ? 0.17 : LCHomeDesign.iconCornerFraction)))
        .accessibilityHidden(true)
    }

    /// The 1x1 tile: 13pt minis with 3pt gaps in a
    /// 3x3 grid from the top left, whatever the
    /// folder holds (old zc HomeFolderIcon), in
    /// proportion on bigger icons.
    private var smallContent: some View {
        let scale = max(iconSize / 68, 1)
        let mini = LCHomeDesign.folderMiniSize * scale
        let gap = LCHomeDesign.folderMiniGap * scale
        let shown = Array(members.prefix(9))
        return VStack(spacing: gap) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<3, id: \.self) { column in
                        let index = row * 3 + column
                        if index < shown.count {
                            memberArtwork(shown[index], size: mini)
                        } else {
                            Color.clear
                                .frame(width: mini, height: mini)
                        }
                    }
                }
            }
        }
    }

    /// The 2x2 tile's quadrant geometry, one source
    /// for the tile itself and for the folder zoom's
    /// starting places: 14pt in from the edges,
    /// quadrants 12pt apart (58.3pt at the reference
    /// tile width), centred vertically in a tile a
    /// little taller than wide. The cluster's minis
    /// sit 6pt apart inside the bottom-right
    /// quadrant.
    static func largeGeometry(tileSize: CGSize)
        -> (quadrant: CGFloat, insetX: CGFloat, insetY: CGFloat,
            spacing: CGFloat, clusterMini: CGFloat,
            clusterSpacing: CGFloat) {
        let insetX: CGFloat = 14
        let spacing: CGFloat = 12
        let quadrant = (tileSize.width - insetX * 2 - spacing) / 2
        let insetY = (tileSize.height - quadrant * 2 - spacing) / 2
        let clusterSpacing: CGFloat = 6
        return (quadrant, insetX, insetY, spacing,
                (quadrant - clusterSpacing) / 2, clusterSpacing)
    }

    /// The 2x2 tile as the App Library draws a
    /// category: the first three apps large in
    /// their quadrants and opening directly, the
    /// rest small in the bottom-right quadrant's
    /// 2x2 cluster, which opens the folder. Blank
    /// quadrants stay blank; the glass and label
    /// around them open the folder as the tile's
    /// own tap does.
    private var largeContent: some View {
        let geometry = Self.largeGeometry(
            tileSize: CGSize(width: iconSize,
                             height: tileHeight ?? iconSize))
        let insetX = geometry.insetX
        let insetY = geometry.insetY
        let spacing = geometry.spacing
        let quadrant = geometry.quadrant
        return VStack(spacing: spacing) {
            HStack(spacing: spacing) {
                largeApp(at: 0, quadrant: quadrant, insetX: insetX,
                         insetY: insetY, spacing: spacing)
                largeApp(at: 1, quadrant: quadrant, insetX: insetX,
                         insetY: insetY, spacing: spacing)
            }
            HStack(spacing: spacing) {
                largeApp(at: 2, quadrant: quadrant, insetX: insetX,
                         insetY: insetY, spacing: spacing)
                cluster(quadrant: quadrant)
            }
        }
        .padding(.horizontal, insetX)
        .padding(.vertical, insetY)
    }

    @ViewBuilder
    private func largeApp(at index: Int, quadrant: CGFloat,
                          insetX: CGFloat, insetY: CGFloat,
                          spacing: CGFloat) -> some View {
        if index < members.count {
            memberArtwork(members[index], size: quadrant)
        } else {
            Color.clear
                .frame(width: quadrant, height: quadrant)
        }
    }

    /// One member's artwork at `size`, as the tile
    /// draws it in a mini, a quadrant or the
    /// cluster.
    @ViewBuilder
    private func memberArtwork(_ member: LCHomeFolderMember,
                               size: CGFloat) -> some View {
        switch member {
        case .app(let app):
            if let icon = app.appInfo.iconIsDarkIcon(darkModeIcon) {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(
                        cornerRadius: size
                            * LCHomeDesign.iconCornerFraction))
            } else {
                RoundedRectangle(
                    cornerRadius: size
                        * LCHomeDesign.iconCornerFraction)
                    .fill(Color.white.opacity(0.22))
                    .frame(width: size, height: size)
            }
        case .settings:
            LCHomeSettingsArtwork(size: size, isDark: darkModeIcon)
                .opacity(isSettingsHidden ? 0 : 1)
                .animation(nil, value: isSettingsHidden)
        }
    }

    /// The bottom-right quadrant: the next four
    /// apps small in a 2x2 cluster; tapping it
    /// opens the folder, as in the App Library.
    private func cluster(quadrant: CGFloat) -> some View {
        let geometry = Self.largeGeometry(
            tileSize: CGSize(width: iconSize,
                             height: tileHeight ?? iconSize))
        let spacing = geometry.clusterSpacing
        let mini = geometry.clusterMini
        let shown = Array(members.dropFirst(3).prefix(4))
        return VStack(spacing: spacing) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: spacing) {
                    ForEach(0..<2, id: \.self) { column in
                        let index = row * 2 + column
                        if index < shown.count {
                            memberArtwork(shown[index], size: mini)
                        } else {
                            Color.clear
                                .frame(width: mini, height: mini)
                        }
                    }
                }
            }
        }
        .frame(width: quadrant, height: quadrant)
    }
}

/// The grid cell's icon as ONE UIKit view (Ann 2026-11-25,
/// approved after three SwiftUI arrangements failed): the icon
/// and the status ribbon live inside this single view, and a
/// UIContextMenuInteraction on it provides the long-press menu.
/// The menu's targeted preview snapshots this whole view, and
/// tap / long-press arbitration is UIKit's own, exactly like
/// the home screen. A long press opens that menu; jiggle
/// mode starts from its "编辑主屏幕" item, from dragging
/// the icon out of the menu (a UIDragInteraction beside
/// the context menu, as UIKit arbitrates the two), or
/// from empty desktop — never from the press alone.
/// (Running apps used to wear a red close badge here;
/// the desktop no longer shows one.)
final class LCGridIconHostView: UIView, UIContextMenuInteractionDelegate, UIDragInteractionDelegate {
    struct RibbonSpec: Equatable {
        var shared = false
        var jit = false
        var is32 = false
        var locked = false
        var visible: Bool { shared || jit || is32 || locked }
    }

    private let iconContainer = UIView()
    private let iconImageView = UIImageView()
    private let dimOverlay = UIView()
    private let ribbonView = UIView()
    private var ribbonBackground: UIView?
    private let ribbonStack = UIStackView()

    private var iconSize: CGFloat = 0
    /// The tile's full size and corner radius: an
    /// app/Settings icon is square, a folder or
    /// widget tile is its own rect. The press dim,
    /// the menu preview's visible path and the
    /// snapshot all read these, so the long-press
    /// feedback is the rounded tile itself and
    /// never a square plate behind it.
    private var tileSize: CGSize = .zero
    private var tileCornerRadius: CGFloat = 0
    /// Folder/widget tiles are SwiftUI under this
    /// transparent host: their menu preview is a
    /// snapshot of the tile as it stands, clipped
    /// to its rounded rect.
    private var snapshotPreview = false
    private var pressDim = true
    private var cachedPreviewImage: UIImage?
    private var previewSnapshotView: UIImageView?
    private var onTapLocation: ((CGPoint) -> Void)?
    private var lastRibbonMeasureSize: CGFloat = -1
    private var lastRibbonMeasureSpec = RibbonSpec()
    private var ribbonSpec = RibbonSpec()
    private var lastIcon: UIImage?
    private var isPressed = false
    private var isLaunching = false
    /// The launch dim, latched optimistically the moment a
    /// single tap fires (Ann 2026-11-27, on device: the
    /// icon flashed back to full brightness between the
    /// press dim lifting and the model's isAppRunning
    /// engaging — the flag is only set halfway through
    /// runApp, after its pre-checks, while the press dim's
    /// linger had already run out). The latch bridges from
    /// the tap to the model's flag taking over; see
    /// updateModelLaunching for the handover, and the
    /// safety release in handleSingleTap for the paths
    /// that never engage the flag (already on stage, auth
    /// declined, alert dismissed).
    private var optimisticLaunch = false
    /// True once the model's flag has been seen on during
    /// this launch, so its later off is recognised as the
    /// launch ending rather than background noise.
    private var modelEngaged = false
    private var optimisticWorkItem: DispatchWorkItem?
    private var inMenu = false
    private var clearWorkItem: DispatchWorkItem?
    private weak var observedApp: LCAppModel?
    private var launchSink: AnyCancellable?

    private var onLaunch: ((CGRect?) -> Void)?
    /// A tap while editing, where the caller wants
    /// one (the Dock ends edit mode on an icon tap,
    /// as it did before the Dock shared this host;
    /// desktop icons leave it nil and do nothing).
    private var onEditModeTap: (() -> Void)?
    private var menuProvider: (() -> UIMenu)?
    /// The layout item this icon is, and the offer of
    /// a drag out of its menu. Nil where the icon is
    /// not a desktop item (inside a folder, on the
    /// hidden page): there the menu still opens, but
    /// dragging out of it does nothing, as before.
    private var menuDragItemID: String?
    private var onMenuDragOffer: ((String) -> Void)?
    private var dragInteraction: UIDragInteraction?
    // In home edit (jiggle) mode taps must not launch and
    // the long-press context menu must not appear; the
    // SwiftUI drag owns the icon there.
    var isEditMode = false

    private var ribbonHeight: CGFloat { iconSize * 0.28 }
    private var ribbonGlyphSize: CGFloat { iconSize * 0.16 }

    /// The icon's frame in window coordinates, for the
    /// launch zoom when a menu item launches the app.
    var currentIconRect: CGRect {
        iconContainer.convert(iconContainer.bounds, to: nil)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        iconImageView.contentMode = .scaleAspectFit
        iconImageView.isUserInteractionEnabled = false
        iconContainer.clipsToBounds = true
        iconContainer.addSubview(iconImageView)

        ribbonView.clipsToBounds = true
        ribbonView.isUserInteractionEnabled = false
        ribbonStack.axis = .horizontal
        ribbonStack.alignment = .center
        ribbonView.addSubview(ribbonStack)
        iconContainer.addSubview(ribbonView)
        // The press/launch dim is a black veil over the icon, not
        // the icon's own transparency: a transparent icon blends
        // toward the page behind it and reads as a white haze in
        // light mode (Ann 2026-11-25), while the veil darkens the
        // artwork itself on any background.
        dimOverlay.backgroundColor = .black
        dimOverlay.alpha = 0
        dimOverlay.isUserInteractionEnabled = false
        iconContainer.addSubview(dimOverlay)
        addSubview(iconContainer)

        // No double tap (Ann 2026-11-27: it went, in both
        // the grid and the list — the settings it opened
        // upstream and the windowed launch briefly tried
        // here both live in the long-press menu instead).
        // The single tap no longer waits for a double tap
        // to fail, so launches answer at once.
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap))
        singleTap.numberOfTapsRequired = 1
        addGestureRecognizer(singleTap)

        addInteraction(UIContextMenuInteraction(delegate: self))
        let drag = UIDragInteraction(delegate: self)
        drag.isEnabled = false
        addInteraction(drag)
        dragInteraction = drag
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(icon: UIImage?, iconSize: CGFloat,
                   tileSize: CGSize? = nil,
                   cornerRadius: CGFloat? = nil,
                   ribbon: RibbonSpec = RibbonSpec(),
                   isLaunching: Bool = false, app: LCAppModel? = nil,
                   menuDragItemID: String? = nil,
                   onMenuDragOffer: ((String) -> Void)? = nil,
                   onLaunch: @escaping (CGRect?) -> Void,
                   onEditModeTap: (() -> Void)? = nil,
                   onTapLocation: ((CGPoint) -> Void)? = nil,
                   snapshotPreview: Bool = false,
                   pressDim: Bool = true,
                   menuProvider: @escaping () -> UIMenu) {
        self.onLaunch = onLaunch
        self.onEditModeTap = onEditModeTap
        self.onTapLocation = onTapLocation
        self.snapshotPreview = snapshotPreview
        if self.pressDim != pressDim {
            self.pressDim = pressDim
            if !pressDim {
                isPressed = false
                optimisticLaunch = false
            }
        }
        let newTileSize = tileSize ?? CGSize(width: iconSize, height: iconSize)
        let newCornerRadius = cornerRadius
            ?? min(newTileSize.width, newTileSize.height)
                * LCHomeDesign.iconCornerFraction
        if self.tileSize != newTileSize
            || tileCornerRadius != newCornerRadius {
            self.tileSize = newTileSize
            tileCornerRadius = newCornerRadius
            setNeedsLayout()
        }
        self.menuProvider = menuProvider
        self.menuDragItemID = menuDragItemID
        self.onMenuDragOffer = onMenuDragOffer
        // The menu drag only outside edit mode: there
        // the SwiftUI drag owns the icon.
        let dragEnabled = !isEditMode && menuDragItemID != nil && onMenuDragOffer != nil
        if dragInteraction?.isEnabled != dragEnabled {
            dragInteraction?.isEnabled = dragEnabled
        }
        updateModelLaunching(isLaunching)
        if observedApp !== app {
            // A recycled host starts clean for its new app.
            observedApp = app
            clearWorkItem?.cancel()
            clearWorkItem = nil
            isPressed = false
            optimisticWorkItem?.cancel()
            optimisticWorkItem = nil
            optimisticLaunch = false
            modelEngaged = false
            // The launch flag's last change can be swallowed
            // while the launched app covers the grid — SwiftUI
            // then never re-runs configure, and the dim outlives
            // the launch until a scroll forces a repaint (Ann
            // 2026-11-25: back home the icon was still hazed;
            // scrolling or switching tabs cleared it). So the
            // host also follows the model directly and lifts the
            // dim the moment the launch really ends, covered
            // or not.
            launchSink = app?.$isAppRunning
                .receive(on: DispatchQueue.main)
                .sink { [weak self] running in
                    self?.updateModelLaunching(running)
                }
        }
        // Layout only when something layout reads
        // actually changed: configure runs on every
        // SwiftUI update of the cell, and an
        // unconditional setNeedsLayout made every
        // icon re-lay-out on every desktop frame.
        // A frame change from SwiftUI itself still
        // reaches layoutSubviews on its own, and a
        // ribbon change re-lays-out in rebuildRibbon.
        if self.iconSize != iconSize {
            self.iconSize = iconSize
            lastIcon = nil
            ribbonSpec = RibbonSpec()
            setNeedsLayout()
        }
        if lastIcon !== icon {
            lastIcon = icon
            iconImageView.image = icon
        }
        if ribbonSpec != ribbon {
            ribbonSpec = ribbon
            rebuildRibbon()
        }
        applyDim()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = tileCornerRadius
        layer.cornerCurve = .continuous
        clipsToBounds = true
        iconContainer.frame = CGRect(origin: .zero, size: tileSize)
        iconContainer.layer.cornerRadius = tileCornerRadius
        iconContainer.layer.cornerCurve = .continuous
        iconImageView.frame = iconContainer.bounds
        dimOverlay.frame = iconContainer.bounds
        ribbonView.frame = CGRect(x: 0, y: tileSize.height - ribbonHeight, width: tileSize.width, height: ribbonHeight)
        ribbonView.isHidden = !ribbonSpec.visible
        // The glass is drawn 6pt taller than the band and the band
        // clips the overflow, so the glass's bright top rim lands
        // above the visible area (Ann 2026-11-24).
        ribbonBackground?.frame = CGRect(x: 0, y: -6, width: tileSize.width, height: ribbonHeight + 6)
        ribbonStack.spacing = iconSize * 0.07
        // The glyph row is only re-measured when what it shows or
        // the size it shows at actually changed (Ann 2026-11-25:
        // re-measuring it on every layout pass did nothing —
        // remove it). The row hugs its content and sits centered
        // in the band, like the SwiftUI HStack it replaces.
        if lastRibbonMeasureSize != iconSize || lastRibbonMeasureSpec != ribbonSpec {
            lastRibbonMeasureSize = iconSize
            lastRibbonMeasureSpec = ribbonSpec
            let stackSize = ribbonStack.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
            ribbonStack.frame = CGRect(x: (iconSize - stackSize.width) / 2,
                                       y: (ribbonHeight - stackSize.height) / 2,
                                       width: stackSize.width, height: stackSize.height)
        }
    }

    private func rebuildRibbon() {
        ribbonBackground?.removeFromSuperview()
        ribbonBackground = nil
        if #available(iOS 26.0, *), SharedModel.isLiquidGlassEnabled {
            let effect = UIGlassEffect(style: .regular)
            effect.tintColor = UIColor.black.withAlphaComponent(0.3)
            let glass = UIVisualEffectView(effect: effect)
            ribbonView.insertSubview(glass, at: 0)
            ribbonBackground = glass
        } else {
            let band = UIView()
            band.backgroundColor = UIColor.black.withAlphaComponent(0.45)
            ribbonView.insertSubview(band, at: 0)
            ribbonBackground = band
        }
        for subview in ribbonStack.arrangedSubviews {
            ribbonStack.removeArrangedSubview(subview)
            subview.removeFromSuperview()
        }
        func glyph(_ systemName: String) {
            let config = UIImage.SymbolConfiguration(pointSize: ribbonGlyphSize, weight: .bold)
            let imageView = UIImageView(image: UIImage(systemName: systemName, withConfiguration: config)?
                .withTintColor(.white, renderingMode: .alwaysOriginal))
            imageView.contentMode = .center
            ribbonStack.addArrangedSubview(imageView)
        }
        // Banner order: shared, JIT, 32, lock ("32" replaces the
        // bolt for 32-bit apps — the two never show together).
        if ribbonSpec.shared { glyph("arrowshape.turn.up.left.fill") }
        if ribbonSpec.jit { glyph("bolt.fill") }
        if ribbonSpec.is32 {
            let label = UILabel()
            label.text = "32"
            label.font = .systemFont(ofSize: ribbonGlyphSize * 0.92, weight: .bold)
            label.textColor = .white
            ribbonStack.addArrangedSubview(label)
        }
        if ribbonSpec.locked { glyph("lock.fill") }
        setNeedsLayout()
    }

    // MARK: Press feedback (mirrors the home screen's:
    // the icon just dims to 0.7, no shrink, and stays
    // dimmed for the whole launch).

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        clearWorkItem?.cancel()
        clearWorkItem = nil
        if pressDim && !isEditMode {
            setPressed(true)
        }
        super.touchesBegan(touches, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        // The tap fires as the touch ends and the launch
        // latch takes over the dimming (see handleSingleTap);
        // hold the press dim a beat past the lift so the two
        // meet with no gap.
        let work = DispatchWorkItem { [weak self] in self?.setPressed(false) }
        clearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
        super.touchesEnded(touches, with: event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A scroll or the context menu taking over cancels the
        // touch: clear immediately, no linger.
        clearWorkItem?.cancel()
        clearWorkItem = nil
        setPressed(false)
        super.touchesCancelled(touches, with: event)
    }

    private func setPressed(_ pressed: Bool) {
        isPressed = pressed
        applyDim()
    }

    /// The model's launch flag, from configure or from the
    /// direct subscription — the handover point for the
    /// optimistic latch. When the flag comes on, the model
    /// owns the dim and the latch steps aside; when it goes
    /// off again after having been on, the launch is over.
    private func updateModelLaunching(_ running: Bool) {
        if running {
            modelEngaged = true
            optimisticWorkItem?.cancel()
            optimisticWorkItem = nil
            optimisticLaunch = false
        } else if modelEngaged {
            modelEngaged = false
        }
        isLaunching = running
        applyDim()
    }

    private func applyDim() {
        let dimmed = pressDim && (isPressed || isLaunching || optimisticLaunch) && !inMenu
        let alpha: CGFloat = dimmed ? 0.3 : 0
        if dimOverlay.alpha != alpha {
            dimOverlay.alpha = alpha
        }
    }

    // MARK: Taps

    /// Latch the launch dim NOW, before the launch flow
    /// starts: the model's flag only engages halfway
    /// through runApp, and the press dim's linger may
    /// already be spent by the time it does — the gap
    /// between them was the flash (Ann 2026-11-27). The
    /// latch hands over when the flag engages (see
    /// updateModelLaunching); the 2s safety release
    /// covers launches that never engage it (the app was
    /// already on stage, auth was declined, the
    /// run-anyway alert was dismissed).
    private func latchLaunchDim() {
        optimisticLaunch = true
        applyDim()
        optimisticWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.optimisticLaunch = false
            self.applyDim()
        }
        optimisticWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    @objc private func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
        if isEditMode {
            onEditModeTap?()
            return
        }
        // Only real launches latch the dim: widgets
        // and folders open nothing over the tile, so
        // a latch just left them black for 2s.
        if !snapshotPreview {
            latchLaunchDim()
        }
        // A tile with places of its own (a large
        // folder's quadrants) routes by where the tap
        // landed; everything else launches whole.
        if let onTapLocation {
            onTapLocation(recognizer.location(in: self))
            return
        }
        // The tapped icon's frame in window coordinates: the
        // launch zoom grows out of it.
        onLaunch?(currentIconRect)
    }

    // MARK: Context menu

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        guard !isEditMode else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            self?.menuProvider?()
        }
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                previewForHighlightingMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? {
        // The lift shows this view undimmed even if it was pressed
        // (or mid-launch) when the hold began.
        inMenu = true
        applyDim()
        return targetedPreview()
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                previewForDismissingMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? {
        // Reuse the highlight snapshot: re-shooting
        // under the menu's dim backdrop baked a dark
        // square tile into the dismiss preview.
        targetedPreview(reuseCached: true)
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                willEndFor configuration: UIContextMenuConfiguration,
                                animator: UIContextMenuInteractionAnimating?) {
        // Lift the dim only after the dismiss flight
        // lands: clearing it at willEnd repainted the
        // real tile under the returning preview and
        // the tile jittered as the menu closed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            [weak self] in
            self?.inMenu = false
            self?.previewSnapshotView?.removeFromSuperview()
            self?.previewSnapshotView = nil
            self?.applyDim()
        }
    }

    private func targetedPreview(reuseCached: Bool = false) -> UITargetedPreview {
        layoutIfNeeded()
        // The visible shape is exactly the tile's
        // rounded rect, so the platter has nothing
        // extra to show or clip — no square plate
        // behind the icon while the menu lifts it.
        // Shadow follows the same path: an unset
        // shadowPath projects the square bounds.
        let params = UIPreviewParameters()
        let path = UIBezierPath(
            roundedRect: CGRect(origin: .zero, size: tileSize),
            cornerRadius: tileCornerRadius
        )
        params.visiblePath = path
        // No shadow outline on snapshot tiles: the
        // shadow path drew a bright ring around the
        // glass folder while its menu was up.
        params.shadowPath = snapshotPreview ? UIBezierPath() : path
        params.backgroundColor = .clear
        if snapshotPreview,
           let image = reuseCached ? (cachedPreviewImage ?? tileSnapshot())
                                   : tileSnapshot() {
            cachedPreviewImage = image
            // Same lift as an app icon: the snapshot goes
            // INTO this host and the preview is the host
            // itself, so the system platter magnification
            // that lifts apps lifts folders/widgets too.
            // A detached enlarged UIImageView preview was
            // normalised back to tile size by the system —
            // no magnification ever showed.
            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleToFill
            imageView.frame = iconContainer.bounds
            imageView.layer.cornerRadius = tileCornerRadius
            imageView.layer.cornerCurve = .continuous
            imageView.clipsToBounds = true
            imageView.isUserInteractionEnabled = false
            iconContainer.addSubview(imageView)
            previewSnapshotView?.removeFromSuperview()
            previewSnapshotView = imageView
        }
        return UITargetedPreview(view: self, parameters: params)
    }

    /// The tile as drawn right now, cropped from the
    /// window to this host's frame. The press dim is
    /// already lifted (inMenu), so the snapshot is
    /// the tile undimmed, as the lift shows it.
    private func tileSnapshot() -> UIImage? {
        guard let window, tileSize.width > 0, tileSize.height > 0
        else { return nil }
        let frameInWindow = convert(bounds, to: window)
        let format = UIGraphicsImageRendererFormat()
        format.scale = window.screen.scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: tileSize,
                                               format: format)
        // Host hidden so its dim layer is not baked
        // in; clip to the tile's rounded rect so the
        // image corners are truly transparent rather
        // than wallpaper squares relying on the
        // system's mask.
        let wasHidden = isHidden
        isHidden = true
        defer { isHidden = wasHidden }
        return renderer.image { context in
            UIBezierPath(roundedRect: CGRect(origin: .zero,
                                             size: tileSize),
                         cornerRadius: tileCornerRadius).addClip()
            // Exact crop, no inset stretch: the
            // stretched snapshot shifted its contents
            // against the real tile at handover and
            // the tile jittered as the menu closed.
            // The ring is handled by the empty
            // shadowPath + visiblePath clip.
            context.cgContext.translateBy(
                x: -frameInWindow.minX,
                y: -frameInWindow.minY)
            window.drawHierarchy(in: window.bounds,
                                 afterScreenUpdates: false)
        }
    }

    // MARK: Dragging out of the menu

    /// The finger drags the lifted icon out of its
    /// menu: offer the drag, and the desktop's drop
    /// target takes it from there — entering edit
    /// mode with the icon in hand, as on iOS. UIKit
    /// draws nothing under the finger; the desktop's
    /// own ghost follows it.
    func dragInteraction(_ interaction: UIDragInteraction,
                         itemsForBeginning session: UIDragSession) -> [UIDragItem] {
        guard !isEditMode, let menuDragItemID, let onMenuDragOffer else { return [] }
        onMenuDragOffer(menuDragItemID)
        let item = UIDragItem(itemProvider: LCHomeMenuDrag.provider())
        item.previewProvider = {
            UIDragPreview(view: UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1)))
        }
        return [item]
    }
}

/// SwiftUI wrapper for LCGridIconHostView; also builds the
/// long-press menu as a UIMenu. Edit mode starts from the
/// menu's "编辑主屏幕" or by dragging the icon out of
/// the menu, as on iOS — holding an icon never starts
/// the jiggle by itself. The Dock's app icons use this
/// same host, so their long-press menu is the desktop's,
/// item for item.
struct LCGridIconHost: UIViewRepresentable {
    let app: LCAppModel
    let iconSize: CGFloat
    let darkModeIcon: Bool
    let actions: LCAppGridActions
    var isEditMode: Bool = false
    var onMenuDragOffer: ((String) -> Void)? = nil
    var onEditModeTap: (() -> Void)? = nil
    let onUninstall: () -> Void

    func makeUIView(context: Context) -> LCGridIconHostView {
        let view = LCGridIconHostView()
        configure(view)
        return view
    }

    func updateUIView(_ uiView: LCGridIconHostView, context: Context) {
        configure(uiView)
    }

    private func configure(_ view: LCGridIconHostView) {
        view.isEditMode = isEditMode
        view.configure(
            icon: app.appInfo.iconIsDarkIcon(darkModeIcon),
            iconSize: iconSize,
            ribbon: .init(shared: app.uiIsShared,
                          jit: app.uiIsJITNeeded && !app.uiIs32bit,
                          is32: app.uiIs32bit,
                          locked: app.uiIsLocked && !app.uiIsHidden),
            isLaunching: app.isAppRunning,
            app: app,
            menuDragItemID: onMenuDragOffer == nil ? nil : "app:\(app.appInfo.relativeBundlePath ?? "")",
            onMenuDragOffer: onMenuDragOffer,
            onLaunch: { rect in actions.onLaunch(app, rect) },
            onEditModeTap: onEditModeTap,
            menuProvider: { [weak view] in
                Self.buildMenu(app: app, actions: actions,
                               iconRect: view?.currentIconRect, onUninstall: onUninstall)
            }
        )
    }

    private static func buildMenu(app: LCAppModel, actions: LCAppGridActions,
                                  iconRect: CGRect?, onUninstall: @escaping () -> Void) -> UIMenu {
        var rest: [UIMenuElement] = []
        if !app.uiIsShared, app.uiSelectedContainer != nil {
            rest.append(UIAction(title: "lc.appBanner.openDataFolder".loc,
                                 image: UIImage(systemName: "folder")) { _ in
                actions.onOpenDataFolder(app)
            })
        }
        if #available(iOS 16.0, *) {
            // The toggle item names the mode it launches
            // INTO (Ann 2026-11-27: the upstream titles
            // "Run" / "Multitask" hid that the first is a
            // single-task launch).
            rest.append(UIAction(
                title: app.shouldLaunchInMultitaskMode ? "lc.appBanner.runSingleTask".loc : "lc.appBanner.runMultitask".loc,
                image: UIImage(systemName: app.shouldLaunchInMultitaskMode ? "play.fill" : "macwindow.badge.plus")
            ) { _ in
                actions.onLaunchMultitaskToggle(app, iconRect)
            })
            rest.append(UIAction(
                title: "lc.appBanner.runSmallWindow".loc,
                image: UIImage(systemName: "macwindow")
            ) { _ in
                actions.onLaunchSmallWindow(app, iconRect)
            })
        }
        rest.append(UIMenu(title: "lc.appBanner.addToHomeScreen".loc,
                           image: UIImage(systemName: "plus.app"),
                           children: [
                            UIAction(title: "lc.appBanner.copyLaunchUrl".loc,
                                     image: UIImage(systemName: "link")) { _ in
                                actions.onCopyLaunchUrl(app)
                            },
                            UIAction(title: "lc.appBanner.saveAppIcon".loc,
                                     image: UIImage(systemName: "square.and.arrow.down")) { _ in
                                Task { await actions.onSaveIcon(app) }
                            },
                            UIAction(title: "lc.appBanner.createAppClip".loc,
                                     image: UIImage(systemName: "appclip")) { _ in
                                Task { await actions.onCreateAppClip(app) }
                            },
                           ]))
        rest.append(UIAction(title: "App 设置",
                             image: UIImage(systemName: "gear")) { _ in
            actions.onOpenSettings(app)
        })
        // Edit mode starts here, after the menu closes —
        // never from the long press itself.
        rest.append(UIAction(title: "编辑主屏幕",
                             image: UIImage(systemName: "pencil")) { _ in
            actions.onEnterEditMode()
        })
        if !app.uiIsShared {
            rest.append(UIAction(title: "lc.appBanner.uninstall".loc,
                                 image: UIImage(systemName: "trash"),
                                 attributes: .destructive) { _ in
                onUninstall()
            })
        }
        if app.uiContainers.count > 1 {
            let containers = UIMenu(title: "Containers", children: app.uiContainers.map { container in
                UIAction(title: container.name,
                         state: container == app.uiSelectedContainer ? .on : .off) { _ in
                    app.uiSelectedContainer = container
                }
            })
            // An inline group renders with separators around it —
            // the UIMenu form of the SwiftUI menu's Divider below
            // the Containers submenu.
            return UIMenu(children: [containers, UIMenu(title: "", options: .displayInline, children: rest)])
        }
        return UIMenu(children: rest)
    }
}

/// Settings' icon in the apps' own UIKit host, so
/// its long press lifts and menus exactly as an
/// app's does — the same glass, the same rounded
/// preview, no square plate — instead of SwiftUI's
/// contextMenu, whose platter and shape were its
/// own. The menu is the one item Settings has
/// always offered, built as the apps' item is.
struct LCGridSettingsIconHost: View {
    let iconSize: CGFloat
    let darkModeIcon: Bool
    var isEditMode = false
    var menuDragItemID: String? = nil
    var onMenuDragOffer: ((String) -> Void)? = nil
    var onEditModeTap: (() -> Void)? = nil
    let onOpen: () -> Void
    let onEnterEditMode: () -> Void

    @ObservedObject private var systemIcon = LCHomeSystemSettingsIcon.shared

    var body: some View {
        LCGridSettingsIconHostRepresentable(
            iconSize: iconSize, darkModeIcon: darkModeIcon,
            isEditMode: isEditMode,
            menuDragItemID: menuDragItemID,
            onMenuDragOffer: onMenuDragOffer,
            onEditModeTap: onEditModeTap,
            onOpen: onOpen, onEnterEditMode: onEnterEditMode)
            .onAppear { systemIcon.load() }
    }
}

private struct LCGridSettingsIconHostRepresentable: UIViewRepresentable {
    let iconSize: CGFloat
    let darkModeIcon: Bool
    var isEditMode = false
    var menuDragItemID: String? = nil
    var onMenuDragOffer: ((String) -> Void)? = nil
    var onEditModeTap: (() -> Void)? = nil
    let onOpen: () -> Void
    let onEnterEditMode: () -> Void

    func makeUIView(context: Context) -> LCGridIconHostView {
        let view = LCGridIconHostView()
        // The cell around it carries the label.
        view.isAccessibilityElement = false
        configure(view)
        return view
    }

    func updateUIView(_ uiView: LCGridIconHostView, context: Context) {
        configure(uiView)
    }

    private func configure(_ view: LCGridIconHostView) {
        view.isEditMode = isEditMode
        view.configure(
            icon: LCHomeSettingsArtwork.uiImage(size: iconSize,
                                                isDark: darkModeIcon),
            iconSize: iconSize,
            menuDragItemID: menuDragItemID,
            onMenuDragOffer: onMenuDragOffer,
            onLaunch: { _ in onOpen() },
            onEditModeTap: onEditModeTap,
            menuProvider: {
                UIMenu(children: [
                    UIAction(title: "编辑主屏幕",
                             image: UIImage(systemName: "pencil")) { _ in
                        onEnterEditMode()
                    },
                ])
            })
    }
}

/// A folder or widget tile's long-press host: the
/// tile itself stays SwiftUI (glass, minis, live
/// faces, resize morphs) and this transparent host
/// stands over it carrying the tap, the menu and
/// the drag out of the menu, in the apps' own
/// UIKit form — SwiftUI's contextMenu lifted these
/// tiles on a square plate; the host's preview is
/// the rounded tile itself.
struct LCGridTileMenuHost: UIViewRepresentable {
    let tileSize: CGSize
    let cornerRadius: CGFloat
    var isEditMode = false
    var menuDragItemID: String? = nil
    var onMenuDragOffer: ((String) -> Void)? = nil
    var onEditModeTap: (() -> Void)? = nil
    var onTapLocation: ((CGPoint) -> Void)? = nil
    var pressDim = true
    let onTap: () -> Void
    let menuProvider: () -> UIMenu

    func makeUIView(context: Context) -> LCGridIconHostView {
        let view = LCGridIconHostView()
        view.isAccessibilityElement = false
        configure(view)
        return view
    }

    func updateUIView(_ uiView: LCGridIconHostView, context: Context) {
        configure(uiView)
    }

    private func configure(_ view: LCGridIconHostView) {
        view.isEditMode = isEditMode
        view.configure(
            icon: nil,
            iconSize: min(tileSize.width, tileSize.height),
            tileSize: tileSize,
            cornerRadius: cornerRadius,
            menuDragItemID: menuDragItemID,
            onMenuDragOffer: onMenuDragOffer,
            onLaunch: { _ in onTap() },
            onEditModeTap: onEditModeTap,
            onTapLocation: onTapLocation,
            snapshotPreview: true,
            pressDim: pressDim,
            menuProvider: menuProvider)
    }
}

/// One app on the desktop (or in a folder): icon, name,
/// and in edit mode the minus badge and the jiggle.
struct LCAppGridCell: View {
    @ObservedObject var app: LCAppModel
    let iconSize: CGFloat
    let darkModeIcon: Bool
    let actions: LCAppGridActions
    var isEditMode: Bool = false
    /// Jiggling can pause for the icon being dragged
    /// while the rest keep wobbling.
    var isJiggling: Bool? = nil
    /// Merge-target scale for the artwork alone:
    /// the label and minus badge never scale.
    var artworkScale: CGFloat = 1
    /// Where the minus badge sits from the cell's
    /// leading edge: just outside the icon's top-left
    /// corner, which depends on the cell's width.
    var minusLeading: CGFloat = 6
    /// Offered a drag out of the long-press menu, on
    /// the desktop only (see LCGridIconHostView).
    var onMenuDragOffer: ((String) -> Void)? = nil
    let onUninstall: () -> Void

    var body: some View {
        VStack(spacing: LCHomeDesign.labelSpacing) {
            LCGridIconHost(app: app,
                           iconSize: iconSize,
                           darkModeIcon: darkModeIcon,
                           actions: actions,
                           isEditMode: isEditMode,
                           onMenuDragOffer: onMenuDragOffer,
                           onUninstall: onUninstall)
                .frame(width: iconSize, height: iconSize)
                .scaleEffect(artworkScale)

            // White 12pt medium with a soft shadow, one
            // line, as on the iOS home screen
            // (HomeDesign label* values).
            Text(app.displayName)
                .font(.system(size: LCHomeDesign.labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: LCHomeDesign.labelShadow, radius: LCHomeDesign.labelShadowRadius, y: 1)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: LCHomeDesign.labelLineHeight, alignment: .top)
                // While this icon is the merge target
                // its label leaves: the dragged icon
                // stands over it, and two labels in the
                // same place read as one smear.
                .opacity(artworkScale == 1 ? 1 : 0)
        }
        .frame(maxWidth: .infinity)
        // Signing progress over the icon, as iOS
        // draws an installing app (old zc HomeAppIcon):
        // dimmed, with the clear ring and wedge.
        .overlay(alignment: .top) {
            // The pie is part of the artwork, so it
            // scales with it; the badge below does not.
            LCHomeSigningPie(app: app, iconSize: iconSize)
                .scaleEffect(artworkScale)
        }
        // Edit-mode minus badge (old zc HomeMinusBadge:
        // 22pt light-gray circle, black minus, on the
        // icon's top-left corner), tapping it runs the
        // same uninstall flow as the long-press menu.
        // A shared app has none, as in its menu and in
        // old zc: it must be made private again in its
        // settings first. The badge's 44pt touch frame
        // offsets 11pt further than the drawn circle
        // used to, keeping the circle where it was.
        .overlay(alignment: .topLeading) {
            if isEditMode && !app.uiIsShared {
                LCHomeMinusBadge(title: app.displayName, action: onUninstall)
                    .offset(x: minusLeading - 11, y: -19)
            }
        }
        // Home-screen jiggle (old zc HomeJiggle): tilt
        // plus two shifts, each icon out of step.
        .lcHomeJiggle(isActive: isJiggling ?? isEditMode, seed: lcHomeStableSeed(app.appInfo.relativeBundlePath ?? ""),
                      tileHeight: iconSize)
    }
}

/// The signing progress pie over an existing app's
/// icon while it signs (old zc HomeAppIcon), on the
/// desktop and in the Dock. Observes the app itself
/// so the wedge moves without the whole desktop
/// re-rendering.
struct LCHomeSigningPie: View {
    @ObservedObject var app: LCAppModel
    let iconSize: CGFloat

    var body: some View {
        if app.isSigningInProgress {
            LCHomeProgressPie(
                progress: app.signProgress,
                cornerRadius: iconSize * LCHomeDesign.iconCornerFraction)
                .frame(width: iconSize, height: iconSize)
                .transition(.opacity)
        }
    }
}

/// The icon that holds a new app's place while it
/// downloads and installs, as iOS and old zc
/// (HomeInstallingIcon) show one: a dimmed tile
/// with the progress pie, named "Loading…" while
/// the IPA downloads and "Installing…" while it is
/// unpacked and signed. It stands in the slot the
/// finished app will take, from the moment the
/// install starts.
struct LCHomeInstallingCell: View {
    let progress: Double
    let isDownloading: Bool
    let iconSize: CGFloat

    var body: some View {
        let title = isDownloading ? "lc.common.loading".loc : "安装中…"
        VStack(spacing: LCHomeDesign.labelSpacing) {
            RoundedRectangle(cornerRadius: iconSize * LCHomeDesign.iconCornerFraction)
                .fill(LCHomeDesign.iconPlaceholder)
                .frame(width: iconSize, height: iconSize)
                .overlay {
                    LCHomeProgressPie(
                        progress: progress,
                        cornerRadius: iconSize * LCHomeDesign.iconCornerFraction)
                }
            Text(title)
                .font(.system(size: LCHomeDesign.labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: LCHomeDesign.labelShadow,
                        radius: LCHomeDesign.labelShadowRadius, y: 1)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity,
                       minHeight: LCHomeDesign.labelLineHeight,
                       alignment: .top)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text("\(Int(min(max(progress, 0), 1) * 100))%"))
    }
}

/// A locked hidden app's placeholder tile.
struct LCAppGridSkeletonCell: View {
    var iconSize: CGFloat = 64

    var body: some View {
        VStack(spacing: LCHomeDesign.labelSpacing) {
            RoundedRectangle(cornerRadius: iconSize * LCHomeDesign.iconCornerFraction)
                .fill(Color.white.opacity(0.22))
                .frame(width: iconSize, height: iconSize)
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.white.opacity(0.22))
                .frame(width: iconSize * 0.7, height: 10)
                .frame(minHeight: LCHomeDesign.labelLineHeight, alignment: .top)
        }
    }
}

// MARK: - Icon export helper

/// Presents a document picker to export a generated app icon, mirroring what
/// the banner view controller does for "Save App Icon".
final class LCIconExportHelper: NSObject, UIDocumentPickerDelegate {
    private static let shared = LCIconExportHelper()
    private var temporaryDirectory: URL?

    static func exportPNG(imageData: Data, fileName: String) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent(fileName)
        try imageData.write(to: fileURL, options: .atomic)
        shared.temporaryDirectory = directory

        DispatchQueue.main.async {
            guard let presenter = Self.topViewController(), presenter.presentedViewController == nil else {
                shared.cleanup()
                return
            }
            let picker = UIDocumentPickerViewController(forExporting: [fileURL], asCopy: true)
            picker.delegate = shared
            presenter.present(picker, animated: true)
        }
    }

    static func topViewController() -> UIViewController? {
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
        var controller = keyWindow?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }

    private func cleanup() {
        if let temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
        temporaryDirectory = nil
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        cleanup()
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        cleanup()
    }
}

/// Folder rename field with its own draft and
/// focus: commits on submit, focus loss and
/// disappear (blank-tap close unmounts it), resigns
/// on submit so the keyboard never lingers over
/// the grid eating taps.
struct LCHomeFolderTitleField: View {
    let initialName: String
    let onCommit: (String) -> Void
    let onFocusChange: (Bool) -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("文件夹", text: $draft)
            .font(.system(size: LCHomeDesign.folderTitleSize,
                          weight: .bold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .submitLabel(.done)
            .focused($focused)
            .onSubmit {
                onCommit(draft)
                focused = false
            }
            .onChange(of: focused) { isFocused in
                onFocusChange(isFocused)
                if !isFocused {
                    onCommit(draft)
                }
            }
            .onAppear { draft = initialName }
            .onDisappear {
                onFocusChange(false)
                onCommit(draft)
            }
            .padding(.trailing, 44)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .trailing) {
                if !draft.isEmpty {
                    Button {
                        draft = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.monochrome)
                            .foregroundStyle(Color.white.opacity(0.6))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("清除文件夹名称"))
                }
            }
    }
}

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
    /// Kept for the caller's bookkeeping; running apps
    /// no longer wear a red close badge on the desktop.
    let isRunning: (LCAppModel) -> Bool
    let onCloseRunning: (LCAppModel) -> Void
    /// "编辑主屏幕" in an icon's long-press menu. The
    /// caller starts jiggle mode once the menu has
    /// closed, so the preview does not land on icons
    /// already tilting.
    let onEnterEditMode: () -> Void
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
    let onUnlockHidden: () -> Void
    /// Edit mode at once: a long press on empty
    /// desktop, the empty desktop's button.
    let onEnterEditMode: () -> Void
    /// Edit mode from a menu item, once the menu has
    /// closed (see LCAppGridActions.onEnterEditMode).
    let onEnterEditModeAfterMenu: () -> Void
    /// The shared edit-mode drag (desktop and Dock
    /// feed it; this view resolves what it hovers and
    /// where it lands), the way to open Settings,
    /// and reports of paging (so the search pill can
    /// show its dots), of a folder opening (so the
    /// Dock and pill step aside), and of Settings'
    /// icon frame when it stands here instead of in
    /// the Dock (so Settings can zoom out of it).
    @ObservedObject var dragCoordinator: LCHomeDragCoordinator
    let onOpenSettingsHome: () -> Void
    var onPagingChanged: (Bool) -> Void = { _ in }
    var onFolderOpenChanged: (Bool) -> Void = { _ in }
    var onSettingsIconFrame: (CGRect) -> Void = { _ in }

    // Dragging in edit mode: the slot the drag would
    // land in, and the timers that turn a hold over
    // an icon into a folder and a hold at a screen
    // edge into a page turn.
    @State private var hoverIndex: Int?
    @State private var folderPreviewWorkItem: DispatchWorkItem?
    @State private var folderArmWorkItem: DispatchWorkItem?
    @State private var edgeWorkItem: DispatchWorkItem?
    @State private var edgeDirection = 0
    // Paging: the finger's sideways travel while
    // swiping, and the fresh page past the last one
    // that exists only while an icon is dragged to
    // the edge to make it.
    @State private var pageDragOffset: CGFloat = 0
    @State private var showsExtraPage = false
    /// A page swipe's locked direction and the travel
    /// at which it locked, so the pages follow the
    /// finger from where the swipe was recognised
    /// instead of jumping by the recognition distance.
    @State private var pageSwipeAxis: PageSwipeAxis = .undecided
    @State private var pageSwipeLockTravel: CGFloat = 0

    private enum PageSwipeAxis {
        case undecided, horizontal, vertical
    }

    // The open folder, if any.
    @State private var openFolderID: String?
    @State private var folderEditing = false
    @State private var folderNameDraft = ""
    @State private var panelFrame: CGRect = .zero
    @State private var folderDragAppID: String?
    @State private var folderDragTranslation: CGSize = .zero

    private let columns = 4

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

    private var appByID: [String: LCAppModel] {
        Dictionary(apps.map { (appID($0), $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var visibleAppIDs: [String] {
        apps.map { appID($0) }.filter { !$0.isEmpty }
    }

    /// Layout items that still resolve to real apps.
    /// Reconcile keeps the store clean; this filter only
    /// covers the beat between an uninstall and the
    /// next reconcile.
    private var items: [LCHomeLayoutItem] {
        let byID = appByID
        return layoutStore.items.compactMap { item in
            switch item {
            case .app(let id):
                return byID[id] == nil ? nil : item
            case .folder(var folder):
                folder.appIDs = folder.appIDs.filter { byID[$0] != nil }
                return folder.appIDs.isEmpty ? nil : .folder(folder)
            case .settings, .empty:
                return item
            }
        }
    }

    /// Hidden apps get pages of their own after the
    /// desktop's, unless strict hiding keeps them
    /// invisible until unlocked.
    private var hiddenPagesVisible: Bool {
        !hiddenApps.isEmpty && (!strictHiding || isHiddenUnlocked)
    }

    private var normalPageCount: Int {
        max(1, (items.count + perPage - 1) / perPage)
    }

    private var hiddenPageCount: Int {
        hiddenPagesVisible ? (hiddenApps.count + perPage - 1) / perPage : 0
    }

    private var pageCount: Int {
        normalPageCount + (showsExtraPage ? 1 : 0) + hiddenPageCount
    }

    /// The same count for the search pill's dots,
    /// computed by the caller that owns the pill.
    static func pageCount(itemCount: Int, hiddenCount: Int, hiddenVisible: Bool, screenSize: CGSize) -> Int {
        let perPage = 4 * LCHomeDesign.rows(screenSize: screenSize)
        let normal = max(1, (itemCount + perPage - 1) / perPage)
        let hidden = hiddenVisible && hiddenCount > 0 ? (hiddenCount + perPage - 1) / perPage : 0
        return normal + hidden
    }

    var body: some View {
        ZStack {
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
                .accessibilityHidden(true)

            // The pages in a row, offset to the one
            // showing. Every page stays in the hierarchy
            // (a handful of pages of icons is cheap), so
            // an icon being dragged keeps its gesture
            // when the page turns under it, and the
            // ghost above follows the finger across.
            HStack(spacing: 0) {
                ForEach(0..<pageCount, id: \.self) { page in
                    pageView(page)
                        .frame(width: screenSize.width, height: screenSize.height)
                }
            }
            .frame(width: screenSize.width, height: screenSize.height, alignment: .leading)
            .offset(x: -CGFloat(currentPage) * screenSize.width + pageDragOffset)
            .clipped()
            // Pages run edge to edge: firstRowTop and
            // the drag's slot math are screen
            // coordinates, not safe-area ones.
            .ignoresSafeArea(.container)

            if let openFolderID, let folder = layoutStore.folder(withID: openFolderID) {
                folderPanel(folder)
                    .transition(.opacity.combined(with: .scale(scale: 0.88)))
                    .zIndex(20)
            }
        }
        // The page swipe lives on the whole screen, not
        // the offset pages row (whose hit area would
        // slide off screen with it). Icon drags in edit
        // mode outrank it; taps and long presses on
        // icons are untouched.
        .contentShape(Rectangle())
        .gesture(pageSwipeGesture, including: openFolderID == nil ? .all : .none)
        .onAppear {
            layoutStore.reconcile(visibleAppIDs: visibleAppIDs, prune: pruneLayout)
            clampPage()
        }
        .onChange(of: visibleAppIDs.joined(separator: "\n")) { _ in
            layoutStore.reconcile(visibleAppIDs: visibleAppIDs, prune: pruneLayout)
        }
        .onChange(of: pageCount) { _ in clampPage() }
        .onChange(of: isEditMode) { editing in
            // An open folder edits with the desktop:
            // its name field and minus badges follow
            // edit mode, as in the screenshots.
            folderEditing = editing && openFolderID != nil
            if !editing {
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
            if let openFolderID, layoutStore.folder(withID: openFolderID) == nil {
                setOpenFolder(nil)
                folderEditing = false
            }
        }
        // The shared drag: wherever the icon was picked
        // up (a page here, or the Dock), this view
        // works out what it hovers and resolves the
        // drop when the finger lifts.
        .onChange(of: dragCoordinator.location) { location in
            if dragCoordinator.isDragging {
                updateDragHover(at: location)
            }
        }
        .onChange(of: dragCoordinator.draggingItemID) { _ in
            if dragCoordinator.isDragging {
                updateDragHover(at: dragCoordinator.location)
            }
        }
        .onChange(of: dragCoordinator.dropGeneration) { _ in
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
    }

    /// Swiping between pages, following the finger
    /// the whole way. It lives on the whole screen,
    /// under the icons: an edit-mode icon drag
    /// outranks it (high priority on the cell), a tap
    /// or long press on an icon is untouched, and a
    /// sideways pull anywhere else turns the page
    /// with a rubber band at the ends.
    private var pageSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                guard !dragCoordinator.isDragging, openFolderID == nil else {
                    pageDragOffset = 0
                    return
                }
                let dx = value.translation.width
                let dy = value.translation.height
                if pageSwipeAxis == .undecided {
                    // Lock the direction on the first
                    // clear travel. A mostly-vertical
                    // pull is not a page swipe at all;
                    // a horizontal one follows from
                    // here, with the lock travel taken
                    // off so the pages do not jump by
                    // the distance it took to recognise
                    // the swipe — that jump, and the
                    // old 14pt minimum distance before
                    // anything moved, was the stiffness.
                    guard max(abs(dx), abs(dy)) > 6 else { return }
                    pageSwipeAxis = abs(dx) > abs(dy) ? .horizontal : .vertical
                    pageSwipeLockTravel = dx
                }
                guard pageSwipeAxis == .horizontal else { return }
                onPagingChanged(true)
                let travel = dx - pageSwipeLockTravel
                if (currentPage == 0 && travel > 0) || (currentPage >= pageCount - 1 && travel < 0) {
                    // Rubber band at the ends.
                    pageDragOffset = travel * 0.35
                } else {
                    pageDragOffset = travel
                }
            }
            .onEnded { value in
                onPagingChanged(false)
                let wasHorizontal = pageSwipeAxis == .horizontal
                pageSwipeAxis = .undecided
                pageSwipeLockTravel = 0
                guard wasHorizontal, !dragCoordinator.isDragging else {
                    if pageDragOffset != 0 {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                            pageDragOffset = 0
                        }
                    }
                    return
                }
                let predicted = value.predictedEndTranslation.width
                var target = currentPage
                if predicted < -60 || value.translation.width < -screenSize.width * 0.28 {
                    target += 1
                } else if predicted > 60 || value.translation.width > screenSize.width * 0.28 {
                    target -= 1
                }
                target = min(max(target, 0), max(pageCount - 1, 0))
                // Settle from wherever the finger left
                // the pages: the offset and the page
                // animate together, so there is no
                // snap at the handover.
                withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
                    currentPage = target
                    pageDragOffset = 0
                }
            }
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

    private func desktopPage(_ page: Int) -> some View {
        ZStack {
            VStack(spacing: layout.rowPitch - cellHeight) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<columns, id: \.self) { column in
                            let index = page * perPage + row * columns + column
                            if index < items.count {
                                itemCell(items[index], index: index, page: page)
                            } else {
                                Color.clear
                                    .frame(width: cellWidth, height: cellHeight)
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                }
            }
            .padding(.top, layout.firstRowTop)
            .padding(.horizontal, pagePadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if items.isEmpty && page == 0 {
                // Nothing installed yet: the way in is
                // edit mode's install menu, so offer it
                // plainly instead of an empty desktop.
                VStack(spacing: 12) {
                    Text("还没有 App")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .shadow(color: LCHomeDesign.labelShadow, radius: LCHomeDesign.labelShadowRadius, y: 1)
                    Button(action: onEnterEditMode) {
                        Text("编辑主屏幕")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .frame(height: 34)
                            .lcHomeGlass(cornerRadius: 17, isCapsule: true)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// A hidden-apps page: the apps themselves once
    /// unlocked, skeleton tiles behind a lock before
    /// that (tapping anywhere asks to unlock). No title
    /// takes desktop space; the lock capsule sits in
    /// the middle of its own page only.
    private func hiddenPage(_ hiddenPage: Int) -> some View {
        let start = hiddenPage * perPage
        let pageApps = Array(hiddenApps.dropFirst(start).prefix(perPage))
        return ZStack {
            VStack(spacing: layout.rowPitch - cellHeight) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<columns, id: \.self) { column in
                            let index = row * columns + column
                            if index < pageApps.count {
                                if isHiddenUnlocked {
                                    LCAppGridCell(
                                        app: pageApps[index],
                                        iconSize: layout.iconSize,
                                        darkModeIcon: darkModeIcon,
                                        actions: actions,
                                        isEditMode: isEditMode,
                                        minusLeading: (cellWidth - layout.iconSize) / 2 - 8,
                                        onUninstall: { runUninstallFlow(pageApps[index]) }
                                    )
                                    .frame(width: cellWidth, height: cellHeight)
                                } else {
                                    LCAppGridSkeletonCell(iconSize: layout.iconSize)
                                        .frame(width: cellWidth, height: cellHeight)
                                }
                            } else {
                                Color.clear
                                    .frame(width: cellWidth, height: cellHeight)
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                }
            }
            .padding(.top, layout.firstRowTop)
            .padding(.horizontal, pagePadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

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
            }
        }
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
        let isDragging = dragCoordinator.draggingItemID == item.id
        let isFolderCandidate = dragCoordinator.folderCandidateID == item.id
        let isFolderPreview = dragCoordinator.folderPreviewID == item.id
        let isFolderTarget = dragCoordinator.folderTargetID == item.id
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
                        isJiggling: isEditMode && !isDragging && !isFolderCandidate,
                        minusLeading: (cellWidth - layout.iconSize) / 2 - 8,
                        onMenuDragOffer: { itemID in
                            dragCoordinator.offerMenuDrag(itemID: itemID)
                        },
                        onUninstall: { runUninstallFlow(app) }
                    )
                }
            case .folder(let folder):
                folderCell(folder, isDragging: isDragging, isFolderCandidate: isFolderCandidate)
            case .settings:
                settingsCell(isDragging: isDragging)
            case .empty:
                Color.clear
                    .allowsHitTesting(false)
            }
        }
        .frame(width: cellWidth, height: cellHeight)
        // Held over this icon, the folder it would
        // become previews in its place: the frosted
        // tile with both icons small inside, growing
        // as the hold arms. This is the feedback that
        // says "let go and they fold together".
        .overlay(alignment: .top) {
            if isFolderPreview || isFolderTarget {
                folderPreviewTile(target: item)
                    // Grow around the icon's center,
                    // not the cell's: the tile stays
                    // where the icon stood.
                    .scaleEffect(isFolderTarget ? 1.25 : 1.18,
                                 anchor: UnitPoint(x: 0.5, y: layout.iconSize / 2 / cellHeight))
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        // Neighbors slide aside to preview the drop
        // while one icon is dragged over them — but
        // not while a folder is forming: the target
        // must stay under the finger, or the hold
        // keeps resetting as it slides away.
        .offset(previewOffset(index: index, page: page))
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: hoverIndex)
        .animation(.spring(response: 0.3, dampingFraction: 0.72), value: dragCoordinator.folderPreviewID)
        .animation(.spring(response: 0.3, dampingFraction: 0.72), value: dragCoordinator.folderTargetID)
        .scaleEffect(isFolderCandidate && !isFolderPreview ? 1.06 : 1)
        // The dragged icon itself is the ghost above
        // everything; its slot stands empty. While a
        // folder previews over this icon the cell
        // hides too: the preview tile carries both
        // icons and the name, and the target showing
        // through its glass muddled the two. The
        // ghost likewise fades out over a preview
        // (see LCAppListView.dragGhost) — left at
        // full size on top of the tile, it swallowed
        // the target's mini icon and the preview read
        // as just the dragged icon.
        .opacity(isDragging || isFolderPreview || isFolderTarget ? 0 : 1)
        .zIndex(isFolderPreview || isFolderTarget ? 5 : 0)
        // Edit mode only: the drag outranks the page
        // swipe once it has hold of an icon. It feeds
        // the shared coordinator, so the icon can
        // cross pages and into the Dock; the ghost
        // follows the finger, not this cell.
        .highPriorityGesture(dragGesture(item: item),
                             including: isEditMode && !item.isEmpty ? .all : .none)
    }

    /// The folder tile previewed over a held-over
    /// icon: the target's apps (or the target itself)
    /// plus the dragged app, small in frosted glass,
    /// exactly as the folder will look.
    @ViewBuilder
    private func folderPreviewTile(target: LCHomeLayoutItem) -> some View {
        let draggedApp = dragCoordinator.draggingItemID
            .flatMap { id in items.first { $0.id == id }?.appID }
            .flatMap { appByID[$0] }
        let targetName = previewTargetName(target)
        let targetApps: [LCAppModel] = {
            switch target {
            case .app(let id):
                return appByID[id].map { [$0] } ?? []
            case .folder(let folder):
                return folder.appIDs.compactMap { appByID[$0] }
            case .settings, .empty:
                return []
            }
        }()
        VStack(spacing: LCHomeDesign.labelSpacing) {
            LCHomeFolderTile(apps: targetApps + (draggedApp.map { [$0] } ?? []),
                             iconSize: layout.iconSize, darkModeIcon: darkModeIcon)
                .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
            Text(targetName)
                .font(.system(size: LCHomeDesign.labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: LCHomeDesign.labelShadow, radius: LCHomeDesign.labelShadowRadius, y: 1)
                .lineLimit(1)
                .frame(minHeight: LCHomeDesign.labelLineHeight, alignment: .top)
        }
    }

    private func previewTargetName(_ target: LCHomeLayoutItem) -> String {
        switch target {
        case .app(let id):
            return appByID[id]?.displayName ?? ""
        case .folder(let folder):
            return folder.name
        case .settings:
            return "lc.tabView.settings".loc
        case .empty:
            return ""
        }
    }

    /// Settings standing on the desktop, dragged out
    /// of the Dock: the same artwork and label as an
    /// app, opening Settings zooming out of this
    /// icon, and no minus badge — it can move, never
    /// be removed.
    private func settingsCell(isDragging: Bool) -> some View {
        let content = VStack(spacing: LCHomeDesign.labelSpacing) {
            LCHomeSettingsArtwork(size: layout.iconSize, isDark: darkModeIcon)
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
            Text("lc.tabView.settings".loc)
                .font(.system(size: LCHomeDesign.labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: LCHomeDesign.labelShadow, radius: LCHomeDesign.labelShadowRadius, y: 1)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: LCHomeDesign.labelLineHeight, alignment: .top)
        }
        .lcHomeJiggle(isActive: isEditMode && !isDragging, seed: 7)
        .contentShape(Rectangle())
        .onTapGesture {
            if dragCoordinator.draggingItemID == nil {
                onOpenSettingsHome()
            }
        }
        .accessibilityLabel(Text("lc.tabView.settings".loc))
        .accessibilityAddTraits(.isButton)

        return Group {
            if isEditMode {
                content
            } else {
                content
                    .contextMenu {
                        Button(action: onEnterEditModeAfterMenu) {
                            Label("编辑主屏幕", systemImage: "pencil")
                        }
                    }
                    .onDrag {
                        dragCoordinator.offerMenuDrag(itemID: "settings")
                        return LCHomeMenuDrag.provider()
                    } preview: {
                        // Nothing under the finger: the
                        // desktop's own ghost follows it.
                        Color.clear.frame(width: 1, height: 1)
                    }
            }
        }
    }

    private func folderCell(_ folder: LCHomeFolder, isDragging: Bool, isFolderCandidate: Bool = false) -> some View {
        let folderApps = folder.appIDs.compactMap { appByID[$0] }
        let content = VStack(spacing: LCHomeDesign.labelSpacing) {
            LCHomeFolderTile(apps: folderApps, iconSize: layout.iconSize, darkModeIcon: darkModeIcon)
            Text(folder.name)
                .font(.system(size: LCHomeDesign.labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: LCHomeDesign.labelShadow, radius: LCHomeDesign.labelShadowRadius, y: 1)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: LCHomeDesign.labelLineHeight, alignment: .top)
        }
        .overlay(alignment: .topLeading) {
            if isEditMode {
                // A folder's minus dissolves it where it
                // stands; its apps stay on the desktop.
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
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
                .offset(x: (cellWidth - layout.iconSize) / 2 - 8, y: -8)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(Text("解散文件夹"))
            }
        }
        .lcHomeJiggle(isActive: isEditMode && !isDragging && !isFolderCandidate, seed: folder.id.hashValue)
        .contentShape(Rectangle())
        .onTapGesture {
            if dragCoordinator.draggingItemID == nil {
                openFolder(folder)
            }
        }
        .accessibilityLabel(Text(folder.name))
        .accessibilityAddTraits(.isButton)

        // The long-press menu, outside edit mode only:
        // rename, edit the home screen, dissolve. In
        // edit mode a hold is a drag.
        return Group {
            if isEditMode {
                content
            } else {
                content
                    .contextMenu {
                        Button {
                            openFolder(folder, editing: true)
                            onEnterEditModeAfterMenu()
                        } label: {
                            Label("重命名", systemImage: "pencil")
                        }
                        Button(action: onEnterEditModeAfterMenu) {
                            Label("编辑主屏幕", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            withAnimation { layoutStore.dissolveFolder(folderID: folder.id) }
                        } label: {
                            Label("解散文件夹", systemImage: "folder.badge.minus")
                        }
                    }
                    .onDrag {
                        dragCoordinator.offerMenuDrag(itemID: "folder:\(folder.id)")
                        return LCHomeMenuDrag.provider()
                    } preview: {
                        Color.clear.frame(width: 1, height: 1)
                    }
            }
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

    private func slotIndex(at location: CGPoint, page: Int) -> Int {
        let column = min(max(Int((location.x - pagePadding) / cellWidth), 0), columns - 1)
        let row = min(max(Int((location.y - layout.firstRowTop) / layout.rowPitch), 0), rows - 1)
        return page * perPage + row * columns + column
    }

    /// Where a neighbor slides while a drag previews
    /// landing at hoverIndex: everything between the
    /// dragged icon's place and the hovered place
    /// shifts one slot toward the gap. An icon coming
    /// from the Dock has no desktop place, so
    /// everything from the hovered place on shifts
    /// one slot to make room. While a folder is
    /// forming nothing shifts — the target stays
    /// under the finger.
    private func previewOffset(index: Int, page: Int) -> CGSize {
        guard dragCoordinator.isDragging,
              dragCoordinator.folderCandidateID == nil,
              dragCoordinator.dockHoverIndex == nil,
              let hoverIndex, !items.isEmpty else { return .zero }
        var preview = index
        if dragCoordinator.source == .dock {
            if page == currentPage, index >= hoverIndex {
                preview = index + 1
            }
        } else if let dragIndex = items.firstIndex(where: { $0.id == dragCoordinator.draggingItemID }),
                  index != dragIndex, page == currentPage {
            let hover = min(hoverIndex, items.count - 1)
            if dragIndex < hover, index > dragIndex, index <= hover {
                preview = index - 1
            } else if hover < dragIndex, index >= hover, index < dragIndex {
                preview = index + 1
            }
        }
        guard preview != index else { return .zero }
        let from = slotCenter(index: index, page: page)
        let to = slotCenter(index: preview, page: page)
        // A shift across the page boundary reads as
        // sliding off the page's edge.
        let wrap = preview / perPage - index / perPage
        return CGSize(width: to.x - from.x + CGFloat(wrap) * CGFloat(columns) * cellWidth,
                      height: to.y - from.y)
    }

    /// Picking an icon up feeds the shared drag; the
    /// hover math runs in updateDragHover as the
    /// finger moves, and the drop resolves when it
    /// lifts. The Dock's icons feed the same drag
    /// from LCAppListView.
    private func dragGesture(item: LCHomeLayoutItem) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                if dragCoordinator.draggingItemID != item.id {
                    dragCoordinator.begin(itemID: item.id, source: .desktop, location: value.location)
                    updateDragHover(at: value.location)
                } else {
                    dragCoordinator.update(location: value.location)
                }
            }
            .onEnded { value in
                dragCoordinator.end(location: value.location)
            }
    }

    /// What the dragged icon hovers, from the finger's
    /// place: the Dock (its rect, a little grown, so
    /// dropping near it counts), a folder target (the
    /// middle of another desktop icon, held), a
    /// screen edge (held, it turns the page), or
    /// otherwise the slot it would land in.
    private func updateDragHover(at location: CGPoint) {
        guard let draggingID = dragCoordinator.draggingItemID,
              let draggingItem = (items + layoutStore.dockItems).first(where: { $0.id == draggingID })
        else { return }

        // The Dock first: over it, nothing else hovers.
        if draggingItem.isDockable, let dockIndex = dockHoverIndex(at: location) {
            if dragCoordinator.dockHoverIndex != dockIndex {
                dragCoordinator.dockHoverIndex = dockIndex
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            hoverIndex = nil
            setFolderCandidate(nil)
            setEdgeDirection(0)
            return
        }
        if dragCoordinator.dockHoverIndex != nil {
            dragCoordinator.dockHoverIndex = nil
        }

        // A screen edge, held, turns the page — past
        // the last desktop page it makes a new one.
        // Only over the desktop itself, not down by
        // the Dock or the pill.
        let dockTop = layout.dockRect(screenSize: screenSize).minY
        if location.y < dockTop - 30 {
            if location.x < 30, currentPage > 0 {
                setEdgeDirection(-1)
            } else if location.x > screenSize.width - 30,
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
        // icon on this page. The nearest icon center
        // wins, with room around it, so the candidate
        // does not flicker at slot boundaries while
        // the finger rests.
        var candidate: String?
        if draggingItem.appID != nil, dragCoordinator.source == .desktop,
           currentPage < normalPageCount {
            var nearest: (id: String, distance: CGFloat)?
            let pageStart = currentPage * perPage
            for index in pageStart..<min(pageStart + perPage, items.count) {
                let item = items[index]
                guard item.id != draggingID, item.appID != nil || item.folder != nil else { continue }
                let center = slotCenter(index: index, page: currentPage)
                let distance = hypot(location.x - center.x, location.y - center.y)
                if distance < layout.iconSize * 0.58,
                   nearest == nil || distance < nearest!.distance {
                    nearest = (item.id, distance)
                }
            }
            candidate = nearest?.id
        }
        setFolderCandidate(candidate)

        hoverIndex = currentPage < normalPageCount
            ? min(slotIndex(at: location, page: currentPage), items.count)
            : items.count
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

    /// A hold over an icon, in stages: the candidate
    /// is immediate (the icon swells a little, the
    /// neighbors stop shifting), a short hold shows
    /// the folder preview, and holding a beat longer
    /// arms it — letting go then makes or joins the
    /// folder. Moving off the icon at any stage
    /// cancels back to a plain reorder. Small
    /// movements within the same candidate do not
    /// restart the timers: the finger resting is
    /// never perfectly still.
    private func setFolderCandidate(_ candidate: String?) {
        guard candidate != dragCoordinator.folderCandidateID else { return }
        dragCoordinator.folderCandidateID = candidate
        dragCoordinator.folderPreviewID = nil
        dragCoordinator.folderTargetID = nil
        folderPreviewWorkItem?.cancel()
        folderArmWorkItem?.cancel()
        folderPreviewWorkItem = nil
        folderArmWorkItem = nil
        guard let candidate else { return }
        let preview = DispatchWorkItem {
            if dragCoordinator.folderCandidateID == candidate, dragCoordinator.isDragging {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.72)) {
                    dragCoordinator.folderPreviewID = candidate
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
        folderPreviewWorkItem = preview
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: preview)
        let arm = DispatchWorkItem {
            if dragCoordinator.folderCandidateID == candidate, dragCoordinator.isDragging {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.72)) {
                    dragCoordinator.folderTargetID = candidate
                }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
        }
        folderArmWorkItem = arm
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.38, execute: arm)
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
            withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                currentPage = target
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    /// The finger lifted: land the icon where it
    /// hovers — the Dock, a folder, the fresh page,
    /// or a desktop slot — or put it back if it was
    /// let go over neither (the pill, the Dock with a
    /// folder in hand).
    private func resolveDrop() {
        guard let draggingID = dragCoordinator.draggingItemID else { return }
        let location = dragCoordinator.dropLocation
        let source = dragCoordinator.source
        let dockIndex = dragCoordinator.dockHoverIndex
        let folderTarget = dragCoordinator.folderTargetID
        let hover = hoverIndex
        let onExtraPage = showsExtraPage && currentPage == normalPageCount
        let dockTop = layout.dockRect(screenSize: screenSize).minY

        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            if let dockIndex {
                if source == .dock {
                    layoutStore.moveWithinDock(itemID: draggingID, toIndex: dockIndex)
                } else {
                    layoutStore.moveToDock(itemID: draggingID, at: dockIndex)
                }
            } else if let folderTarget,
                      let appID = items.first(where: { $0.id == draggingID })?.appID {
                layoutStore.dropApp(appID, ontoItemID: folderTarget)
            } else if onExtraPage {
                layoutStore.moveToNewPage(itemID: draggingID, fromDock: source == .dock, perPage: perPage)
            } else if location.y < dockTop - 10, let hover {
                if source == .dock {
                    layoutStore.moveFromDock(itemID: draggingID, toIndex: hover)
                } else {
                    layoutStore.move(itemID: draggingID, toIndex: hover)
                }
            }
            // else: let go over nothing that takes it —
            // the icon simply stands where it was.
        }
        if onExtraPage {
            // The drop made the page real (or the icon
            // went to the Dock instead): either way the
            // temporary page goes. If no page was made,
            // step back to the last desktop page rather
            // than landing on a hidden-apps page.
            showsExtraPage = false
            if currentPage >= normalPageCount {
                currentPage = max(normalPageCount - 1, 0)
            }
        }
        cancelDrag()
    }

    private func cancelDrag() {
        folderPreviewWorkItem?.cancel()
        folderArmWorkItem?.cancel()
        edgeWorkItem?.cancel()
        folderPreviewWorkItem = nil
        folderArmWorkItem = nil
        edgeWorkItem = nil
        edgeDirection = 0
        hoverIndex = nil
        if showsExtraPage {
            showsExtraPage = false
            if currentPage >= normalPageCount {
                currentPage = max(normalPageCount - 1, 0)
            }
        }
        dragCoordinator.clear()
    }

    // MARK: Folder panel

    private func setOpenFolder(_ id: String?) {
        openFolderID = id
        onFolderOpenChanged(id != nil)
    }

    private func openFolder(_ folder: LCHomeFolder, editing: Bool = false) {
        folderNameDraft = folder.name
        folderEditing = editing || isEditMode
        withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) {
            setOpenFolder(folder.id)
        }
    }

    private func closeFolder() {
        if let openFolderID {
            layoutStore.renameFolder(folderID: openFolderID, name: folderNameDraft)
        }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.9)) {
            setOpenFolder(nil)
        }
        folderEditing = false
        folderDragAppID = nil
        folderDragTranslation = .zero
    }

    /// The opened folder, as the screenshots and old
    /// zc's HomeFolderContent draw it: the desktop
    /// blurred and darkened behind, the folder's name
    /// in 34pt bold above the panel lined up with its
    /// first column, and a frosted glass panel in the
    /// middle of the screen holding three columns at
    /// the desktop's own pitch, its corners 40pt with
    /// 64pt icons. There are no buttons of its own:
    /// in edit mode the desktop's top controls show
    /// over it and the name becomes a glass field
    /// across the panel's width with a clear button,
    /// the icons jiggle with minus badges, drag to
    /// reorder, and drag out of the panel to land
    /// back on the desktop.
    private func folderPanel(_ folder: LCHomeFolder) -> some View {
        let folderApps = folder.appIDs.compactMap { appByID[$0] }
        // Old zc HomeFolderMetrics: the panel is as
        // far in from its edges as the icons are
        // apart, three columns at the desktop pitch.
        let inset = max(cellWidth - layout.iconSize, 12)
        let panelWidth = 2 * inset + 2 * cellWidth + layout.iconSize
        let rowsHeight = 2 * layout.rowPitch + cellHeight
        let titleRoom = 26.67 + 48
        let verticalInset = min(inset, max((screenSize.height - titleRoom - 16 - rowsHeight - 12) / 2, 17))
        let panelHeight = 2 * verticalInset + rowsHeight + 12
        let cornerRadius = layout.iconSize * LCHomeDesign.folderCornerRatio
        return ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(LCHomeDesign.folderDim))
                .ignoresSafeArea()
                .onTapGesture { closeFolder() }
                .accessibilityLabel(Text("关闭文件夹"))
                .accessibilityAddTraits(.isButton)

            VStack(alignment: .leading, spacing: 14) {
                folderTitle(folder, panelWidth: panelWidth, inset: inset)
                    .frame(width: panelWidth, alignment: .leading)

                ScrollView {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.fixed(cellWidth), spacing: 0), count: 3),
                        spacing: layout.rowPitch - cellHeight
                    ) {
                        ForEach(folderApps, id: \.self) { app in
                            folderAppCell(app, folder: folder, cellWidth: cellWidth)
                        }
                    }
                    .padding(.horizontal, inset)
                    .padding(.top, verticalInset)
                    .padding(.bottom, verticalInset + 12)
                }
                .frame(width: panelWidth, height: panelHeight)
                .lcFolderGlass(cornerRadius: cornerRadius)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .shadow(color: .black.opacity(0.3), radius: 30, y: 12)
                .background {
                    GeometryReader { geo in
                        Color.clear
                            .onAppear { panelFrame = geo.frame(in: .global) }
                            .onChange(of: geo.frame(in: .global)) { frame in
                                panelFrame = frame
                            }
                    }
                }
            }
            // The panel sits in the middle of the
            // screen and the name above it, as iOS
            // places them: shift the column up by
            // half the title block so the panel, not
            // the column, is the centered part.
            .offset(y: -31)
        }
    }

    /// The folder's name over its panel: plain large
    /// type lined up with the first column, and in
    /// edit mode a glass field the panel's width
    /// with the name where it stood and a clear
    /// button at its end, as the screenshots show.
    @ViewBuilder
    private func folderTitle(_ folder: LCHomeFolder, panelWidth: CGFloat, inset: CGFloat) -> some View {
        if folderEditing {
            TextField("文件夹", text: $folderNameDraft)
                .font(.system(size: LCHomeDesign.folderTitleSize, weight: .bold))
                .foregroundStyle(.white)
                .submitLabel(.done)
                .onSubmit {
                    layoutStore.renameFolder(folderID: folder.id, name: folderNameDraft)
                }
                .padding(.leading, inset - 4.5)
                .padding(.trailing, 16 + 28)
                .padding(.vertical, 4)
                .frame(width: panelWidth)
                .lcFolderGlass(cornerRadius: LCHomeDesign.folderNameFieldCornerRadius)
                .overlay(alignment: .trailing) {
                    if !folderNameDraft.isEmpty {
                        Button {
                            folderNameDraft = ""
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
        } else {
            Text(folder.name)
                .font(.system(size: LCHomeDesign.folderTitleSize, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.leading, inset - 4.5)
                .padding(.vertical, 4)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func folderAppCell(_ app: LCAppModel, folder: LCHomeFolder, cellWidth folderCellWidth: CGFloat) -> some View {
        let isDragging = folderDragAppID == appID(app)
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
            isRunning: actions.isRunning,
            onCloseRunning: actions.onCloseRunning,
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
            iconSize: layout.iconSize,
            darkModeIcon: darkModeIcon,
            actions: cellActions,
            isEditMode: folderEditing,
            isJiggling: folderEditing && !isDragging,
            minusLeading: (folderCellWidth - layout.iconSize) / 2 - 8,
            onUninstall: { runUninstallFlow(app) }
        )
        .frame(width: folderCellWidth, height: cellHeight)
        .scaleEffect(isDragging ? 1.12 : 1)
        .shadow(color: .black.opacity(isDragging ? 0.35 : 0), radius: isDragging ? 12 : 0, y: isDragging ? 6 : 0)
        .offset(isDragging ? folderDragTranslation : .zero)
        .zIndex(isDragging ? 10 : 0)
        .highPriorityGesture(folderDragGesture(app: app, folder: folder, cellWidth: folderCellWidth),
                             including: folderEditing ? .all : .none)
    }

    /// Dragging inside the open folder: drop outside
    /// the panel to put the app back on the desktop
    /// (dissolving the folder if it is left with one
    /// app or none), drop inside to reorder.
    private func folderDragGesture(app: LCAppModel, folder: LCHomeFolder, cellWidth folderCellWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                folderDragAppID = appID(app)
                folderDragTranslation = value.translation
            }
            .onEnded { value in
                let id = appID(app)
                withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                    if !panelFrame.insetBy(dx: -12, dy: -12).contains(value.location) {
                        let survives = layoutStore.removeFromFolder(appID: id, folderID: folder.id)
                        if !survives {
                            setOpenFolder(nil)
                            folderEditing = false
                        }
                    } else {
                        // The grid starts one inset in
                        // from the panel's edges and
                        // pitches like the desktop's.
                        let inset = max(cellWidth - layout.iconSize, 12)
                        let gridX = value.location.x - panelFrame.minX - inset
                        let gridY = value.location.y - panelFrame.minY - inset
                        let column = min(max(Int(gridX / folderCellWidth), 0), 2)
                        let row = max(Int(gridY / layout.rowPitch), 0)
                        layoutStore.moveInFolder(appID: id, folderID: folder.id,
                                                 toIndex: row * 3 + column)
                    }
                    folderDragAppID = nil
                    folderDragTranslation = .zero
                }
            }
    }

    /// Uninstall asks exactly like the list used to
    /// (Ann 2026-11-27): a destructive confirm / cancel
    /// alert, then — only when the app has data
    /// containers — the delete-data alert whose two
    /// answers are Delete and No (No keeps the data and
    /// still uninstalls).
    func runUninstallFlow(_ app: LCAppModel) {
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
    let apps: [LCAppModel]
    let iconSize: CGFloat
    let darkModeIcon: Bool

    var body: some View {
        // 13 and 3 on an iPhone whatever its icon
        // size, in proportion on bigger icons
        // (HomeDesign.folderMini).
        let scale = max(iconSize / 68, 1)
        let mini = LCHomeDesign.folderMiniSize * scale
        let gap = LCHomeDesign.folderMiniGap * scale
        let shown = Array(apps.prefix(9))
        return VStack(spacing: gap) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<3, id: \.self) { column in
                        let index = row * 3 + column
                        if index < shown.count, let icon = shown[index].appInfo.iconIsDarkIcon(darkModeIcon) {
                            Image(uiImage: icon)
                                .resizable()
                                .scaledToFit()
                                .frame(width: mini, height: mini)
                                .clipShape(RoundedRectangle(cornerRadius: mini * LCHomeDesign.iconCornerFraction))
                        } else {
                            Color.clear
                                .frame(width: mini, height: mini)
                        }
                    }
                }
            }
        }
        .frame(width: iconSize, height: iconSize)
        .lcFolderGlass(cornerRadius: iconSize * LCHomeDesign.iconCornerFraction)
        .clipShape(RoundedRectangle(cornerRadius: iconSize * LCHomeDesign.iconCornerFraction))
        .accessibilityHidden(true)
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
private final class LCGridIconHostView: UIView, UIContextMenuInteractionDelegate, UIDragInteractionDelegate {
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

    func configure(icon: UIImage, iconSize: CGFloat, ribbon: RibbonSpec,
                   isLaunching: Bool, app: LCAppModel,
                   menuDragItemID: String? = nil,
                   onMenuDragOffer: ((String) -> Void)? = nil,
                   onLaunch: @escaping (CGRect?) -> Void,
                   menuProvider: @escaping () -> UIMenu) {
        self.onLaunch = onLaunch
        self.menuProvider = menuProvider
        self.menuDragItemID = menuDragItemID
        self.onMenuDragOffer = onMenuDragOffer
        // The menu drag only outside edit mode: there
        // the SwiftUI drag owns the icon.
        dragInteraction?.isEnabled = !isEditMode && menuDragItemID != nil && onMenuDragOffer != nil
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
            launchSink = app.$isAppRunning
                .receive(on: DispatchQueue.main)
                .sink { [weak self] running in
                    self?.updateModelLaunching(running)
                }
        }
        if self.iconSize != iconSize {
            self.iconSize = iconSize
            lastIcon = nil
            ribbonSpec = RibbonSpec()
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
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        iconContainer.frame = CGRect(x: 0, y: 0, width: iconSize, height: iconSize)
        iconContainer.layer.cornerRadius = iconSize * LCHomeDesign.iconCornerFraction
        iconImageView.frame = iconContainer.bounds
        dimOverlay.frame = iconContainer.bounds
        ribbonView.frame = CGRect(x: 0, y: iconSize - ribbonHeight, width: iconSize, height: ribbonHeight)
        ribbonView.isHidden = !ribbonSpec.visible
        // The glass is drawn 6pt taller than the band and the band
        // clips the overflow, so the glass's bright top rim lands
        // above the visible area (Ann 2026-11-24).
        ribbonBackground?.frame = CGRect(x: 0, y: -6, width: iconSize, height: ribbonHeight + 6)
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
        setPressed(true)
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
        let dimmed = (isPressed || isLaunching || optimisticLaunch) && !inMenu
        dimOverlay.alpha = dimmed ? 0.3 : 0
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

    @objc private func handleSingleTap() {
        guard !isEditMode else { return }
        latchLaunchDim()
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
        targetedPreview()
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                willEndFor configuration: UIContextMenuConfiguration,
                                animator: UIContextMenuInteractionAnimating?) {
        inMenu = false
        applyDim()
    }

    private func targetedPreview() -> UITargetedPreview {
        // The visible shape is exactly the icon's rounded
        // rect, so the platter has nothing extra to show
        // or clip.
        let params = UIPreviewParameters()
        params.visiblePath = UIBezierPath(
            roundedRect: iconContainer.frame,
            cornerRadius: iconSize * LCHomeDesign.iconCornerFraction
        )
        params.backgroundColor = .clear
        return UITargetedPreview(view: self, parameters: params)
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
/// the jiggle by itself.
private struct LCGridIconHost: UIViewRepresentable {
    let app: LCAppModel
    let iconSize: CGFloat
    let darkModeIcon: Bool
    let actions: LCAppGridActions
    var isEditMode: Bool = false
    var onMenuDragOffer: ((String) -> Void)? = nil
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
        }
        .frame(maxWidth: .infinity)
        // Edit-mode minus badge (old zc HomeMinusBadge:
        // 22pt light-gray circle, black minus, on the
        // icon's top-left corner), tapping it runs the
        // same uninstall flow as the long-press menu.
        .overlay(alignment: .topLeading) {
            if isEditMode {
                Button(action: onUninstall) {
                    Image(systemName: "minus")
                        .font(.system(size: LCHomeDesign.minusBadgeSize * 0.5, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: LCHomeDesign.minusBadgeSize, height: LCHomeDesign.minusBadgeSize)
                        // Circle(), not .circle: the Shape
                        // static members are iOS 16+ and the
                        // deployment target is 15.
                        .background(Color(white: 0.85), in: Circle())
                        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                .offset(x: minusLeading, y: -8)
                .transition(.scale.combined(with: .opacity))
            }
        }
        // Home-screen jiggle (old zc HomeJiggle): tilt
        // plus two shifts, each icon out of step.
        .lcHomeJiggle(isActive: isJiggling ?? isEditMode, seed: app.displayName.hashValue)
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

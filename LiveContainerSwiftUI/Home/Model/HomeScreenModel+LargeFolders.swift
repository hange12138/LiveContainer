//
//  HomeScreenModel+LargeFolders.swift
//  LiveContainerSwiftUI
//

import CoreGraphics
import SwiftUI

extension HomeScreenModel {
    // MARK: Resizing

    /// Follows a large folder's handle as it's dragged: the corner goes with
    /// the finger, and the folder takes the larger tile, or goes back to an
    /// icon, once the finger has passed halfway between them. The icons after
    /// it make room at the size it's heading for, as they do for a widget.
    /// Nothing is saved until it's let go, and one folder is resized at a
    /// time.
    func folderResizeChanged(_ item: HomeItem, finger: CGPoint, start: CGPoint) {
        guard isEditing, drag == nil, let metrics, case .folder(let id) = item,
              let folder = layout.folders[id], case .page(let page, let index)? = layout.slot(of: item) else {
            return
        }
        if let resize = folderResize {
            if resize.isSettling {
                // The last one is still springing into place: the finger on a
                // handle now takes over, so the corner is never left dead.
                folderResize = nil
                folderResizePreview = nil
            } else if resize.item != item {
                return
            }
        }
        if folderResize == nil {
            let pageMetrics = layout.metrics(forPage: page, on: metrics)
            let grid = layout.grid(forPage: page, on: metrics)
            guard index < grid.origins.count, let origin = grid.origins[index] else {
                return
            }
            let center = pageMetrics.cellCenter(at: origin)
            let side = pageMetrics.iconSize
            let small = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
            let large = pageMetrics.widgetFrame(origin: origin, span: folder.span)
            guard let resize = HomeFolderResize(item: item, id: id, folder: folder, small: small, large: large, start: start) else {
                return
            }
            folderResize = resize
            folderResizePreview = layout
        }
        guard var resize = folderResize else {
            return
        }
        let wasLarge = resize.isLarge
        resize.follow(finger)
        withAnimation(HomeWidgetDesign.folderResizeTracking) {
            folderResize = resize
        }
        if resize.isLarge != wasLarge {
            var preview = layout
            preview.folders[id]?.isLarge = resize.isLarge
            preview.respill(keeping: item)
            withAnimation(HomeWidgetDesign.resizeReflow) {
                folderResizePreview = preview
            }
        }
    }

    /// Lets go of a folder's handle: it takes the size the icons made room
    /// for, growing into its large tile or shrinking back into its icon, and
    /// the layout is saved if the size changed.
    func folderResizeEnded(_ item: HomeItem) {
        guard let resize = folderResize, resize.item == item, !resize.isSettling,
              case .folder(let id) = item else {
            return
        }
        // The layout it's saved into is the one that stood before the drag, so
        // the folder keeps the place it was picked up at rather than wherever
        // the preview had pushed it.
        var settled = layout
        settled.folders[id]?.isLarge = resize.isLarge
        settled.respill(keeping: item)
        // The tile finishes the move it was making, in the same breath the
        // icons take its new place, and only then is the resize let go of, so
        // nothing jumps back to an old size on the way.
        var settling = resize
        settling.isSettling = true
        settling.frame = resize.isLarge ? resize.large : resize.small
        withAnimation(HomeWidgetDesign.folderResizeSettle) {
            folderResize = settling
            layout = settled
        }
        if resize.isLarge != resize.originalIsLarge {
            HomeLayoutStorage.save(settled)
        }
        Task { @MainActor in
            // As long as the spring takes to come to rest.
            try? await Task.sleep(for: .seconds(0.45))
            // A folder never stays between its two sizes: once the spring has
            // come to rest its handle is let go of, whatever else went on.
            guard folderResize?.isSettling == true else {
                return
            }
            folderResize = nil
            folderResizePreview = nil
        }
    }

    /// Whether the folder `item` is drawn large now: the layout's own size
    /// for it, whatever its handle is doing.
    func isLargeFolder(_ item: HomeItem) -> Bool {
        guard case .folder(let id) = item else {
            return false
        }
        return layout.folders[id]?.takesLargeTile ?? false
    }

    /// How a folder being resized is drawn: the face it was picked up at, the
    /// one it's going to, how far its corner has come between them, and the
    /// size it shows at now.
    struct HomeFolderMorphState: Equatable {
        let from: CGSize
        let to: CGSize
        let fromIsLarge: Bool
        let progress: Double
        let shown: CGSize
    }

    /// The morph of a folder's tile while its corner is dragged, or nil for a
    /// folder that isn't being resized.
    func folderMorph(_ item: HomeItem) -> HomeFolderMorphState? {
        guard let resize = folderResize, resize.item == item else {
            return nil
        }
        let from = resize.originalIsLarge ? resize.large : resize.small
        let to = resize.originalIsLarge ? resize.small : resize.large
        let span = to.width - from.width
        let progress = span == 0 ? (resize.isLarge ? 1 : 0)
            : min(max((resize.frame.width - from.width) / span, 0), 1)
        return HomeFolderMorphState(
            from: from.size, to: to.size,
            fromIsLarge: resize.originalIsLarge,
            progress: progress, shown: resize.frame.size
        )
    }

    /// Where a folder being resized stays put on its page: the frame it was
    /// picked up at, so the icons reflowing around it don't move it under the
    /// finger.
    func folderResizeAnchor(_ item: HomeItem) -> CGRect? {
        guard let resize = folderResize, resize.item == item else {
            return nil
        }
        return resize.originalIsLarge ? resize.large : resize.small
    }

    /// Whether the folder `item`'s corner handle is being dragged.
    func isResizingFolder(_ item: HomeItem) -> Bool {
        folderResize?.item == item
    }

    /// Switches a large folder to another layout, as its menu's three style
    /// buttons do, and saves it at once: the icons after it make room for
    /// the place the new style takes.
    func setFolderStyle(_ style: HomeFolderStyle, for item: HomeItem) {
        guard case .folder(let id) = item, var folder = layout.folders[id],
              folder.takesLargeTile, folder.layoutStyle != style else {
            return
        }
        var updated = layout
        folder.style = style
        updated.folders[id] = folder
        updated.respill(keeping: item)
        withAnimation(HomeDesign.reflow) {
            layout = updated
        }
        HomeLayoutStorage.save(updated)
    }

    /// How far the folder gives past its largest size while its handle is
    /// pulled further, across and down, as a share of itself.
    func folderStretch(_ item: HomeItem) -> CGSize {
        guard let resize = folderResize, resize.item == item else {
            return CGSize(width: 0, height: 0)
        }
        return CGSize(width: resize.stretchX, height: resize.stretchY)
    }

    /// The side the large tile of `item` takes while its corner is dragged, or
    /// nil when it isn't being resized.
    func folderLargeSide(_ item: HomeItem) -> Double? {
        guard let resize = folderResize, resize.item == item else {
            return nil
        }
        return resize.large.width
    }

    /// How far a small folder has grown while its handle is dragged, as a
    /// share of an icon: the icon that stands in for it grows towards the
    /// large tile with the finger, as the folder's corner does.
    func folderGrowScale(_ item: HomeItem) -> Double {
        guard let resize = folderResize, resize.item == item, !resize.originalIsLarge else {
            return 1
        }
        let side = metrics?.iconSize ?? 60
        return max(resize.frame.width / max(side, 1), 1)
    }

    /// Whether the folder `item` is drawn large at this moment: it's large,
    /// or it was picked up large and is being dragged smaller, which follows
    /// the finger. A folder picked up small stays an icon while its corner is
    /// dragged, so its handle keeps its finger, and takes its large tile when
    /// it's let go.
    func folderDrawsLarge(_ item: HomeItem) -> Bool {
        if let resize = folderResize, resize.item == item {
            // While the finger is on the handle the tile is drawn at the size
            // the corner has it, from an icon's all the way to the large
            // tile, so its icons rearrange as it grows and shrinks.
            return true
        }
        if case .folder(let id) = item {
            return layout.folders[id]?.takesLargeTile ?? false
        }
        return false
    }

    /// The folder `item` as it shows now, when it's drawn large, or nil for
    /// anything else.
    func largeFolder(_ item: HomeItem) -> HomeFolder? {
        guard isLargeFolder(item), case .folder(let id) = item else {
            return nil
        }
        if let resize = folderResize, resize.item == item, let folder = displayedLayout.folders[id] {
            return folder
        }
        return displayedLayout.folders[id]
    }

    /// The frame a folder follows while its handle is dragged, or nil for a
    /// folder that isn't being resized.
    func folderLiveFrame(_ item: HomeItem) -> CGRect? {
        guard let resize = folderResize, resize.item == item else {
            return nil
        }
        return resize.frame
    }
}

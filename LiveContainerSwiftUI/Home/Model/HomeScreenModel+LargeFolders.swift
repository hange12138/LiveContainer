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
        if let resize = folderResize, resize.item != item || resize.isSettling {
            return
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
            let large = pageMetrics.widgetFrame(origin: origin, span: (2, 2))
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
        withAnimation(HomeWidgetDesign.resizeTracking) {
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

    /// Lets go of a folder's handle: it settles at the size the icons made
    /// room for, in its place there, and once it has, the layout is saved if
    /// its size changed.
    func folderResizeEnded(_ item: HomeItem) {
        guard var resize = folderResize, resize.item == item, !resize.isSettling, let metrics else {
            return
        }
        let preview = folderResizePreview ?? layout
        var place = resize.frame
        if case .page(let page, let index)? = preview.slot(of: item),
           let frame = preview.itemFrame(ofPage: page, index: index, on: metrics) {
            place = frame
        } else if case .page(let page, let index)? = preview.slot(of: item) {
            let pageMetrics = preview.metrics(forPage: page, on: metrics)
            let grid = preview.grid(forPage: page, on: metrics)
            if index < grid.origins.count, let origin = grid.origins[index] {
                let center = pageMetrics.cellCenter(at: origin)
                let side = pageMetrics.iconSize
                place = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
            }
        }
        resize.settle(into: place)
        withAnimation(HomeWidgetDesign.resizeSettle) {
            folderResize = resize
        } completion: { [weak self] in
            guard let self, folderResize?.item == item, folderResize?.isSettling == true else {
                return
            }
            layout = preview
            folderResize = nil
            folderResizePreview = nil
            if resize.isLarge != resize.originalIsLarge {
                HomeLayoutStorage.save(layout)
            }
        }
    }

    /// Whether the folder `item` is drawn large at the moment, while it's
    /// resized or once it's been, or as the layout has it.
    func isLargeFolder(_ item: HomeItem) -> Bool {
        if let resize = folderResize, resize.item == item {
            return resize.isLarge
        }
        if case .folder(let id) = item {
            return layout.folders[id]?.takesLargeTile ?? false
        }
        return false
    }

    /// Whether the folder `item` is drawn large at this moment: it's large,
    /// or it was picked up large and is being dragged smaller, which follows
    /// the finger. A folder picked up small stays an icon while its corner is
    /// dragged, so its handle keeps its finger, and takes its large tile when
    /// it's let go.
    func folderDrawsLarge(_ item: HomeItem) -> Bool {
        if let resize = folderResize, resize.item == item {
            // While the finger is on the handle the tile keeps the shape it
            // was picked up in, so the handle isn't torn out from under it;
            // once it's let go it shows at the size it's settling into.
            return resize.originalIsLarge || resize.isSettling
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

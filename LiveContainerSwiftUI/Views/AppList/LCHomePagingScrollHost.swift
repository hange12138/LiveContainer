//
//  LCHomePagingScrollHost.swift
//  LiveContainerSwiftUI
//

import SwiftUI
import UIKit

/// Pages in a native paging scroll view, the way
/// old zc's HomePagesView does it (SwiftUI paging
/// ScrollView there; UIScrollView here for iOS 15):
/// the system owns the follow, the rubber band at
/// both ends, the inertia and the settle, so a
/// swipe feels like the home screen instead of a
/// hand-rolled pan fighting the icon hosts. The
/// scroll view reports its offset into pagingModel
/// for the pill dots; currentPage commits when the
/// scroll settles, and outside page changes (edge
/// turn while dragging, dot scrub, clamp) scroll
/// to the page. Scrolling disables while an icon
/// is in hand, as in zc (scrollDisabled on drag).
struct LCHomePagingScrollHost<Content: View>: UIViewRepresentable {
    let paging: LCHomePagingModel
    let size: CGSize
    let pageCount: Int
    let currentPage: Int
    let isScrollEnabled: Bool
    let onPageSettled: (Int) -> Void
    let onPagingChanged: (Bool) -> Void
    let content: Content

    init(paging: LCHomePagingModel, size: CGSize,
         pageCount: Int, currentPage: Int,
         isScrollEnabled: Bool,
         onPageSettled: @escaping (Int) -> Void,
         onPagingChanged: @escaping (Bool) -> Void,
         @ViewBuilder content: () -> Content) {
        self.paging = paging
        self.size = size
        self.pageCount = pageCount
        self.currentPage = currentPage
        self.isScrollEnabled = isScrollEnabled
        self.onPageSettled = onPageSettled
        self.onPagingChanged = onPagingChanged
        self.content = content()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.isPagingEnabled = true
        scroll.bounces = true
        scroll.alwaysBounceHorizontal = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.isDirectionalLockEnabled = true
        scroll.delaysContentTouches = false
        scroll.backgroundColor = .clear
        scroll.delegate = context.coordinator
        let hosting = UIHostingController(rootView: content)
        hosting.view.backgroundColor = .clear
        scroll.addSubview(hosting.view)
        context.coordinator.hosting = hosting
        layout(scroll, coordinator: context.coordinator,
               animated: false)
        scroll.contentOffset = CGPoint(
            x: CGFloat(currentPage) * size.width, y: 0)
        return scroll
    }

    func updateUIView(_ scroll: UIScrollView,
                      context: Context) {
        context.coordinator.parent = self
        scroll.isScrollEnabled = isScrollEnabled
        // Decide the glide FIRST: layout sets
        // animatingTarget for a page turn starting
        // in this very update, and only then may
        // rootView be judged. The old order replaced
        // rootView before layout ran, so the update
        // that started an edge-turn glide rebuilt
        // the pages under the dragged icon and
        // cancelled its gesture — the cross-page
        // freeze. Mid-glide the target page is
        // adjacent and already rendered; fresh
        // content applies once the glide settles
        // (or the coordinator's timeout fires).
        layout(scroll, coordinator: context.coordinator,
               animated: true)
        if context.coordinator.animatingTarget == nil {
            context.coordinator.hosting?.rootView = content
        }
    }

    private func layout(_ scroll: UIScrollView,
                        coordinator: Coordinator,
                        animated: Bool) {
        let width = size.width * CGFloat(max(pageCount, 1))
        coordinator.hosting?.view.frame = CGRect(
            x: 0, y: 0, width: width, height: size.height)
        if scroll.contentSize.width != width
            || scroll.contentSize.height != size.height {
            scroll.contentSize = CGSize(width: width,
                                        height: size.height)
        }
        // Outside page changes glide to the page;
        // never fight the finger or the settle.
        guard !scroll.isDragging, !scroll.isDecelerating
        else { return }
        let target = CGFloat(min(max(currentPage, 0),
                                 max(pageCount - 1, 0)))
            * size.width
        if abs(scroll.contentOffset.x - target) > 1 {
            // One glide per target: updateUIView runs
            // on every drag-hover render, and re-issuing
            // setContentOffset(animated:) each time
            // restarted the page-turn animation under
            // the finger -- dragging a widget to the
            // next page froze mid-turn.
            if coordinator.animatingTarget != target {
                coordinator.beginGlide(to: target)
                scroll.setContentOffset(
                    CGPoint(x: target, y: 0), animated: animated)
            }
        } else {
            coordinator.endGlide()
        }
    }

    final class Coordinator: NSObject,
        UIScrollViewDelegate {
        var parent: LCHomePagingScrollHost<Content>
        var hosting: UIHostingController<Content>?
        var animatingTarget: CGFloat?
        private var glideTimeout: DispatchWorkItem?
        init(parent: LCHomePagingScrollHost<Content>) {
            self.parent = parent
        }
        /// Starts a glide and arms its failsafe: if
        /// the scroll animation is interrupted and
        /// scrollViewDidEndScrollingAnimation never
        /// comes, animatingTarget used to stand
        /// forever and rootView was never replaced
        /// again — the pages froze as they stood.
        /// The timeout clears it and applies the
        /// latest content.
        func beginGlide(to target: CGFloat) {
            animatingTarget = target
            glideTimeout?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.animatingTarget == target
                else { return }
                self.animatingTarget = nil
                self.hosting?.rootView = self.parent.content
            }
            glideTimeout = work
            DispatchQueue.main.asyncAfter(
                deadline: .now() + 0.9, execute: work)
        }
        func endGlide() {
            glideTimeout?.cancel()
            glideTimeout = nil
            animatingTarget = nil
        }
        func scrollViewDidScroll(_ scroll: UIScrollView) {
            let x = scroll.contentOffset.x
            parent.paging.update(
                offset: -x,
                progress: Double(x / max(parent.size.width, 1)))
        }
        func scrollViewWillBeginDragging(
            _ scroll: UIScrollView) {
            endGlide()
            parent.onPagingChanged(true)
        }
        private func settled(_ scroll: UIScrollView) {
            endGlide()
            let page = min(
                max(Int((scroll.contentOffset.x
                         / max(parent.size.width, 1))
                        .rounded()), 0),
                max(parent.pageCount - 1, 0))
            parent.onPageSettled(page)
            parent.onPagingChanged(false)
        }
        func scrollViewDidEndDragging(
            _ scroll: UIScrollView,
            willDecelerate decelerate: Bool) {
            if !decelerate { settled(scroll) }
        }
        func scrollViewDidEndDecelerating(
            _ scroll: UIScrollView) {
            settled(scroll)
        }
        func scrollViewDidEndScrollingAnimation(
            _ scroll: UIScrollView) {
            if !scroll.isDragging { settled(scroll) }
        }
    }
}

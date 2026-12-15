//
//  HomeScreenCover.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// A screen open over the Home Screen: it grows out of the icon it belongs to
/// until it fills the screen, and back into it when it's closed, as iOS opens
/// an app. Only this screen is scaled, which is why the wallpaper and the Home
/// Screen behind it stay exactly where they are. With Reduce Motion on it
/// fades in and out instead.
struct HomeScreenCover: View {
    /// Which screen to show.
    let screen: HomePresentedScreen

    @Environment(HomeScreenModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether the screen has grown to fill the screen, or is about to shrink
    /// back into its icon.
    @State private var isOpen = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let source = screen.sourceItem.flatMap(model.iconFrame(of:)) ?? Self.centerFrame(in: size)
            let grows = !reduceMotion
            let scale = isOpen || !grows ? 1 : min(max(source.width / max(size.width, 1), 0.04), 1)

            HomePresentedScreenView(screen: screen)
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale, anchor: .topLeading)
                .offset(x: isOpen || !grows ? 0 : source.minX, y: isOpen || !grows ? 0 : source.minY)
                .clipShape(.rect(cornerRadius: isOpen ? 0 : source.width * HomeDesign.iconCornerFraction, style: .continuous))
                // Without the growth, the screen is the only thing that moves.
                .opacity(grows || isOpen ? 1 : 0)
                .accessibilityHidden(!isOpen)
                .onAppear(perform: open)
                .onChange(of: model.isClosingScreen) { _, isClosing in
                    if isClosing {
                        close()
                    }
                }
        }
        .ignoresSafeArea()
        // The Home Screen underneath takes no touches while a screen is over
        // it, even where that screen shows nothing.
        .contentShape(Rectangle())
        .allowsHitTesting(isOpen || reduceMotion)
    }

    /// Grows the screen out of its icon, once it's on screen.
    private func open() {
        withAnimation(reduceMotion ? HomeDesign.screenFade : HomeDesign.screenGrowth) {
            isOpen = true
        }
    }

    /// Shrinks the screen back into its icon, and gives the Home Screen back
    /// once it's gone.
    private func close() {
        withAnimation(reduceMotion ? HomeDesign.screenFade : HomeDesign.screenShrink) {
            isOpen = false
        } completion: {
            model.screenDidClose()
        }
    }

    /// Where a screen with no icon of its own grows out of: the middle of the
    /// screen, at the size of an icon.
    private static func centerFrame(in size: CGSize) -> CGRect {
        let side = min(min(size.width, size.height) * 0.25, 120)
        return CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
    }
}

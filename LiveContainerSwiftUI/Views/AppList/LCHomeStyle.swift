//
//  LCHomeStyle.swift
//  LiveContainerSwiftUI
//
//  zContainer home-screen look, ported 2026-12-12 from
//  zContainer's old open-source Home code (HomeDesign,
//  HomePhoneLayout, HomeGlass, HomeSearchPill,
//  HomeSettingsArtwork, HomeJiggle, HomeMinusBadge,
//  WallpaperStore/Picker, HomeLaunchZoomView) and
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
    /// App-open zoom (HomeDesign.launchZoom).
    static let launchZoom = Animation.easeIn(duration: 0.26)
    /// Jiggle (HomeDesign jiggle* values).
    static let jiggleTilt = 0.03
    static let jiggleShift = 0.4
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
struct LCHomeGlassBackground: ViewModifier {
    let cornerRadius: CGFloat
    var isCapsule = false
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
            let glass: Glass = colorScheme == .dark
                ? .clear
                : .clear.tint(LCHomeDesign.lightModeClearGlassTint)
            let resolved = isInteractive ? glass.interactive() : glass
            if isCapsule {
                content.glassEffect(resolved, in: Capsule())
            } else {
                content.glassEffect(resolved, in: RoundedRectangle(cornerRadius: cornerRadius))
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
    func lcHomeGlass(cornerRadius: CGFloat, isCapsule: Bool = false, isInteractive: Bool = false) -> some View {
        modifier(LCHomeGlassBackground(cornerRadius: cornerRadius, isCapsule: isCapsule, isInteractive: isInteractive))
    }
}

// MARK: - Settings icon (old zc HomeSettingsArtwork)

/// The iOS Settings icon, drawn as old zc draws it
/// when it can't read the system one: a silver tile
/// (near black in dark mode) with a finely toothed
/// gear, a light ring and a three-spoke wheel.
struct LCHomeSettingsArtwork: View {
    let size: CGFloat
    var isDark = false

    private static let teeth = 36

    var body: some View {
        Canvas { context, canvasSize in
            let side = canvasSize.width
            let center = CGPoint(x: side / 2, y: side / 2)
            let dark = isDark
                ? Gradient(colors: [Color(white: 0.78), Color(white: 0.56)])
                : Gradient(colors: [Color(white: 0.36), Color(white: 0.17)])
            let light = isDark
                ? Gradient(colors: [Color(white: 0.2), Color(white: 0.09)])
                : Gradient(colors: [Color(white: 0.93), Color(white: 0.7)])
            let top = CGPoint(x: side / 2, y: side * 0.08)
            let bottom = CGPoint(x: side / 2, y: side * 0.92)

            context.fill(
                Self.gear(center: center, outerRadius: side * 0.43, innerRadius: side * 0.385),
                with: .linearGradient(dark, startPoint: top, endPoint: bottom)
            )
            context.fill(Self.circle(center: center, radius: side * 0.335), with: .linearGradient(light, startPoint: top, endPoint: bottom))
            context.fill(Self.circle(center: center, radius: side * 0.3), with: .linearGradient(dark, startPoint: top, endPoint: bottom))
            context.fill(Self.circle(center: center, radius: side * 0.258), with: .linearGradient(light, startPoint: bottom, endPoint: top))
            for angle in [-90.0, 30.0, 150.0] {
                context.fill(
                    Self.spoke(center: center, angle: angle, length: side * 0.27, width: side * 0.075),
                    with: .linearGradient(dark, startPoint: top, endPoint: bottom)
                )
            }
            context.fill(Self.circle(center: center, radius: side * 0.1), with: .linearGradient(dark, startPoint: top, endPoint: bottom))
            context.fill(Self.circle(center: center, radius: side * 0.04), with: .color(Color(white: isDark ? 0.22 : 0.78)))
        }
        .background(
            LinearGradient(
                colors: isDark ? [Color(white: 0.17), Color(white: 0.05)] : [Color(white: 0.87), Color(white: 0.6)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * LCHomeDesign.iconCornerFraction))
        .accessibilityHidden(true)
    }

    private static func circle(center: CGPoint, radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private static func gear(center: CGPoint, outerRadius: CGFloat, innerRadius: CGFloat) -> Path {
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

/// Edit-mode wobble as SpringBoard makes it: a tilt
/// and two shifts at once, each at its own pace, each
/// icon starting at its own point in the swing.
struct LCHomeJiggle: ViewModifier {
    let isActive: Bool
    let seed: Int

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: nil, paused: !isActive)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let tilt = isActive ? -LCHomeDesign.jiggleTilt * swing(time + start(0), oneWay: LCHomeDesign.jiggleTiltDuration) : 0
            let x = isActive ? LCHomeDesign.jiggleShift * swing(time + start(1), oneWay: LCHomeDesign.jiggleShiftXDuration) : 0
            let y = isActive ? LCHomeDesign.jiggleShift * swing(time + start(2), oneWay: LCHomeDesign.jiggleShiftYDuration) : 0
            content
                .rotationEffect(.radians(tilt))
                .offset(x: x, y: y)
        }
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

extension View {
    func lcHomeJiggle(isActive: Bool, seed: Int) -> some View {
        modifier(LCHomeJiggle(isActive: isActive, seed: seed))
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
    /// How many desktop pages there are, and which is
    /// showing — the dots a held pill displays.
    var pageCount: Int = 1
    var currentPage: Int = 0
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
                    HStack(spacing: 7) {
                        ForEach(0..<pageCount, id: \.self) { page in
                            Circle()
                                .fill(page == currentPage ? Color.white : Color.white.opacity(0.4))
                                .frame(width: 7, height: 7)
                        }
                    }
                    .frame(height: LCHomeDesign.pillHeight)
                    .padding(.horizontal, 12)
                } else {
                    HStack(spacing: LCHomeDesign.pillSpacing) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: LCHomeDesign.pillGlyphSize, weight: .semibold))
                        Text("搜索")
                            .font(.system(size: LCHomeDesign.pillFontSize, weight: .medium))
                    }
                    .foregroundStyle(LCHomeDesign.pillTextColor)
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
        // The liquid press: the pill swells under the
        // finger — wider than tall, springing a little
        // past — and grows further around the dots
        // while scrubbing, as iOS's does. The scale is
        // visual only; the touch area stays put.
        .scaleEffect(x: isScrubbing ? 1.55 : (isPressing ? 1.22 : 1),
                     y: isScrubbing ? 1.55 : (isPressing ? 1.34 : 1))
        .animation(.spring(response: 0.3, dampingFraction: 0.62), value: isPressing)
        .animation(.spring(response: 0.32, dampingFraction: 0.72), value: isScrubbing)
        .animation(.easeInOut(duration: 0.2), value: showsPageDots)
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
                        let scrubbed = scrubStartPage + Int((value.translation.width / 24).rounded())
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
    @State private var searchIconFrames: [String: CGRect] = [:]

    var body: some View {
        ZStack {
            LCHomeWallpaperView()
                .blur(radius: 24)
                .overlay(Color.black.opacity(0.35))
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
                    .padding(.top, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                fieldBar
                    .padding(.horizontal, 8)
                    .padding(.bottom, 3)
            }
        }
        .transition(.opacity)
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

    private func searchHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.64))
            .frame(height: 36, alignment: .leading)
    }

    private func searchGrid(apps: [LCAppModel]) -> some View {
        let iconSize = LCHomeDesign.iconSize(screenWidth: UIScreen.main.bounds.width)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 16) {
            ForEach(apps, id: \.self) { app in
                Button {
                    let frame = searchIconFrames[app.displayName]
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
                            // The icon's window frame, so
                            // the launch zoom can grow
                            // out of it like a desktop tap.
                            GeometryReader { geo in
                                Color.clear
                                    .onAppear { searchIconFrames[app.displayName] = geo.frame(in: .global) }
                                    .onChange(of: geo.frame(in: .global)) { frame in
                                        searchIconFrames[app.displayName] = frame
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
        .padding(16)
        .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 28))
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
                    if let first = results.first {
                        close()
                        onLaunch(first, nil)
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

// MARK: - Launch zoom (old zc HomeLaunchZoomView)

/// A tapped app opening: its icon grows out of its
/// place toward the middle of the screen and fades as
/// it goes, over the wallpaper — no black screen (the
/// old version zoomed into black, which read as a
/// flash of darkness before every launch). The real
/// launch runs as the icon fades, so the app's own
/// window takes over from the growing icon. Small
/// windows get the same zoom; the window then opens
/// where it opens.
struct LCHomeLaunchZoomView: View {
    let icon: UIImage?
    let iconFrame: CGRect
    let screenSize: CGSize
    @State private var isOpen = false
    @State private var isFaded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let grown = isOpen && !reduceMotion
        let center = grown
            ? CGPoint(x: screenSize.width / 2, y: screenSize.height / 2)
            : CGPoint(x: iconFrame.midX, y: iconFrame.midY)
        // Grow until the icon would cover the screen;
        // it fades out well before it gets there.
        let coverScale = max(screenSize.width, screenSize.height) / max(iconFrame.width, 1)
        Group {
            if let icon {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: iconFrame.width, height: iconFrame.height)
                    .clipShape(RoundedRectangle(cornerRadius: iconFrame.width * LCHomeDesign.iconCornerFraction))
                    .scaleEffect(grown ? coverScale : 1)
                    .opacity(isFaded || reduceMotion ? 0 : 1)
            }
        }
        .position(center)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(LCHomeDesign.launchZoom) {
                isOpen = true
            }
            // The fade trails the growth: the icon is
            // still solid while it leaves its place,
            // then dissolves into the opening app.
            withAnimation(.easeIn(duration: 0.15).delay(reduceMotion ? 0 : 0.11)) {
                isFaded = true
            }
        }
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

/// Settings opening from its icon (old zc
/// HomeScreenPresentation): on iOS 18+ a full-screen
/// cover zooming out of the icon
/// (navigationTransition .zoom, source marked with
/// matchedTransitionSource on the icon, in the Dock
/// or on the desktop); before that, a plain sheet.
///
/// The presented screen is clipped to a continuous
/// rounded rect with an opaque grouped background
/// behind it. Unclipped, its square corners stuck
/// out past the shrinking zoom on the way back —
/// four obvious corners over the wallpaper. The
/// clip's radius is in the screen's own coordinates,
/// so it scales with the zoom: near full screen it
/// matches the display's corners, and as the screen
/// shrinks toward the icon the corners round in
/// proportion, landing on the icon's own radius.
struct LCSettingsZoomPresentation<SettingsContent: View>: ViewModifier {
    @Binding var isPresented: Bool
    let namespace: Namespace.ID
    let onDismiss: () -> Void
    @ViewBuilder let settingsContent: () -> SettingsContent

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.fullScreenCover(isPresented: $isPresented, onDismiss: onDismiss) {
                settingsContent()
                    .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
                    .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
                    .shadow(color: .black.opacity(0.25), radius: 24, y: 8)
                    .navigationTransition(.zoom(sourceID: "lc.home.settings", in: namespace))
            }
        } else {
            content.sheet(isPresented: $isPresented, onDismiss: onDismiss) {
                settingsContent()
            }
        }
    }
}

/// Marks a view as the icon Settings zooms out of.
struct LCHomeSettingsZoomSource: ViewModifier {
    let namespace: Namespace.ID
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.matchedTransitionSource(id: "lc.home.settings", in: namespace)
        } else {
            content
        }
    }
}

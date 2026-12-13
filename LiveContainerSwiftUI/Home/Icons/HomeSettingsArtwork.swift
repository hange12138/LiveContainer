//
//  HomeSettingsArtwork.swift
//  LiveContainerSwiftUI
//
//  The Settings icon, drawn as the fork already draws it (§57: the
//  user asked to keep the current look): on iOS 26 the grey tile
//  with a white double gear, before that the silver tile with a
//  dark finely-toothed gear. Drawn only — the private system-icon
//  routes handed back wrong variants, so no system image ever
//  covers this. Old zc's HomeSystemSettingsIcon is not transplanted.
//

import SwiftUI

struct HomeSettingsArtwork: View {
    /// The icon's width and height.
    let size: Double
    /// The icon's corner radius.
    let cornerRadius: Double

    @Environment(\.prefersDarkAppIcons) private var isDark

    private static let teeth = 36

    var body: some View {
        drawnArtwork
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: cornerRadius))
            .homeIconRim(cornerRadius: cornerRadius)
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

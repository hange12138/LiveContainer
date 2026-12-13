//
//  LCAppearanceSettingsView.swift
//  LiveContainerSwiftUI
//
//  The appearance page (zContainer-style, 2026-12-13):
//  light/dark preview cards over the current home
//  wallpaper with a check circle, an automatic
//  switch that follows iOS, and the home-wallpaper
//  entry below. Picking a preview selects that
//  appearance and turns automatic off; turning
//  automatic on follows the system with the check
//  resting on whichever appearance is in effect;
//  turning it off locks the appearance currently in
//  effect. The choice itself lives in LCAppearance
//  (LCAppearanceMode in the app-group defaults) and
//  is applied to all windows on every change.
//

import SwiftUI
import UIKit

struct LCAppearanceSettingsView: View {
    @AppStorage(LCAppearance.defaultsKey, store: LCUtils.appGroupUserDefault)
    private var modeRawValue = LCAppearanceMode.automatic.rawValue
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var wallpaper = LCHomeWallpaperStore.shared
    @State private var wallpaperPickerPresent = false

    private var mode: LCAppearanceMode {
        LCAppearanceMode(rawValue: modeRawValue) ?? .automatic
    }

    /// The appearance actually on screen right now:
    /// the explicit choice, or the system's while
    /// automatic. The check circle rests here.
    private var effectiveIsDark: Bool {
        switch mode {
        case .light: return false
        case .dark: return true
        case .automatic: return colorScheme == .dark
        }
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 48) {
                    appearanceOption(isDark: false, title: "浅色")
                    appearanceOption(isDark: true, title: "深色")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

                Toggle(isOn: automaticBinding) {
                    Text("自动")
                        .font(.system(size: 17))
                }
                .frame(minHeight: 56)
            } header: {
                Text("外观")
            } footer: {
                Text("自动会在 iOS 切换浅色与深色外观时跟随切换。")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }

            // Home-screen wallpaper (moved here from the
            // settings root): pick a photo, or go back
            // to the default halo.
            Section {
                Button {
                    wallpaperPickerPresent = true
                } label: {
                    HStack {
                        Text("桌面壁纸")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(wallpaper.isCustom ? "自定义照片" : "默认")
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                if wallpaper.isCustom {
                    Button("恢复默认壁纸") {
                        wallpaper.useDefault()
                    }
                }
            }
        }
        .navigationTitle("外观")
        .navigationBarTitleDisplayMode(.inline)
        .lcWallpaperPicker(isPresented: $wallpaperPickerPresent)
        .onChange(of: modeRawValue) { _ in
            LCAppearance.applyToAllWindows()
        }
    }

    /// Automatic on: follow iOS. Automatic off: lock
    /// whichever appearance is in effect at that
    /// moment, so nothing visibly jumps.
    private var automaticBinding: Binding<Bool> {
        Binding(
            get: { mode == .automatic },
            set: { automatic in
                withAnimation(.easeInOut(duration: 0.25)) {
                    if automatic {
                        modeRawValue = LCAppearanceMode.automatic.rawValue
                    } else {
                        modeRawValue = (effectiveIsDark ? LCAppearanceMode.dark : .light).rawValue
                    }
                }
            }
        )
    }

    /// One preview card: the current wallpaper at
    /// 74×166 with the lock-screen time and two
    /// placeholder bars (the dark card dimmed by the
    /// same 0.22 black veil the desktop wallpaper
    /// wears in dark mode), its label, and the pink
    /// check circle. Tapping selects this appearance
    /// and turns automatic off.
    private func appearanceOption(isDark: Bool, title: String) -> some View {
        let selected = effectiveIsDark == isDark
        return Button {
            withAnimation(.easeInOut(duration: 0.25)) {
                modeRawValue = (isDark ? LCAppearanceMode.dark : .light).rawValue
            }
        } label: {
            VStack(spacing: 8) {
                preview(isDark: isDark)
                Text(title)
                    .font(.system(size: 17))
                    .foregroundStyle(.primary)
                ZStack {
                    if selected {
                        Circle()
                            .fill(Color(red: 0xD8 / 255, green: 0x2B / 255, blue: 0x97 / 255))
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                    } else {
                        Circle()
                            .stroke(Color(UIColor.separator), lineWidth: 1)
                    }
                }
                .frame(width: 19, height: 19)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func preview(isDark: Bool) -> some View {
        ZStack {
            if let image = wallpaper.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                // No custom photo: approximate the
                // default halo — a soft warm glow on
                // near black.
                Color.black
                RadialGradient(
                    colors: [Color.orange.opacity(0.55), Color.clear],
                    center: .top,
                    startRadius: 0,
                    endRadius: 110
                )
            }
            if isDark {
                Color.black.opacity(0.22)
            }
            VStack(spacing: 6) {
                Text("09:41")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                Capsule()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: 44, height: 7)
                Capsule()
                    .fill(Color.white.opacity(0.6))
                    .frame(width: 32, height: 7)
                Spacer()
            }
            .padding(.top, 16)
        }
        .frame(width: 74, height: 166)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

//
//  HomeAdapters.swift
//  LiveContainerSwiftUI
//
//  Small adapters for the transplanted old-zc Home Screen (§57):
//  onboarding (not transplanted), Add to Home Screen (through the
//  fork's web-clip path), and a Binding helper old zc's utilities
//  provided.
//

import SwiftUI

/// Old zc's onboarding model, stubbed: onboarding is not part of the
/// transplant, so it never presents and never covers the Home Screen.
@MainActor
@Observable
final class OnboardingModel {
    var isPresented = false
    var coversHomeScreen = false
}

/// An app asked to go on the iPhone's own Home Screen, with its icon
/// in the style the Home Screen shows it in (old zc).
struct AppShortcutRequest: Identifiable, Equatable {
    let id = UUID()
    let app: LCAppModel
    let style: GeneratedIconStyle

    static func == (lhs: AppShortcutRequest, rhs: AppShortcutRequest) -> Bool {
        lhs.id == rhs.id
    }
}

extension View {
    /// Puts the requested app on the iPhone's Home Screen as a web
    /// clip, the fork's way: generate the profile and hand it to
    /// Safari as a data URL to install.
    func appShortcutPresenter(_ request: Binding<AppShortcutRequest?>) -> some View {
        modifier(AppShortcutPresenter(request: request))
    }
}

private struct AppShortcutPresenter: ViewModifier {
    @Binding var request: AppShortcutRequest?
    @State private var safariURL: URL?
    @State private var isShowingSafari = false

    func body(content: Content) -> some View {
        content
            .onChange(of: request) { _, newRequest in
                guard let newRequest else { return }
                request = nil
                present(newRequest)
            }
            .fullScreenCover(isPresented: $isShowingSafari) {
                if let safariURL {
                    SafariView(url: .constant(safariURL))
                }
            }
    }

    private func present(_ shortcut: AppShortcutRequest) {
        let app = shortcut.app
        guard let profile = app.appInfo.generateWebClipConfig(
            withContainerId: app.uiSelectedContainer?.folderName,
            iconStyle: shortcut.style
        ), let data = try? PropertyListSerialization.data(
            fromPropertyList: profile, format: .xml, options: 0
        ), let url = URL(string: "data:application/x-apple-aspen-config;base64,\(data.base64EncodedString())") else {
            return
        }
        safariURL = url
        isShowingSafari = true
    }
}

extension Binding where Value == Bool {
    /// A Bool binding that is true while `item` is set, and clears it
    /// when set false (old zc ViewExtensions).
    static func isPresented<Item>(for item: Binding<Item?>) -> Self {
        Binding(
            get: { item.wrappedValue != nil },
            set: { if !$0 { item.wrappedValue = nil } }
        )
    }
}

/// Settings' explicit close, handed through the environment by the
/// old desktop's zoom presentation. The transplanted desktop
/// presents Settings itself, so nothing sets this now and the close
/// button falls back to dismiss(); the key stays so LCSettingsView
/// keeps compiling unchanged (§57).
private struct LCSettingsCloseKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var lcSettingsClose: (() -> Void)? {
        get { self[LCSettingsCloseKey.self] }
        set { self[LCSettingsCloseKey.self] = newValue }
    }
}

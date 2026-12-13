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

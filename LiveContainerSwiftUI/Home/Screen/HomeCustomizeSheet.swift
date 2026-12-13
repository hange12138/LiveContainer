//
//  HomeCustomizeSheet.swift
//  LiveContainerSwiftUI
//

import SwiftUI

/// Customize, from edit mode's Edit menu, as iOS's sheet that picks how the
/// Home Screen looks: here the app theme, Light, Dark or Automatic, which the
/// icons and widgets follow, as in Settings > Appearance.
struct HomeCustomizeSheet: View {
    @AppStorage(LCAppearance.defaultsKey, store: LCUtils.appGroupUserDefault) private var appearanceModeRawValue = LCAppearanceMode.automatic.rawValue
    @Environment(HomeScreenModel.self) private var model

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker(selection: $appearanceModeRawValue) {
                        ForEach(AppAppearance.allCases) { choice in
                            Text(choice.title).tag(choice.lcMode.rawValue)
                        }
                    } label: {
                        Text("zc.home.customize".loc)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }
            .navigationTitle("zc.home.customize".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("lc.common.done".loc, systemImage: "checkmark") {
                        model.isCustomizing = false
                    }
                }
            }
        }
        .tint(AppAccent.color)
        .presentationDetents([.height(420)])
    }
}

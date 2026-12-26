import SwiftUI

extension UnifiedView {

    @ViewBuilder
    var gameMenu: some View {
        Menu {
            Section {
                Picker("Game", selection: $selectedGame) {
                    ForEach(Game.allCases) { game in
                        Label {
                            Text(game.displayName)
                        } icon: {
                            Image(game.iconResource)
                        }
                        .tag(game)
                    }
                }
            }
            if selectedGame != .iidxInfinitas {
                Section("Shared.Version") {
                    if selectedGame == .soundVoltex {
                        Picker("Shared.Version", selection: $sdvxVersion) {
                            ForEach(SDVXVersion.supportedVersions.reversed(), id: \.self) { version in
                                Text(version.marketingName).tag(version)
                            }
                        }
                        .pickerStyle(.inline)
                    } else if selectedGame == .polarisChord {
                        Picker("Shared.Version", selection: $polarisChordVersion) {
                            ForEach(PolarisChordVersion.supportedVersions, id: \.self) { version in
                                Text(version.marketingName).tag(version)
                            }
                        }
                        .pickerStyle(.inline)
                    } else if selectedGame == .danceDanceRevolution {
                        Picker("Shared.Version", selection: $ddrVersion) {
                            ForEach(DDRVersion.supportedVersions, id: \.self) { version in
                                Text(version.marketingName).tag(version)
                            }
                        }
                        .pickerStyle(.inline)
                    } else {
                        Picker("Shared.Version", selection: $iidxVersion) {
                            ForEach(IIDXVersion.supportedVersions.reversed(), id: \.self) { version in
                                Text(version.marketingName).tag(version)
                            }
                        }
                        .pickerStyle(.inline)
                    }
                }
                .labelsVisibility(.visible)
            }
        } label: {
            HStack(spacing: 4.0) {
                Image(selectedGame.iconResource)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                Text(selectedGame.shortName)
                    .fontWeight(.bold)
                    .tint(.primary)
                Image(systemName: "chevron.down.circle.fill")
                    .font(.caption2.bold())
                    .symbolRenderingMode(.hierarchical)
                    .tint(.secondary)
            }
        }
        .menuActionDismissBehavior(.disabled)
    }
}

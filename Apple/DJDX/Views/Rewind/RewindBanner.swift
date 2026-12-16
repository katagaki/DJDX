import SwiftUI

struct RewindBanner: View {

    @AppStorage(wrappedValue: IIDXVersion.zinrai, "Global.IIDX.Version") var iidxVersion: IIDXVersion
    @AppStorage(wrappedValue: SDVXVersion.nabla, "Global.SDVX.Version") var sdvxVersion: SDVXVersion
    @AppStorage(wrappedValue: PolarisChordVersion.polarisChord, "Global.PolarisChord.Version")
    var polarisChordVersion: PolarisChordVersion
    @AppStorage(wrappedValue: DDRVersion.world, "Global.DDR.Version") var ddrVersion: DDRVersion
    @AppStorage(wrappedValue: GITADORAVersion.galaxyWaveDelta, "Global.GITADORA.Version")
    var gitadoraVersion: GITADORAVersion
    @AppStorage(wrappedValue: 0, "Rewind.DismissedYear") var dismissedYear: Int

    let game: Game

    @State var hasData: Bool = false
    @State var isPresentingRewind: Bool = false

    let year = RewindSeason.featuredYear()

    var accentColor: Color {
        game.accentColor(iidxVersion: iidxVersion, sdvxVersion: sdvxVersion,
                         polarisChordVersion: polarisChordVersion, ddrVersion: ddrVersion,
                         gitadoraVersion: gitadoraVersion)
    }

    var isVisible: Bool {
        hasData && RewindSeason.isInSeason() && dismissedYear != year
    }

    var body: some View {
        VStack(spacing: 0.0) {
            Color.clear
                .frame(height: 0.0)
            if isVisible {
                Button {
                    isPresentingRewind = true
                } label: {
                    HStack(spacing: 12.0) {
                        VStack(alignment: .leading, spacing: 0.0) {
                            Text(verbatim: "REWIND")
                                .font(.playline(size: 13.0, weight: .heavy, width: .expanded))
                            Text(verbatim: String(year))
                                .font(.scoreline(size: 28.0))
                        }
                        VStack(alignment: .leading, spacing: 2.0) {
                            Text("Rewind.Banner.Title.\(String(year))")
                                .font(.playline(size: 15.0))
                            Text("Rewind.Banner.Subtitle")
                                .font(.playline(size: 13.0, weight: .regular))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .multilineTextAlignment(.leading)
                    }
                    .foregroundStyle(.white)
                    .padding(.vertical, 12.0)
                    .padding(.leading, 14.0)
                    .padding(.trailing, 40.0)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        LinearGradient(
                            colors: [accentColor, accentColor.mix(with: .black, by: 0.6)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    }
                    .clipShape(.rect)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .topTrailing) {
                    Button("Shared.Done", systemImage: "xmark") {
                        withAnimation(.smooth.speed(2.0)) {
                            dismissedYear = year
                        }
                    }
                    .labelStyle(.iconOnly)
                    .font(.system(size: 11.0, weight: .bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 32.0, height: 32.0)
                    .contentShape(.rect)
                }
                .padding(.horizontal)
                .padding(.top, 10.0)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .task(id: game) {
            guard RewindSeason.isInSeason() else { return }
            let analyzer = RewindAnalyzer(game: game, iidxPlayType: .single,
                                          iidxVersion: iidxVersion, ddrStyle: .single)
            let years = await analyzer.availableYears()
            withAnimation(.smooth.speed(2.0)) {
                hasData = years.contains(year)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dataImported).receive(on: RunLoop.main)) { _ in
            Task {
                let analyzer = RewindAnalyzer(game: game, iidxPlayType: .single,
                                              iidxVersion: iidxVersion, ddrStyle: .single)
                hasData = await analyzer.availableYears().contains(year)
            }
        }
        .fullScreenCover(isPresented: $isPresentingRewind) {
            RewindView(game: game, year: year)
        }
    }
}

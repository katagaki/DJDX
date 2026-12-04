import SwiftUI

struct RewindView: View {

    @Environment(\.dismiss) var dismiss
    @Environment(\.displayScale) var displayScale

    @AppStorage(wrappedValue: IIDXVersion.zinrai, "Global.IIDX.Version") var iidxVersion: IIDXVersion
    @AppStorage(wrappedValue: SDVXVersion.nabla, "Global.SDVX.Version") var sdvxVersion: SDVXVersion
    @AppStorage(wrappedValue: PolarisChordVersion.polarisChord, "Global.PolarisChord.Version")
    var polarisChordVersion: PolarisChordVersion
    @AppStorage(wrappedValue: DDRVersion.world, "Global.DDR.Version") var ddrVersion: DDRVersion
    @AppStorage(wrappedValue: DDRPlayStyle.single, "Global.DDR.Style") var ddrStyle: DDRPlayStyle
    @AppStorage(wrappedValue: .single, "ScoresView.PlayTypeFilter") var playType: IIDXPlayType

    let game: Game

    @State var edition: RewindEdition?
    @State var editions: [RewindEdition] = []
    @State var summary: RewindSummary?
    @State var isLoading: Bool = true
    @State var pageIndex: Int = 0
    @State var progress: Double = 0.0
    @State var isPaused: Bool = false
    @State var pressStart: Date?
    @State var renderedCard: UIImage?
    @State var viewWidth: CGFloat = 400.0

    static let pageDuration: Double = 8.0
    static let controlHeight: CGFloat = 40.0

    init(game: Game, edition: RewindEdition? = nil) {
        self.game = game
        _edition = State(initialValue: edition)
    }

    var accentColor: Color {
        game.accentColor(iidxVersion: iidxVersion, sdvxVersion: sdvxVersion,
                         polarisChordVersion: polarisChordVersion, ddrVersion: ddrVersion)
    }

    var pages: [RewindPage] {
        summary.map(RewindPage.pages(for:)) ?? []
    }

    var currentPage: RewindPage? {
        pages.indices.contains(pageIndex) ? pages[pageIndex] : nil
    }

    var profileName: String? {
        switch game {
        case .iidxArcade: ShareCardProfile.iidx(playType: playType).playerName
        case .iidxInfinitas: nil
        case .soundVoltex: ShareCardProfile.sdvx().playerName
        case .danceDanceRevolution: ShareCardProfile.ddr(style: ddrStyle).playerName
        case .polarisChord: ShareCardProfile.polarisChord().playerName
        }
    }

    var body: some View {
        ZStack {
            RewindBackground(accentColor: accentColor, tint: currentPage?.tint ?? accentColor)
            content
                .padding(.top, 56.0)
                .padding(.bottom, 24.0)
        }
        .overlay(alignment: .top) {
            topBar
        }
        .contentShape(.rect)
        .gesture(storyGesture)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewWidth = $0 }
        .task(id: edition) {
            await load()
        }
        .task(id: "\(edition?.id ?? 0).\(isLoading).\(pageIndex).\(pages.count)") {
            await runTimer()
        }
    }

    // MARK: Content

    @ViewBuilder var content: some View {
        if isLoading {
            VStack(spacing: 16.0) {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                Text("Rewind.Loading")
                    .font(.playline(size: 15.0, weight: .regular))
            }
        } else if let summary, let currentPage {
            Group {
                if currentPage == .finale {
                    finale(summary)
                } else {
                    RewindPageView(page: currentPage, summary: summary, profileName: profileName)
                }
            }
            .id(currentPage)
            .transition(.asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 0.94)).combined(with: .offset(y: 24.0)),
                removal: .opacity
            ))
        } else {
            VStack(spacing: 12.0) {
                Image(systemName: "backward.end.alt.fill")
                    .font(.system(size: 44.0, weight: .bold))
                    .foregroundStyle(.white.opacity(0.75))
                Text("Rewind.Empty.Title")
                    .font(.playline(size: 22.0))
                Text("Rewind.Empty.Subtitle")
                    .font(.playline(size: 15.0, weight: .regular))
                    .foregroundStyle(.white.opacity(0.75))
                if !editions.isEmpty {
                    editionMenu
                        .padding(.top, 8.0)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32.0)
        }
    }

    var topBar: some View {
        VStack(spacing: 10.0) {
            HStack(spacing: 4.0) {
                ForEach(pages.indices, id: \.self) { index in
                    Capsule()
                        .fill(.white.opacity(0.3))
                        .overlay(alignment: .leading) {
                            GeometryReader { proxy in
                                Capsule()
                                    .fill(.white)
                                    .frame(width: proxy.size.width * fill(for: index))
                            }
                        }
                        .clipShape(.capsule)
                        .frame(height: 3.0)
                }
            }
            .frame(height: 3.0)
            HStack {
                if currentPage == .intro, editions.count > 1 {
                    editionMenu
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15.0, weight: .semibold))
                        .frame(width: Self.controlHeight, height: Self.controlHeight)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .accessibilityLabel(Text("Shared.Done"))
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16.0)
        .padding(.top, 8.0)
    }

    var editionMenu: some View {
        Menu {
            Picker(selection: $edition) {
                ForEach(editions) { edition in
                    Text(verbatim: edition.title).tag(Optional(edition))
                }
            } label: {
                EmptyView()
            }
        } label: {
            HStack(spacing: 4.0) {
                Text(verbatim: edition?.title ?? "")
                    .font(.playline(size: 15.0))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11.0, weight: .bold))
            }
            .padding(.horizontal, 16.0)
            .frame(height: Self.controlHeight)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
    }

    func finale(_ summary: RewindSummary) -> some View {
        VStack(spacing: 16.0) {
            VStack(spacing: 4.0) {
                Text("Rewind.Finale.Header")
                    .font(.playline(size: 28.0))
                Text(summary.hasProgress ? "Rewind.Finale.Caption" : "Rewind.Finale.NoProgress")
                    .font(.playline(size: 15.0, weight: .regular))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .multilineTextAlignment(.center)
            RewindShareCard(summary: summary, profileName: profileName, accentColor: accentColor,
                            isForExport: false)
                .frame(maxWidth: 360.0, maxHeight: .infinity)
            HStack(spacing: 12.0) {
                Button {
                    withAnimation(.smooth) { pageIndex = 0 }
                } label: {
                    Label("Rewind.Replay", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                if let renderedCard {
                    let image = Image(uiImage: renderedCard)
                    ShareLink(item: image, preview: SharePreview(Text(verbatim: "REWIND \(summary.edition.title)"),
                                                                image: image)) {
                        Label("Rewind.Share", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(accentColor)
                }
            }
            .controlSize(.large)
            .font(.playline(size: 15.0))
        }
        .frame(maxWidth: 420.0)
        .padding(.horizontal, 24.0)
        .task {
            renderCard(summary)
        }
    }

    // MARK: Behavior

    func fill(for index: Int) -> Double {
        if index < pageIndex { return 1.0 }
        if index > pageIndex { return 0.0 }
        return currentPage == .finale ? 1.0 : progress
    }

    var storyGesture: some Gesture {
        DragGesture(minimumDistance: 0.0)
            .onChanged { _ in
                if pressStart == nil {
                    pressStart = .now
                    isPaused = true
                }
            }
            .onEnded { value in
                let pressDuration = Date.now.timeIntervalSince(pressStart ?? .now)
                pressStart = nil
                isPaused = false
                if value.translation.height > 120.0, abs(value.translation.width) < 80.0 {
                    dismiss()
                    return
                }
                guard pressDuration < 0.3, abs(value.translation.width) < 20.0,
                      abs(value.translation.height) < 20.0, !isLoading else { return }
                if value.location.x < viewWidth * 0.3 {
                    goBack()
                } else {
                    advance()
                }
            }
    }

    func advance() {
        guard pageIndex < pages.count - 1 else { return }
        withAnimation(.smooth(duration: 0.45)) {
            pageIndex += 1
        }
    }

    func goBack() {
        guard pageIndex > 0 else {
            progress = 0.0
            return
        }
        withAnimation(.smooth(duration: 0.45)) {
            pageIndex -= 1
        }
    }

    func runTimer() async {
        progress = 0.0
        guard !isLoading, currentPage != nil, currentPage != .finale else { return }
        let tick = 0.05
        while progress < 1.0 {
            try? await Task.sleep(for: .seconds(tick))
            if Task.isCancelled { return }
            if !isPaused {
                progress = min(1.0, progress + tick / Self.pageDuration)
            }
        }
        advance()
    }

    func load() async {
        withAnimation(.smooth) {
            isLoading = true
        }
        renderedCard = nil
        let analyzer = RewindAnalyzer(game: game, iidxPlayType: playType, ddrStyle: ddrStyle)
        let available = await analyzer.editions()
        editions = available
        guard let selected = edition ?? analyzer.featuredEdition(in: available) ?? available.first else {
            withAnimation(.smooth) {
                summary = nil
                isLoading = false
            }
            return
        }
        guard selected == edition else {
            edition = selected
            return
        }
        let summary = await analyzer.summary(for: selected)
        guard selected == edition else { return }
        withAnimation(.smooth) {
            self.summary = summary
            pageIndex = 0
            isLoading = false
        }
    }

    func renderCard(_ summary: RewindSummary) {
        guard renderedCard == nil else { return }
        let renderer = ImageRenderer(content: RewindShareCard(summary: summary, profileName: profileName,
                                                              accentColor: accentColor))
        renderer.scale = max(displayScale, 3.0)
        renderedCard = renderer.uiImage
    }
}

struct RewindBackground: View {
    let accentColor: Color
    let tint: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let drift = Float(sin(time * 0.35)) * 0.12
            let sway = Float(cos(time * 0.27)) * 0.12
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                    [0.0, 0.5 + sway], [0.5 + drift, 0.5 - sway], [1.0, 0.5 + drift],
                    [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
                ],
                colors: [
                    accentColor.mix(with: .black, by: 0.35), accentColor.mix(with: .black, by: 0.6), .black,
                    accentColor.mix(with: tint, by: 0.45), accentColor.mix(with: .black, by: 0.5),
                    tint.mix(with: .black, by: 0.55),
                    .black, accentColor.mix(with: .black, by: 0.75), accentColor.mix(with: .black, by: 0.45)
                ]
            )
        }
        .animation(.smooth(duration: 0.8), value: tint)
        .ignoresSafeArea()
    }
}

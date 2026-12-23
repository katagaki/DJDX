import SwiftUI

struct CapturedPlayEditorLayout<Form: View>: View {
    let image: UIImage?
    let imageFilename: String
    let game: Game
    @ViewBuilder let form: Form

    var body: some View {
        GeometryReader { proxy in
            if proxy.size.width > proxy.size.height {
                HStack(spacing: 0.0) {
                    dockedImage(in: proxy, landscape: true)
                    form
                }
            } else {
                VStack(spacing: 0.0) {
                    dockedImage(in: proxy, landscape: false)
                    form
                }
            }
        }
    }

    @ViewBuilder
    private func dockedImage(in proxy: GeometryProxy, landscape: Bool) -> some View {
        if let image {
            if landscape {
                DetectorOverlayImage(image: image, imageFilename: imageFilename, game: game)
                    .frame(maxHeight: .infinity)
                    .frame(width: min(
                        proxy.size.height * image.size.width / image.size.height,
                        proxy.size.width / 2.0
                    ))
            } else {
                DetectorOverlayImage(image: image, imageFilename: imageFilename, game: game)
                    .frame(maxWidth: .infinity)
                    .frame(height: min(
                        proxy.size.width * image.size.height / image.size.width,
                        proxy.size.height / 2.0
                    ))
            }
            Divider()
                .ignoresSafeArea()
        }
    }
}

struct CapturedPlaySongField: View {
    @Environment(\.colorScheme) private var colorScheme

    @Binding var title: String
    @Binding var suggestions: [String]
    var isFocused: FocusState<Bool>.Binding
    let needsAttention: Bool
    var titleWeight: Font.Weight = .heavy
    var titleWidth: Font.Width = .compressed

    private var ink: Color { colorScheme == .dark ? .white : .black }

    var body: some View {
        VStack(spacing: 0.0) {
            HStack(spacing: 8.0) {
                TextField("Sessions.Detail.Song", text: $title)
                    .fontWeight(titleWeight)
                    .fontWidth(titleWidth)
                    .focused(isFocused)
                AttentionMark(isVisible: needsAttention)
            }
            .padding(.horizontal, 12.0)
            .padding(.vertical, 10.0)
            if isFocused.wrappedValue {
                ForEach(suggestions, id: \.self) { suggestion in
                    Divider()
                    Button {
                        title = suggestion
                        suggestions = []
                        isFocused.wrappedValue = false
                    } label: {
                        Text(verbatim: suggestion)
                            .font(.title3)
                            .fontWeight(titleWeight)
                            .fontWidth(titleWidth)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .padding(.horizontal, 12.0)
                            .padding(.vertical, 10.0)
                            .frame(maxWidth: .infinity, minHeight: 52.0, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .background(ink.opacity(0.06), in: .rect(cornerRadius: 8.0))
    }
}

struct SongSuggestion: Sendable {
    let title: String
    let compact: String
    var isPreferred: Bool = true

    nonisolated static func rank(needle: String, in index: [SongSuggestion]) -> [String] {
        if index.contains(where: { $0.compact == needle }) { return [] }

        let ranked = index.compactMap { entry -> (song: SongSuggestion, score: Double)? in
            let candidate = entry.compact
            guard candidate.count >= 2 else { return nil }
            if candidate.contains(needle) {
                return (entry, Double(candidate.count - needle.count) / Double(candidate.count))
            }
            let longest = max(candidate.count, needle.count)
            guard Double(abs(candidate.count - needle.count)) / Double(longest) <= 0.4 else { return nil }
            let ratio = needle.editRatio(to: candidate)
            guard ratio <= 0.4 else { return nil }
            return (entry, 1.0 + ratio)
        }
        .sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score < rhs.score }
            if lhs.song.isPreferred != rhs.song.isPreferred { return lhs.song.isPreferred }
            if lhs.song.title.count != rhs.song.title.count {
                return lhs.song.title.count < rhs.song.title.count
            }
            return lhs.song.title < rhs.song.title
        }

        return ranked.prefix(6).map(\.song.title)
    }
}

struct AttentionMark: View {
    let isVisible: Bool

    var body: some View {
        if isVisible {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.orange)
                .accessibilityLabel(Text("Sessions.Detail.NeedsAttention"))
        }
    }
}

extension Text {
    static func attentionTitle(_ key: LocalizedStringKey, needsAttention: Bool) -> Text {
        guard needsAttention else { return Text(key) }
        return Text(key) + Text(verbatim: " ") + Text(Image(systemName: "exclamationmark.circle.fill"))
            .foregroundColor(.orange)
    }
}

struct StyledNumberField<Label: View>: View {
    @Binding var value: Int
    let font: Font
    @ViewBuilder let label: (Int) -> Label
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack {
            TextField("", value: $value, format: .number.grouping(.never))
                .font(font)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .fixedSize()
                .focused($isFocused)
                .opacity(isFocused ? 1.0 : 0.0)
            if !isFocused {
                label(value)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
    }
}

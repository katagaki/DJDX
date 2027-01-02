import PhotosUI
import SwiftUI

struct CapturedPlayEditorLayout<Form: View>: View {
    let store: IIDXSessionStore
    let play: CapturedPlay
    let needsReview: Bool
    let loadFields: () -> Void
    let acceptAll: () -> Void
    @ViewBuilder let form: Form

    @State private var image: UIImage?
    @State private var imageData: Data?
    @State private var imageRevision = 0
    @State private var isLoadingImage = true
    @State private var selection: PhotosPickerItem?
    @State private var isConfirmingReplacement = false
    @State private var photoEdit: PhotoEdit?
    @State private var isReanalyzing = false
    @State private var photoError: PhotoError?

    private enum PhotoError: String, Identifiable {
        case load, save
        var id: String { rawValue }
    }

    private enum PhotoEdit: Equatable {
        case rotate
        case replace(PhotosPickerItem)
    }

    private var isBusy: Bool { photoEdit != nil || isReanalyzing }
    private var game: Game {
        switch play {
        case .iidx: .iidxArcade
        case .sdvx: .soundVoltex
        }
    }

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
        .disabled(isBusy)
        .background { AppBackgroundGradient() }
        .navigationTitle("Sessions.Detail.Title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { editorToolbar }
        .onAppear { reloadPlay() }
        .task(id: imageRevision) {
            let filename = play.rawImageFilename
            let data = await Task.detached { IIDXSessionImageStore.shared.data(for: filename) }.value
            guard !Task.isCancelled else { return }
            imageData = data
            image = data.flatMap { UIImage(data: $0) }
            isLoadingImage = false
        }
        .task(id: photoEdit) {
            if let photoEdit { await updatePhoto(photoEdit) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .capturedPlayDidChange)
            .receive(on: RunLoop.main)) { note in
            guard isReanalyzing, note.object as? String == play.id else { return }
            reloadPlay()
        }
        .onChange(of: selection) { _, item in
            guard let item else { return }
            if imageData == nil {
                selection = nil
                photoEdit = .replace(item)
            } else {
                isConfirmingReplacement = true
            }
        }
        .onChange(of: isConfirmingReplacement) {
            if !isConfirmingReplacement { selection = nil }
        }
        .alert(item: $photoError) { error in
            switch error {
            case .load:
                Alert(title: Text("Sessions.Photos.ImportFailed.Title"),
                      message: Text("Sessions.Photos.ImportFailed.Message"))
            case .save:
                Alert(title: Text("Sessions.Detail.PhotoSaveFailed"))
            }
        }
    }

    @ToolbarContentBuilder
    private var editorToolbar: some ToolbarContent {
        if let image {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: Image(uiImage: image),
                          preview: SharePreview("Sessions.Detail.Title", image: Image(uiImage: image)))
                    .disabled(isBusy || isLoadingImage)
            }
        }
        ToolbarItemGroup(placement: .bottomBar) {
            Button("Sessions.Detail.RotatePhoto", systemImage: "rotate.left") {
                photoEdit = .rotate
            }
            .disabled(isBusy || isLoadingImage || image == nil)
            PhotosPicker(selection: $selection, matching: .images) {
                Label("Sessions.Detail.ReplacePhoto", systemImage: "photo.on.rectangle")
            }
            .disabled(isBusy || isLoadingImage)
            .confirmationDialog(
                "Sessions.Detail.ReplacePhoto.Confirm", isPresented: $isConfirmingReplacement,
                titleVisibility: .visible, presenting: selection
            ) { item in
                Button("Sessions.Detail.ReplacePhoto", role: .destructive) { photoEdit = .replace(item) }
                Button(role: .cancel) {}
            }
        }
        ToolbarSpacer(.fixed, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            Button {
                reanalyze(allowsRotation: true)
            } label: {
                if isBusy {
                    ProgressView()
                } else {
                    Label("Sessions.Detail.Reprocess", systemImage: "text.viewfinder")
                }
            }
            .disabled(isBusy || isLoadingImage || image == nil)
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            Button(role: .confirm) { acceptAll() }
                .accessibilityLabel("Sessions.Detail.AcceptAll")
                .disabled(isBusy || !needsReview)
        }
    }

    private func reloadPlay() {
        store.reloadPlay(play)
        isReanalyzing = !play.state.isTerminal
        guard !isReanalyzing else { return }
        loadFields()
        reloadImage()
    }

    private func reloadImage() {
        isLoadingImage = true
        imageRevision += 1
    }

    private func reanalyze(allowsRotation: Bool) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        isReanalyzing = true
        store.reprocess(play, allowsRotation: allowsRotation)
    }

    private func updatePhoto(_ edit: PhotoEdit) async {
        defer { photoEdit = nil }
        let filename = play.rawImageFilename
        let original = imageData
        let data: Data?
        switch edit {
        case .replace(let item):
            guard let picked = try? await item.loadTransferable(type: Data.self) else {
                if !Task.isCancelled { photoError = .load }
                return
            }
            data = await Task.detached { IIDXSessionImageStore.encode(picked) }.value
        case .rotate:
            data = await Task.detached {
                original.flatMap { IIDXSessionImageStore.rotated($0, by: .left) }
            }.value
        }
        guard !Task.isCancelled else { return }
        guard let data, let updated = await Task.detached(operation: {
            IIDXSessionImageStore.shared.replace(data, filename: filename, ifUnchanged: original)
        }).value else {
            reloadImage()
            photoError = .save
            return
        }
        imageData = data
        image = updated
        if play.state != .done { reanalyze(allowsRotation: edit != .rotate) }
    }

    @ViewBuilder
    private func dockedImage(in proxy: GeometryProxy, landscape: Bool) -> some View {
        if let image {
            if landscape {
                DetectorOverlayImage(image: image, imageFilename: play.rawImageFilename, game: game)
                    .id(ObjectIdentifier(image))
                    .frame(maxHeight: .infinity)
                    .frame(width: min(
                        proxy.size.height * image.size.width / image.size.height,
                        proxy.size.width / 2.0
                    ))
            } else {
                DetectorOverlayImage(image: image, imageFilename: play.rawImageFilename, game: game)
                    .id(ObjectIdentifier(image))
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

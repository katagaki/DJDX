import SwiftUI

struct SDVXCapturedPlayDetailView: View {
    var store: IIDXSessionStore
    var play: SDVXCapturedPlay

    @State private var songTitle: String = ""
    @State private var difficulty: SDVXDifficulty = .unknown
    @State private var level: String = ""
    @State private var score: Int = 0
    @State private var exScore: Int = 0
    @State private var sCritical: Int = 0
    @State private var critical: Int = 0
    @State private var near: Int = 0
    @State private var error: Int = 0
    @State private var maxChain: Int = 0
    @State private var clearType: SDVXClearType = .unknown
    @State private var savedFields: [AnyHashable]?

    @State private var songs: [SDVXSongCandidate] = []
    @State private var songSuggestions: [String] = []
    @State private var searchTask: Task<Void, Never>?
    @State private var needsReview: Bool = false
    @FocusState private var songFieldFocused: Bool
    @FocusState private var levelFieldFocused: Bool

    var body: some View {
        CapturedPlayEditorLayout(
            store: store, play: .sdvx(play), needsReview: needsReview,
            loadFields: loadFields, acceptAll: acceptAll
        ) {
            editorForm
        }
        .task {
            if songs.isEmpty {
                songs = await Task.detached { SDVXSessionCaptureProcessor.fetchSongCandidates() }.value
            }
        }
        .onChange(of: fields) {
            guard let savedFields, fields != savedFields else { return }
            if songTitle != (play.songTitle ?? "") || difficulty != play.difficulty { fillLevel() }
            save()
        }
        .onChange(of: songTitle) { scheduleSuggestions() }
        .onChange(of: songFieldFocused) {
            if songFieldFocused {
                scheduleSuggestions()
            } else {
                searchTask?.cancel()
                songSuggestions = []
            }
        }
    }

    private var editorForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14.0) {
                Text("Sessions.Detail.Chart")
                    .sectionListHeader()
                CapturedPlaySongField(title: $songTitle, suggestions: $songSuggestions,
                                      isFocused: $songFieldFocused, needsAttention: songNeedsAttention,
                                      titleWeight: .bold, titleWidth: .standard)
                FilterChipGroup(title: Text.attentionTitle("Shared.Level",
                                                           needsAttention: needsReview && difficulty == .unknown)) {
                    ForEach(SDVXDifficulty.sorted, id: \.self) { option in
                        let tint = option.color
                        FilterChip(isOn: difficulty == option,
                                   isDimmed: difficulty != .unknown && difficulty != option, fill: tint) {
                            difficulty = option
                        } label: {
                            Text(verbatim: option.abbreviation)
                                .chipFont(size: 11.0, weight: .black)
                                .foregroundStyle(.white)
                                .strokeText(color: tint.mix(with: .black, by: 0.55), width: 0.55)
                        }
                    }
                }
                levelField
                Text("Sessions.Detail.Result")
                    .sectionListHeader()
                    .padding(.top, 6.0)
                FilterChipGroup(title: Text.attentionTitle("Sessions.Detail.ClearType",
                                                           needsAttention: clearTypeNeedsAttention)) {
                    ForEach(SDVXClearType.sortedWithoutNoPlay, id: \.self) { option in
                        FilterChip(isOn: clearType == option,
                                   isDimmed: !clearTypeIsUnset && clearType != option) {
                            clearType = option
                        } label: {
                            Text(verbatim: option.abbreviation)
                                .chipFont(size: 12.0) { .playline(size: $0, weight: .regular) }
                                .foregroundStyle(option.color)
                        }
                    }
                }
                resultEditor
            }
            .padding(.horizontal)
            .padding(.top, 8.0)
            .padding(.bottom, 24.0)
            .background {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { dismissKeyboard() }
            }
        }
        .contentMargins(.bottom, 72.0, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
    }

    private var levelField: some View {
        HStack(alignment: .center, spacing: 8.0) {
            Text("Shared.Difficulty")
                .cardLabel()
                .foregroundStyle(.secondary)
            AttentionMark(isVisible: needsReview && level.isEmpty)
            Spacer(minLength: 8.0)
            ZStack(alignment: .trailing) {
                TextField("", text: $level, prompt: Text(verbatim: "--"))
                    .font(.scoreline(.title3))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .focused($levelFieldFocused)
                    .opacity(levelFieldFocused || level.isEmpty ? 1.0 : 0.0)
                if !levelFieldFocused, !level.isEmpty {
                    LevelBadge(name: difficulty.rawValue, level: level, tint: difficulty.color, layout: .horizontal)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(.rect)
            .onTapGesture { levelFieldFocused = true }
        }
    }

    private var resultEditor: some View {
        VStack(spacing: 10.0) {
            Divider()
            HStack(alignment: .center, spacing: 8.0) {
                Text("Shared.Score")
                    .cardLabel()
                    .foregroundStyle(.secondary)
                AttentionMark(isVisible: needsReview && score <= 0)
                Spacer(minLength: 8.0)
                if score > 0 {
                    Text(verbatim: SDVXGrade.grade(forScore: score).rawValue)
                        .font(.playline(.title3))
                        .sdvxGradeText()
                }
                StyledNumberField(value: $score, font: .scoreline(.title3)) { value in
                    Text(verbatim: String(value))
                        .font(.scoreline(.title3))
                        .fontWidth(.standard)
                        .sdvxScoreText()
                }
            }
            Divider()
            numberRow(SDVXJudgment.sCritical.rawValue, value: $sCritical, color: SDVXJudgment.sCritical.color,
                      needsAttention: judgmentNeedsAttention)
            Divider()
            numberRow(SDVXJudgment.critical.rawValue, value: $critical, color: SDVXJudgment.critical.color,
                      needsAttention: judgmentNeedsAttention)
            Divider()
            numberRow(SDVXJudgment.near.rawValue, value: $near, color: SDVXJudgment.near.color)
            Divider()
            numberRow(SDVXJudgment.error.rawValue, value: $error, color: SDVXJudgment.error.color)
            Divider()
            numberRow("MAX CHAIN", value: $maxChain, color: .secondary)
            Divider()
            numberRow("EX SCORE", value: $exScore, color: .secondary)
            Divider()
        }
    }

    private func numberRow(_ title: String, value: Binding<Int>, color: Color,
                           needsAttention: Bool = false) -> some View {
        HStack(alignment: .center, spacing: 8.0) {
            Text(verbatim: title)
                .font(.playline(.subheadline))
                .foregroundStyle(color)
            AttentionMark(isVisible: needsAttention)
            Spacer(minLength: 8.0)
            StyledNumberField(value: value, font: .scoreline(.title3)) { number in
                Text(verbatim: String(number))
                    .font(.scoreline(.title3))
            }
        }
    }

    private var trimmedTitle: String { songTitle.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var clearTypeIsUnset: Bool { clearType == .noPlay || clearType == .unknown }
    private var songNeedsAttention: Bool { needsReview && trimmedTitle.isEmpty }
    private var clearTypeNeedsAttention: Bool { needsReview && clearTypeIsUnset }
    private var judgmentNeedsAttention: Bool { needsReview && sCritical + critical <= 0 }

    private var fields: [AnyHashable] {
        [songTitle, difficulty, level, score, exScore, sCritical, critical, near, error, maxChain, clearType]
    }

    private func scheduleSuggestions() {
        searchTask?.cancel()
        let needle = songTitle.compact
        guard songFieldFocused, !songs.isEmpty, needle.count >= 2 else {
            songSuggestions = []
            return
        }
        let titles = songs.map(\.title)
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(150))
            if Task.isCancelled { return }
            let results = await Task.detached {
                SongSuggestion.rank(needle: needle,
                                    in: titles.map { SongSuggestion(title: $0, compact: $0.compact) })
            }.value
            if Task.isCancelled { return }
            songSuggestions = results
        }
    }

    private func fillLevel() {
        guard difficulty != .unknown else { return }
        let key = SongTitleMatcher.key(for: songTitle)
        guard let known = songs.first(where: { $0.key == key })?.levels[difficulty.sdvxInSlot],
              Double(level).map({ Int($0) }) != Double(known).map({ Int($0) }) else { return }
        level = known
    }

    private func loadFields() {
        songTitle = play.songTitle ?? ""
        difficulty = play.difficulty
        level = play.level
        score = play.score
        exScore = play.exScore
        sCritical = play.sCritical
        critical = play.critical
        near = play.near
        error = play.error
        maxChain = play.maxChain
        clearType = play.clearType
        needsReview = play.state == .needsReview
        savedFields = fields
    }

    private func acceptAll() {
        endEditing()
        needsReview = false
        save()
    }

    private func endEditing() {
        songFieldFocused = false
        levelFieldFocused = false
        searchTask?.cancel()
        songSuggestions = []
    }

    private func dismissKeyboard() {
        endEditing()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func save() {
        savedFields = fields
        play.songTitle = trimmedTitle.isEmpty ? nil : trimmedTitle
        play.isSongMatched = !trimmedTitle.isEmpty
        play.difficulty = difficulty
        play.level = level
        play.score = score
        play.exScore = exScore
        play.sCritical = sCritical
        play.critical = critical
        play.near = near
        play.error = error
        play.maxChain = maxChain
        play.clearType = clearType
        store.saveCorrected(play)
    }
}

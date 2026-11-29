import SwiftUI

struct LampReportSheet: View {
    @Environment(\.dismiss) private var dismiss

    var source: String
    var songTitle: String
    var level: IIDXLevel
    var difficulty: Int
    var playType: IIDXPlayType
    var difficultyKey: String
    var snapshotAt: Int?

    @State private var reason: LampReportReason = .anomalousRate
    @State private var note: String = ""
    @State private var isSubmitting: Bool = false
    @State private var resultAlert: ReportAlert?

    private enum ReportAlert: Identifiable {
        case submitted
        case duplicate
        case error(LampError)

        var id: String {
            switch self {
            case .submitted: "submitted"
            case .duplicate: "duplicate"
            case .error: "error"
            }
        }
    }

    private var levelColor: Color {
        switch level {
        case .beginner: .green
        case .normal: .blue
        case .hyper: .orange
        case .another: .red
        case .leggendaria: .purple
        default: .accent
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 8.0) {
                        Text(verbatim: songTitle)
                            .font(.subheadline.bold())
                            .lineLimit(2)
                        Spacer()
                        HStack(spacing: 6.0) {
                            IIDXPlayTypeBadge(playType: playType, size: 11.0)
                            if difficulty > 0 {
                                LevelBadge(name: String(localized: String.LocalizationValue(level.rawValue)),
                                           level: String(difficulty), tint: levelColor, layout: .horizontal)
                            }
                        }
                    }
                }
                Section {
                    Picker("Lamp.Report.Reason", selection: $reason) {
                        ForEach(LampReportReason.allCases) { option in
                            Text(reasonLabel(option)).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Lamp.Report.Reason")
                }
                Section {
                    TextField("Lamp.Report.Note.Placeholder", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                        .onChange(of: note) { _, newValue in
                            if newValue.count > 280 {
                                note = String(newValue.prefix(280))
                            }
                        }
                } header: {
                    Text("Lamp.Report.Note")
                } footer: {
                    HStack {
                        Spacer()
                        Text(verbatim: "\(note.count)/280")
                            .font(.caption2.monospacedDigit())
                    }
                }
            }
            .navigationTitle("Lamp.Report.Title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) {
                        dismiss()
                    }
                    .disabled(isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSubmitting {
                        ProgressView()
                    } else {
                        Button("Lamp.Report.Submit") {
                            submit()
                        }
                        .disabled(!LampClient.isAvailable)
                    }
                }
            }
            .alert(item: $resultAlert) { alert in
                switch alert {
                case .submitted:
                    Alert(
                        title: Text("Lamp.Report.Success.Title"),
                        message: Text("Lamp.Report.Success.Message"),
                        dismissButton: .default(Text("Shared.OK")) { dismiss() }
                    )
                case .duplicate:
                    Alert(
                        title: Text("Lamp.Report.Duplicate.Title"),
                        message: Text("Lamp.Report.Duplicate.Message"),
                        dismissButton: .default(Text("Shared.OK")) { dismiss() }
                    )
                case .error(let error):
                    Alert(
                        title: Text("Lamp.Report.Failed.Title"),
                        message: Text(errorMessage(for: error)),
                        dismissButton: .default(Text("Shared.OK"))
                    )
                }
            }
        }
    }

    private func reasonLabel(_ reason: LampReportReason) -> LocalizedStringKey {
        switch reason {
        case .impossibleScore: "Lamp.Report.Reason.ImpossibleScore"
        case .anomalousRate: "Lamp.Report.Reason.AnomalousRate"
        case .duplicateChart: "Lamp.Report.Reason.DuplicateChart"
        case .wrongMetadata: "Lamp.Report.Reason.WrongMetadata"
        case .other: "Lamp.Report.Reason.Other"
        }
    }

    private func errorMessage(for error: LampError) -> LocalizedStringKey {
        switch error {
        case .rateLimited: "Lamp.Error.RateLimited"
        case .attestationRequired: "Lamp.Error.Attestation"
        case .unavailable: "Lamp.Unavailable"
        default: "Lamp.Error.Generic"
        }
    }

    private func submit() {
        isSubmitting = true
        Task {
            do {
                let identity: LampIdentity
                if let existing = LampKeychain.load() {
                    identity = existing
                } else {
                    let created = LampIdentity()
                    guard LampKeychain.save(created) else { throw LampError.server(nil) }
                    identity = created
                }
                let result = try await LampClient.shared.report(
                    source: source,
                    title: songTitle,
                    playType: playType.displayName(),
                    difficulty: difficultyKey,
                    reason: reason,
                    note: note,
                    snapshotAt: snapshotAt,
                    as: identity
                )
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                resultAlert = result.duplicate ? .duplicate : .submitted
            } catch let error as LampError {
                resultAlert = .error(error)
            } catch {
                resultAlert = .error(.server(nil))
            }
            isSubmitting = false
        }
    }
}

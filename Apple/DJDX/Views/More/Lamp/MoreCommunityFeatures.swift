import SwiftUI

struct MoreCommunityFeatures: View {

    @Environment(\.dismiss) var dismiss

    @AppStorage("Lamp.Enabled") var isEnabled: Bool = false
    @AppStorage("Lamp.UploadedFingerprint") var uploadedFingerprint: String = ""
    @State var currentFingerprint: String?
    @State var identity: LampIdentity? = LampKeychain.load()
    @State var isUploading: Bool = false
    @State var uploadedCount: Int?
    @State var uploadError: LampError?
    @State var isConfirmingDelete: Bool = false
    @State var isDeleting: Bool = false
    @State var isDeleteFailed: Bool = false
    @State var isSending: Bool = false
    @State var isReceiving: Bool = false
    @State var receivedIdentity: LampIdentity?
    @State var receivedPairingNumber: String = ""
    @State var isConfirmingReceive: Bool = false
    @State var isReceivedInvalid: Bool = false

    var body: some View {
        List {
            Section {
                Toggle("Lamp.Enable", isOn: enabledBinding)
                    .disabled(isDeleting)
            }
            if isEnabled, let identity {
                if hasPendingScores || isUploading {
                    Section {
                        Button {
                            upload(as: identity)
                        } label: {
                            HStack {
                                Text("Lamp.Upload")
                                Spacer()
                                if isUploading {
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(isUploading || !LampClient.isAvailable)
                    }
                }
                Section {
                    LabeledContent("Lamp.ContributorID") {
                        Text(verbatim: identity.contributorID)
                            .font(.footnote.monospaced())
                            .textSelection(.enabled)
                    }
                    LabeledContent("Lamp.DeletionCode") {
                        Text(verbatim: identity.deletionCode)
                            .font(.footnote.monospaced())
                            .textSelection(.enabled)
                    }
                    Button(role: .destructive) {
                        isConfirmingDelete = true
                    } label: {
                        HStack {
                            Text("Lamp.Delete")
                            Spacer()
                            if isDeleting {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isDeleting || !LampClient.isAvailable)
                }
            }
            Section {
                Button("Lamp.Send") {
                    isSending = true
                }
                .disabled(identity == nil || !isEnabled)
                Button("Lamp.Receive") {
                    isReceiving = true
                }
            } header: {
                Text("Lamp.Transfer.Header")
            }
        }
        .listStyle(.insetGrouped)
        .task(id: "\(isEnabled)\(identity?.contributorID ?? "")") {
            await refreshPendingScores()
        }
        .navigationTitle("Lamp.Title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .close) {
                    dismiss()
                }
            }
        }
        .fullScreenCover(isPresented: $isSending) {
            if let identity {
                ChartSenderView(message: identity.transferMessage)
            }
        }
        .fullScreenCover(isPresented: $isReceiving) {
            ChartReceiverView { message in
                receive(message)
            }
        }
        .alert("Lamp.Received.Title", isPresented: $isConfirmingReceive) {
            Button("Lamp.Received.Use", role: isReplacing ? .destructive : nil) {
                if let receivedIdentity { save(receivedIdentity) }
            }
            Button("Shared.Cancel", role: .cancel) {
                receivedIdentity = nil
            }
        } message: {
            if isReplacing {
                Text("Lamp.Received.Replace.\(receivedPairingNumber).\(receivedIdentity?.contributorID ?? "")")
            } else {
                Text("Lamp.Received.Message.\(receivedPairingNumber).\(receivedIdentity?.contributorID ?? "")")
            }
        }
        .alert("Lamp.Receive.Invalid", isPresented: $isReceivedInvalid) {
            Button("Shared.OK", role: .cancel) {
                // Dismisses the alert; no further action needed
            }
        }
        .alert("Lamp.Upload.Success.\(uploadedCount ?? 0)", isPresented: isPresentingUploadedCount) {
            Button("Shared.OK", role: .cancel) {
                uploadedCount = nil
            }
        } message: {
            Text("Lamp.Upload.Success.Message")
        }
        .alert("Lamp.Upload.Failed", isPresented: isPresentingUploadError) {
            Button("Shared.OK", role: .cancel) {
                uploadError = nil
            }
        } message: {
            Text(uploadErrorMessage)
        }
        .alert("Lamp.Delete.Confirm", isPresented: $isConfirmingDelete) {
            Button("Shared.Delete", role: .destructive) {
                if let identity { deleteSharedData(of: identity) }
            }
            Button("Shared.Cancel", role: .cancel) {
                // Dismisses the alert; no further action needed
            }
        } message: {
            Text("Lamp.Delete.Confirm.Message")
        }
        .alert("Lamp.Delete.Failed", isPresented: $isDeleteFailed) {
            Button("Shared.OK", role: .cancel) {
                // Dismisses the alert; no further action needed
            }
        }
    }

    var hasPendingScores: Bool {
        guard let currentFingerprint else { return false }
        return currentFingerprint != uploadedFingerprint
    }

    func refreshPendingScores() async {
        guard isEnabled, let identity else { return }
        let contributorID = identity.contributorID
        let fingerprint = await Task.detached(priority: .userInitiated) {
            let batches = LampScoreCollector.currentBatches()
            return batches.isEmpty ? nil : LampScoreCollector.fingerprint(of: batches, contributorID: contributorID)
        }.value
        withAnimation {
            currentFingerprint = fingerprint
        }
    }

    var enabledBinding: Binding<Bool> {
        Binding {
            isEnabled && identity != nil
        } set: { newValue in
            if newValue, identity == nil {
                let newIdentity = LampIdentity()
                guard LampKeychain.save(newIdentity) else { return }
                identity = newIdentity
            }
            withAnimation {
                isEnabled = newValue
            }
            if newValue, let identity, LampClient.isAvailable {
                Task { try? await LampClient.shared.enroll(identity) }
            }
        }
    }

    var isPresentingUploadedCount: Binding<Bool> {
        Binding { uploadedCount != nil } set: { if !$0 { uploadedCount = nil } }
    }

    var isPresentingUploadError: Binding<Bool> {
        Binding { uploadError != nil } set: { if !$0 { uploadError = nil } }
    }

    var uploadErrorMessage: LocalizedStringKey {
        switch uploadError {
        case .noScores: "Lamp.Error.NoScores"
        case .rateLimited: "Lamp.Error.RateLimited"
        case .attestationRequired: "Lamp.Error.Attestation"
        case .unavailable: "Lamp.Unavailable"
        default: "Lamp.Error.Generic"
        }
    }

    func upload(as identity: LampIdentity) {
        isUploading = true
        Task {
            do {
                let batches = await Task.detached(priority: .userInitiated) {
                    LampScoreCollector.currentBatches()
                }.value
                guard !batches.isEmpty else { throw LampError.noScores }
                let accepted = try await LampClient.shared.upload(batches, as: identity)
                let fingerprint = LampScoreCollector.fingerprint(of: batches, contributorID: identity.contributorID)
                withAnimation {
                    uploadedFingerprint = fingerprint
                    currentFingerprint = fingerprint
                }
                uploadedCount = accepted
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } catch let error as LampError {
                uploadError = error
            } catch {
                uploadError = .server(nil)
            }
            isUploading = false
        }
    }

    func deleteSharedData(of identity: LampIdentity) {
        isDeleting = true
        Task {
            do {
                try await LampClient.shared.deleteSharedData(of: identity)
                uploadedFingerprint = ""
                withAnimation {
                    isEnabled = false
                }
            } catch {
                isDeleteFailed = true
            }
            isDeleting = false
        }
    }

    func receive(_ message: [UInt8]) {
        guard let received = LampIdentity(transferMessage: message) else {
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                isReceivedInvalid = true
            }
            return
        }
        receivedIdentity = received
        receivedPairingNumber = ChartCodec.pairingNumber(for: message)
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            isConfirmingReceive = true
        }
    }

    var isReplacing: Bool {
        guard let identity, let receivedIdentity else { return false }
        return identity != receivedIdentity
    }

    func save(_ newIdentity: LampIdentity) {
        if LampKeychain.save(newIdentity) {
            identity = newIdentity
            withAnimation {
                isEnabled = true
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        receivedIdentity = nil
    }
}

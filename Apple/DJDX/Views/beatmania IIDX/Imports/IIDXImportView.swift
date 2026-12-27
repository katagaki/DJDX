import Komponents
import SwiftUI

struct IIDXImportView: View {

    @Environment(\.openURL) var openURL
    @Environment(\.colorScheme) var colorScheme: ColorScheme

    @Environment(\.dismiss) var dismiss

    @State var importProgress = ProgressReporter()

    @AppStorage(wrappedValue: .single, "ScoresView.PlayTypeFilter") var importPlayType: IIDXPlayType
    @AppStorage(wrappedValue: IIDXVersion.zinrai, "Global.IIDX.Version") var iidxVersion: IIDXVersion
    @AppStorage(wrappedValue: Game.iidxArcade, "Global.SelectedGame") var selectedGame: Game
    @AppStorage("Lamp.Enabled") var isLampEnabled: Bool = false
    @AppStorage("Lamp.PromptDismissed") var isLampPromptDismissed: Bool = false

    @State var importPath = NavigationPath()
    @State var importEntries: [IIDXImportEntry] = []

    @State var importToDate: Date = .now
    @State var importedPlayType: IIDXPlayType = .single
    @State var isAutoImportFailed: Bool = false
    @State var didImportSucceed: Bool = false
    @State var didWebImportSucceed: Bool = false
    @State var didTowerImportFail: Bool = false
    @State var autoImportFailedReason: ImportFailedReason?

    @State var isSelectingCSVFile: Bool = false
    @State var summaryTarget: ImportSummaryTarget?
    @State var isPendingTowerError: Bool = false
    @State var isShowingTowerError: Bool = false
    @State var isPendingLampPrompt: Bool = false
    @State var isShowingLampPrompt: Bool = false

    let actor = IIDXImporter()
    let fetcher = IIDXReader()

    var body: some View {
        NavigationStack(path: $importPath) {
            List {
                ForEach(importEntries) { entry in
                    Button {
                        summaryTarget = ImportSummaryTarget(id: entry.group.id, playType: entry.playType)
                    } label: {
                        HStack(alignment: .center, spacing: 6.0) {
                            if let playType = entry.playType {
                                Text(verbatim: playType.displayName())
                                    .fontWeight(.bold)
                                    .foregroundStyle(.secondary)
                                    .frame(minWidth: 26.0, alignment: .leading)
                            }
                            Text(entry.group.importDate, style: .date)
                                .foregroundStyle(.primary)
                            Spacer()
                            if let version = entry.group.iidxVersion {
                                Text(version.marketingName)
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundStyle(colorScheme == .dark ?
                                                     Color(uiColor: version.darkModeColor) :
                                                        Color(uiColor: version.lightModeColor))
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear)
                }
                .onDelete(perform: { indexSet in
                    deleteImport(indexSet)
                })
            }
            .listStyle(.plain)
            .navigationTitle("ViewTitle.Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Section {
                            Button("Calendar.Import.LoadSamples.Button") {
                                importSampleCSV()
                            }
                        } header: {
                            Text("Calendar.Import.LoadSamples.Description")
                        }
                    } label: {
                        Image(systemName: "questionmark.circle")
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0.0) {
                bottomBar()
                    .padding(.top, 2.0)
                    .contentShape(.rect)
                    .clipShape(.rect(cornerRadius: 24.0))
                    .glassEffect(.regular, in: .rect(cornerRadius: 24.0))
                    .padding()
            }
            .alert(
                "Alert.Import.Error.Title",
                isPresented: $isAutoImportFailed,
                actions: {
                    Button("Shared.OK", role: .cancel) {
                        isAutoImportFailed = false
                        importPath = NavigationPath()
                    }
                },
                message: {
                    Text((autoImportFailedReason ?? .serverError).message)
                }
            )
            .task {
                importToDate = .now
                await reloadImportGroups()
            }
            .onChange(of: didImportSucceed) { _, newValue in
                if newValue {
                    let wasWebImport = didWebImportSucceed
                    let towerFailed = didTowerImportFail
                    didImportSucceed = false
                    didWebImportSucceed = false
                    didTowerImportFail = false
                    importPath = NavigationPath()
                    NotificationCenter.default.post(name: .dataImported, object: nil)
                    Task {
                        await reloadImportGroups()
                        if let importGroup = await fetcher.importGroup(
                            for: importToDate,
                            version: selectedGame == .iidxInfinitas ? nil : iidxVersion,
                            containing: importedPlayType
                        ) {
                            if wasWebImport {
                                handlePostWebImport(willShowSummary: true)
                            }
                            if towerFailed {
                                isPendingTowerError = true
                            }
                            summaryTarget = ImportSummaryTarget(id: importGroup.id, playType: importedPlayType)
                        } else if towerFailed {
                            if wasWebImport {
                                handlePostWebImport(willShowSummary: true)
                            }
                            isShowingTowerError = true
                        } else if wasWebImport {
                            handlePostWebImport(willShowSummary: false)
                        }
                    }
                }
            }
            .sheet(item: $summaryTarget, onDismiss: {
                if isPendingTowerError {
                    isPendingTowerError = false
                    isShowingTowerError = true
                } else if isPendingLampPrompt {
                    isPendingLampPrompt = false
                    isShowingLampPrompt = true
                }
            }) { target in
                ImportSummaryView {
                    await IIDXImportSummaryBuilder.summary(importGroupID: target.id, playType: target.playType)
                }
            }
            .alert(
                "Alert.Import.TowerError.Title",
                isPresented: $isShowingTowerError,
                actions: {
                    Button("Shared.OK", role: .cancel) {
                        isShowingTowerError = false
                        if isPendingLampPrompt {
                            isPendingLampPrompt = false
                            isShowingLampPrompt = true
                        }
                    }
                },
                message: {
                    Text("Alert.Import.TowerError.Subtitle")
                }
            )
            .alert("Lamp.Prompt.Title", isPresented: $isShowingLampPrompt) {
                Button("Lamp.Prompt.Upload") {
                    optInAndUploadToLamp()
                }
                Button("Lamp.Prompt.Skip", role: .cancel) {
                }
                Button("Lamp.Prompt.Never", role: .destructive) {
                    isLampPromptDismissed = true
                }
            } message: {
                Text("Lamp.Prompt.Message")
            }
            .sheet(isPresented: $isSelectingCSVFile) {
                DocumentPicker(allowedUTIs: [.commaSeparatedText], onDocumentPicked: { urls in
                    importCSVs(from: urls)
                })
                .ignoresSafeArea(edges: [.bottom])
            }
            .navigationDestination(for: ImportPath.self) { viewPath in
                switch viewPath {
                case .importerWebIIDXSingle:
                    IIDXWebImporter(importToDate: $importToDate,
                                importMode: .single,
                                isAutoImportFailed: $isAutoImportFailed,
                                didImportSucceed: $didImportSucceed,
                                didWebImportSucceed: $didWebImportSucceed,
                                didTowerImportFail: $didTowerImportFail,
                                autoImportFailedReason: $autoImportFailedReason,
                                onScoresSavedBeforeLeave: {
                                    NotificationCenter.default.post(name: .dataImported, object: nil)
                                    Task { await reloadImportGroups() }
                                })
                case .importerWebIIDXDouble:
                    IIDXWebImporter(importToDate: $importToDate,
                                importMode: .double,
                                isAutoImportFailed: $isAutoImportFailed,
                                didImportSucceed: $didImportSucceed,
                                didWebImportSucceed: $didWebImportSucceed,
                                didTowerImportFail: $didTowerImportFail,
                                autoImportFailedReason: $autoImportFailedReason,
                                onScoresSavedBeforeLeave: {
                                    NotificationCenter.default.post(name: .dataImported, object: nil)
                                    Task { await reloadImportGroups() }
                                })
                default: Color.clear
                }
            }
        }
        .environment(importProgress)
        .progressOverlay(importProgress)
    }

    @ViewBuilder
    func bottomBar() -> some View {
        VStack(spacing: 16.0) {
            Picker("Shared.PlayType", selection: $importPlayType) {
                Text(verbatim: "SP")
                    .tag(IIDXPlayType.single)
                Text(verbatim: "DP")
                    .tag(IIDXPlayType.double)
            }
            .pickerStyle(.segmented)
            HStack(spacing: 8.0) {
                DatePicker("Calendar.Import.SelectDate",
                           selection: $importToDate,
                           in: ...Date.now,
                           displayedComponents: .date)
                .datePickerStyle(.compact)
            }
            HStack(spacing: 10.0) {
                Button {
                    importedPlayType = importPlayType
                    switch importPlayType {
                    case .single: importPath.append(ImportPath.importerWebIIDXSingle)
                    case .double: importPath.append(ImportPath.importerWebIIDXDouble)
                    }
                } label: {
                    VStack(spacing: 8.0) {
                        Image(systemName: "globe")
                            .font(.system(size: 24))
                            .frame(maxHeight: 30.0)
                        Text(.calendarImportFromWeb)
                            .fontWeight(.medium)
                            .font(.subheadline)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.accent)
                    .foregroundStyle(.white)
                    .adaptiveClipShape()
                }
                .popoverTip(StartHereTip(), arrowEdge: .bottom)
                Menu {
                    Section {
                        Button(.importerCsvDownloadButton, systemImage: "safari") {
                            openCSVDownloadPage()
                        }
                    } header: {
                        Text("Importer.CSV.Download.Description")
                            .foregroundColor(.primary)
                            .textCase(nil)
                            .font(.body)
                    }
                    Section {
                        Button(.importerCsvLoadButton, systemImage: "folder") {
                            isSelectingCSVFile = true
                        }
                    } header: {
                        Text("Importer.CSV.Load.Description")
                            .foregroundColor(.primary)
                            .textCase(nil)
                            .font(.body)
                    }
                    Section {
                        Button("Importer.CSV.Backup.Button", systemImage: "folder.badge.gearshape") {
                            let documentsUrl = FileManager.default.urls(for: .documentDirectory,
                                                                        in: .userDomainMask).first!
                            if let sharedUrl = URL(string: "shareddocuments://\(documentsUrl.path)"),
                               UIApplication.shared.canOpenURL(sharedUrl) {
                                UIApplication.shared.open(sharedUrl)
                            }
                        }
                    } header: {
                        Text("Importer.CSV.Backup.Description")
                            .foregroundColor(.primary)
                            .textCase(nil)
                            .font(.body)
                    }
                } label: {
                    VStack(spacing: 8.0) {
                        Image(systemName: "document.badge.plus")
                            .font(.system(size: 24))
                            .frame(maxHeight: 30.0)
                        Text(.calendarImportFromCSV)
                            .fontWeight(.medium)
                            .font(.subheadline)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.accent)
                    .foregroundStyle(.white)
                    .adaptiveClipShape()
                }
                .menuOrder(.fixed)
            }
        }
        .padding(12.0)
    }

    func reloadImportGroups() async {
        importEntries = await fetcher.importEntriesSortedByDateDescending()
    }

    func deleteImport(_ indexSet: IndexSet) {
        let entriesToDelete = indexSet.map { importEntries[$0] }
        Task {
            for entry in entriesToDelete {
                await actor.deleteImport(entry)
            }
            await reloadImportGroups()
            NotificationCenter.default.post(name: .dataImported, object: nil)
        }
    }

    func openCSVDownloadPage() {
        let source: IIDXScoreSource = selectedGame == .iidxInfinitas ? .infinitas : .arcade(iidxVersion)
        openURL(source.downloadPageURL())
    }

    func importSampleCSV() {
        importProgress.show(
            title: "Alert.Importing.Title",
            message: "Alert.Importing.Text"
        )
        Task { await performSampleCSVImport() }
    }

    private func performSampleCSVImport() async {
        guard await !actor.hasScores(on: importToDate, for: .single, version: iidxVersion) else {
            importProgress.hide()
            autoImportFailedReason = .scoresAlreadyImported
            isAutoImportFailed = true
            return
        }
        do {
            let committed = try await actor.importSampleCSV(
                to: importToDate,
                for: .single,
                from: iidxVersion
            ) { progress in
                if let currentFileProgress = progress.currentFileProgress,
                   let currentFileTotal = progress.currentFileTotal,
                   currentFileTotal > 0 {
                    let percentage = (currentFileProgress * 100) / currentFileTotal
                    Task { @MainActor in importProgress.updateProgress(percentage) }
                }
            }
            importedPlayType = .single
            finishImport(succeeded: committed > 0)
        } catch {
            finishImport(failedReason: .serverError)
        }
    }

    func importCSVs(from urls: [URL]) {
        importProgress.show(
            title: "Alert.Importing.Title",
            message: "Alert.Importing.Text"
        )
        Task { await performCSVImport(from: urls) }
    }

    private func performCSVImport(from urls: [URL]) async {
        importedPlayType = importPlayType
        do {
            let committed = try await actor.importCSVs(
                urls: urls,
                to: importToDate,
                for: importPlayType,
                from: iidxVersion
            ) { progress in
                if let filesProcessed = progress.filesProcessed,
                   let fileCount = progress.fileCount {
                    Task { @MainActor in
                        importProgress.updateTitle("Alert.Importing.Title.\(filesProcessed).\(fileCount)")
                    }
                }
                if let currentFileProgress = progress.currentFileProgress,
                   let currentFileTotal = progress.currentFileTotal,
                   currentFileTotal > 0 {
                    let percentage = (currentFileProgress * 100) / currentFileTotal
                    Task { @MainActor in importProgress.updateProgress(percentage) }
                }
            }
            finishImport(succeeded: committed > 0)
        } catch {
            finishImport(failedReason: .serverError)
        }
    }

    private func finishImport(succeeded: Bool) {
        if succeeded {
            importProgress.hide()
            didImportSucceed = true
        } else {
            finishImport(failedReason: .noPlayData)
        }
    }

    private func finishImport(failedReason: ImportFailedReason) {
        importProgress.hide()
        autoImportFailedReason = failedReason
        isAutoImportFailed = true
    }

    private func handlePostWebImport(willShowSummary: Bool) {
        guard LampClient.isAvailable else { return }
        if isLampEnabled {
            if let identity = LampKeychain.load() {
                uploadPendingToLamp(as: identity)
            }
        } else if !isLampPromptDismissed {
            if willShowSummary {
                isPendingLampPrompt = true
            } else {
                isShowingLampPrompt = true
            }
        }
    }

    private func optInAndUploadToLamp() {
        let identity: LampIdentity
        if let existing = LampKeychain.load() {
            identity = existing
        } else {
            let created = LampIdentity()
            guard LampKeychain.save(created) else { return }
            identity = created
        }
        isLampEnabled = true
        uploadPendingToLamp(as: identity)
    }

    private func uploadPendingToLamp(as identity: LampIdentity) {
        Task.detached(priority: .utility) {
            let batches = LampScoreCollector.pendingBatches(for: identity.contributorID)
            guard !batches.isEmpty else { return }
            _ = try? await LampClient.shared.upload(batches, as: identity)
        }
    }
}

import SwiftUI

struct PolarisChordImportView: View {

    @Environment(\.dismiss) var dismiss

    @State var importProgress = ProgressReporter()

    @State var importPath = NavigationPath()
    @State var importToDate: Date = .now
    @State var isAutoImportFailed: Bool = false
    @State var didImportSucceed: Bool = false
    @State var autoImportFailedReason: ImportFailedReason?
    @State var importGroups: [PolarisChordImportGroupInfo] = []
    @State var summaryTarget: ImportSummaryTarget?

    let importer = PolarisChordImporter()
    let fetcher = PolarisChordReader()

    enum PolarisChordImportPath: Hashable {
        case web
    }

    var body: some View {
        NavigationStack(path: $importPath) {
            List {
                ForEach(importGroups) { group in
                    Button {
                        summaryTarget = ImportSummaryTarget(id: group.id)
                    } label: {
                        HStack(alignment: .center, spacing: 6.0) {
                            Text(group.date, style: .date)
                                .foregroundStyle(.primary)
                            Spacer()
                            if let version = group.version {
                                Text(version.marketingName)
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundStyle(.secondary)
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
                    Button(role: .close) { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0.0) {
                WebImportBar(importToDate: $importToDate) { importPath.append(PolarisChordImportPath.web) }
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
                message: { Text((autoImportFailedReason ?? .serverError).message) }
            )
            .onChange(of: didImportSucceed) { _, newValue in
                if newValue {
                    didImportSucceed = false
                    importPath = NavigationPath()
                    NotificationCenter.default.post(name: .dataImported, object: nil)
                    Task {
                        await reloadImportGroups()
                        if let importGroupID = await fetcher.importGroupID(for: importToDate) {
                            summaryTarget = ImportSummaryTarget(id: importGroupID)
                        }
                    }
                }
            }
            .sheet(item: $summaryTarget) { target in
                ImportSummaryView {
                    await PolarisChordImportSummaryBuilder.summary(importGroupID: target.id)
                }
            }
            .task {
                await reloadImportGroups()
            }
            .navigationDestination(for: PolarisChordImportPath.self) { path in
                switch path {
                case .web:
                    PolarisChordWebImporter(importToDate: $importToDate,
                                            isAutoImportFailed: $isAutoImportFailed,
                                            didImportSucceed: $didImportSucceed,
                                            autoImportFailedReason: $autoImportFailedReason)
                }
            }
        }
        .environment(importProgress)
        .progressOverlay(importProgress)
    }

    @ViewBuilder

    func reloadImportGroups() async {
        importGroups = await fetcher.allImportGroups()
    }

    func deleteImport(_ indexSet: IndexSet) {
        let groupsToDelete = indexSet.map { importGroups[$0] }
        Task {
            for group in groupsToDelete {
                await importer.deleteImportGroup(id: group.id)
            }
            await reloadImportGroups()
            NotificationCenter.default.post(name: .dataImported, object: nil)
        }
    }

        case .scoresAlreadyImported:
            return NSLocalizedString("Alert.Import.Error.Subtitle.ScoresAlreadyImported", comment: "")
}

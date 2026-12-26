import SwiftUI
import TipKit
import WebKit

struct MoreMenu: View {

    @EnvironmentObject var navigationManager: NavigationManager

    @AppStorage(wrappedValue: true, "More.General.ShowProfileHeader") var showProfileHeader: Bool

    let importer = IIDXImporter()
    let sdvxImporter = SDVXImporter()
    let polarisChordImporter = PolarisChordImporter()

    @State var isPresentingExternalDataSources: Bool = false
    @State var isPresentingICloudBackup: Bool = false
    @State var isPresentingRadarMaker: Bool = false
    @State var isPresentingCommunityFeatures: Bool = false
    @State var isPresentingTierList: Bool = false
    @State var isPresentingRewind: Bool = false
    @State var isPresentingAttributions: Bool = false
    @State var isConfirmingWebDataDelete: Bool = false
    @State var isConfirmingResetLayout: Bool = false
    @State var isPresentingFreeUpSpace: Bool = false
    @State var freeUpSpaceProgress = ProgressReporter()
    @State var isPromptingScoreDeleteCode: Bool = false
    @State var isConfirmingScoreDataDelete: Bool = false
    @State var isPresentingDisclaimer: Bool = false
    @State var isEditingKonamiIDEmail: Bool = false
    @State var konamiIDEmailEntry: String = ""
    @State var scoreDeleteCode: String = ""
    @State var scoreDeleteCodeEntry: String = ""

    var body: some View {
        Menu {
            Section("More.General.Header") {
                Button("More.ExternalData.Header", image: .iconAnalytics) {
                    isPresentingExternalDataSources = true
                }
                Button("More.ManageData.CommunityFeatures", systemImage: "person.3") {
                    isPresentingCommunityFeatures = true
                }
                Toggle("More.General.ShowProfileHeader", systemImage: "person.crop.circle", isOn: $showProfileHeader)
            }
            Section {
                Button("More.KonamiIDEmail", systemImage: "envelope") {
                    konamiIDEmailEntry = UserDefaults.standard.string(forKey: "Global.KonamiID.Email") ?? ""
                    isEditingKonamiIDEmail = true
                }
            }
            Section {
                Button("More.RadarMaker.Header", systemImage: "hexagon") {
                    isPresentingRadarMaker = true
                }
                Button("TierList.Title", systemImage: "square.stack.3d.up") {
                    isPresentingTierList = true
                }
                if RewindSeason.isInSeason() {
                    Button("Rewind.MenuTitle.\(String(RewindSeason.featuredYear()))",
                           systemImage: "backward.end.alt") {
                        isPresentingRewind = true
                    }
                }
            }
            Section("More.ManageData.Header") {
                Button("More.ManageData.Backup", systemImage: "icloud") {
                    isPresentingICloudBackup = true
                }
                Button("More.ManageData.FreeUpSpace", systemImage: "externaldrive.badge.minus") {
                    isPresentingFreeUpSpace = true
                }
                Menu("More.ManageData.DeleteOrReset", systemImage: "trash") {
                    Button("More.ManageData.ResetLayout", systemImage: "arrow.counterclockwise") {
                        isConfirmingResetLayout = true
                    }
                    Button("More.ManageData.DeleteWebData", image: .globeSlash) {
                        isConfirmingWebDataDelete = true
                    }
                    Button("More.ManageData.DeleteScoreData", systemImage: "trash") {
                        beginScoreDataDelete()
                    }
                }
            }
            Section {
                Link(destination: SupportLink.url) {
                    Label("More.Feedback", systemImage: "text.bubble")
                }
                Link(destination: URL(string: "https://github.com/katagaki/DJDX")!) {
                    Label("More.GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Button("More.Attributions") {
                    isPresentingAttributions = true
                }
                Button("More.Disclaimer") {
                    isPresentingDisclaimer = true
                }
            }
        } label: {
            Label("Tab.More", systemImage: "ellipsis")
        }
        .menuActionDismissBehavior(.disabled)
        .popoverTip(ExternalDataSourcesTip(), arrowEdge: .top)
        .sheet(isPresented: $isPresentingExternalDataSources) {
            NavigationStack {
                MoreExternalDataSources()
            }
        }
        .sheet(isPresented: $isPresentingICloudBackup) {
            NavigationStack {
                MoreICloudBackup()
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $isPresentingCommunityFeatures) {
            NavigationStack {
                MoreCommunityFeatures()
            }
        }
        .sheet(isPresented: $isPresentingRadarMaker) {
            NavigationStack {
                MoreRadarMaker()
            }
        }
        .sheet(isPresented: $isPresentingTierList) {
            NavigationStack {
                TierListView(game: Game.stored)
            }
        }
        .fullScreenCover(isPresented: $isPresentingRewind) {
            RewindView(game: Game.stored)
        }
        .sheet(isPresented: $isPresentingAttributions) {
            NavigationStack {
                MoreLicensesView()
            }
        }
        .alert("Alert.DeleteData.Web.Title", isPresented: $isConfirmingWebDataDelete) {
            Button("Alert.DeleteData.Web.Confirm", role: .destructive) {
                deleteAllWebData()
            }
            Button("Shared.Cancel", role: .cancel) {
                // Dismisses the alert; no further action needed
            }
        } message: {
            Text("Alert.DeleteData.Web.Subtitle")
        }
        .alert("Alert.FreeUpSpace.Title", isPresented: $isPresentingFreeUpSpace) {
            Button("Alert.FreeUpSpace.CleanUp") {
                freeUpSpace(title: "Alert.FreeUpSpace.CleaningUp") {
                    await ICloudBackupManager.pruneStorage()
                }
            }
            Button("Alert.FreeUpSpace.CompressPhotos") {
                freeUpSpace(title: "Alert.FreeUpSpace.CompressingPhotos") {
                    _ = await StoragePruner.compressSessionImages()
                }
            }
            Button("Shared.Cancel", role: .cancel) {
                // Dismisses the alert; no further action needed
            }
        } message: {
            Text("Alert.FreeUpSpace.Subtitle")
        }
        .progressCover(freeUpSpaceProgress)
        .alert("Alert.ResetLayout.Title", isPresented: $isConfirmingResetLayout) {
            Button("Alert.ResetLayout.Confirm", role: .destructive) {
                resetLayout()
            }
            Button("Shared.Cancel", role: .cancel) {
                // Dismisses the alert; no further action needed
            }
        } message: {
            Text("Alert.ResetLayout.Subtitle")
        }
        .alert("Alert.DeleteData.Score.Code.Title", isPresented: $isPromptingScoreDeleteCode) {
            TextField("Alert.DeleteData.Score.Code.Placeholder", text: $scoreDeleteCodeEntry)
                .keyboardType(.numberPad)
            Button("Shared.Continue") {
                if scoreDeleteCodeEntry == scoreDeleteCode {
                    isConfirmingScoreDataDelete = true
                }
            }
            Button("Shared.Cancel", role: .cancel) {
                scoreDeleteCodeEntry = ""
            }
        } message: {
            Text("Alert.DeleteData.Score.Code.Subtitle\(scoreDeleteCode)")
        }
        .alert("Alert.DeleteData.Score.Title", isPresented: $isConfirmingScoreDataDelete) {
            Button("Alert.DeleteData.Score.Confirm", role: .destructive) {
                deleteAllScoreData()
            }
            Button("Shared.Cancel", role: .cancel) {
                // Dismisses the alert; no further action needed
            }
        } message: {
            Text("Alert.DeleteData.Score.Subtitle")
        }
        .konamiIDEmailAlert(isPresented: $isEditingKonamiIDEmail, entry: $konamiIDEmailEntry)
        .alert("More.Disclaimer", isPresented: $isPresentingDisclaimer) {
            Button("Shared.OK", role: .cancel) {
                // Dismisses the alert; no further action needed
            }
        } message: {
            Text("More.Disclaimer.NotAffiliated")
        }
    }

    func freeUpSpace(title: String, operation: @escaping () async -> Void) {
        freeUpSpaceProgress.show(title: title, message: "", isIndeterminate: true)
        Task {
            async let minimumDuration: Void? = try? Task.sleep(for: .seconds(1))
            await operation()
            _ = await minimumDuration
            freeUpSpaceProgress.hide()
        }
    }

    func beginScoreDataDelete() {
        scoreDeleteCode = String(format: "%06d", Int.random(in: 0...999999))
        scoreDeleteCodeEntry = ""
        isPromptingScoreDeleteCode = true
    }

    func deleteAllWebData() {
        WKWebsiteDataStore.default()
            .fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { records in
                records.forEach { record in
                    WKWebsiteDataStore.default().removeData(
                        ofTypes: record.dataTypes,
                        for: [record],
                        completionHandler: {
                            // Fire-and-forget removal; nothing to do on completion
                        }
                    )
                }
            }
    }

    func deleteAllScoreData() {
        Task {
            await importer.deleteAllScoreData()
            await sdvxImporter.deleteAllScoreData()
            await polarisChordImporter.deleteAllScoreData()
            await DDRImporter().deleteAllScoreData()
            await MainActor.run {
                NotificationCenter.default.post(name: .dataImported, object: nil)
            }
        }
    }

    func resetLayout() {
        let defaults = UserDefaults.standard
        let encoder = JSONEncoder()
        defaults.set((try? encoder.encode(AnalyticsCardType.defaultOrder)) ?? Data(),
                     forKey: "Analytics.CardOrder")
        defaults.set((try? encoder.encode(AnalyticsCardType.defaultVisible)) ?? Data(),
                     forKey: "Analytics.VisibleCards")
        defaults.set((try? encoder.encode(PerLevelCardID.defaultOrder)) ?? Data(),
                     forKey: "Analytics.PerLevelCardOrder")
        defaults.set((try? encoder.encode(PerLevelCardID.defaultVisible)) ?? Data(),
                     forKey: "Analytics.VisiblePerLevelCards")
        for game in ["SDVX", "DDR", "PolarisChord"] {
            defaults.set(Data(), forKey: "Analytics.\(game).CardOrder")
            defaults.set(Data(), forKey: "Analytics.\(game).VisibleCards")
            defaults.set(false, forKey: "Analytics.\(game).OverviewCollapsed")
            defaults.set(false, forKey: "Analytics.\(game).LastPlayCollapsed")
        }
        defaults.set(true, forKey: AnalyticsSectionVisibility.overviewKey)
        defaults.set(true, forKey: AnalyticsSectionVisibility.lastPlayKey)
        defaults.set(true, forKey: AnalyticsSectionVisibility.perLevelKey)
        defaults.set(true, forKey: AnalyticsSectionVisibility.goalsKey)
        defaults.set(true, forKey: "Sessions.Visible")
        defaults.set(true, forKey: "Sessions.Expanded")
        defaults.set(true, forKey: AnalyticsSectionVisibility.scoreDataKey)
        defaults.set("", forKey: IIDXPlayDataSection.orderKey)
        defaults.set(AnalyticsSuggestionCardID.encodedHidden(AnalyticsSuggestionCardID.defaultHidden),
                     forKey: AnalyticsSuggestionCardID.hiddenCardsKey)
        defaults.set(Data(), forKey: AnalyticsSuggestionCardID.expandedCardsKey)
        NotificationCenter.default.post(name: .analyticsLayoutReset, object: nil)
    }
}

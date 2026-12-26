import SwiftUI
import UIKit
import WebKit

struct IIDXWebImporter: View {
    @Binding var importToDate: Date
    @State var importMode: IIDXImportMode
    @Binding var isAutoImportFailed: Bool
    @Binding var didImportSucceed: Bool
    @Binding var didWebImportSucceed: Bool
    @Binding var didTowerImportFail: Bool
    @Binding var autoImportFailedReason: ImportFailedReason?

    @State private var loadingState = WebImporterLoadingState()

    init(
        importToDate: Binding<Date> = .constant(Date()),
        importMode: IIDXImportMode,
        isAutoImportFailed: Binding<Bool>,
        didImportSucceed: Binding<Bool>,
        didWebImportSucceed: Binding<Bool> = .constant(false),
        didTowerImportFail: Binding<Bool> = .constant(false),
        autoImportFailedReason: Binding<ImportFailedReason?>
    ) {
        self._importToDate = importToDate
        self._importMode = State(initialValue: importMode)
        self._isAutoImportFailed = isAutoImportFailed
        self._didImportSucceed = didImportSucceed
        self._didWebImportSucceed = didWebImportSucceed
        self._didTowerImportFail = didTowerImportFail
        self._autoImportFailedReason = autoImportFailedReason
    }

    var body: some View {
        WebViewForImporter(
            importToDate: $importToDate,
            importMode: $importMode,
            isAutoImportFailed: $isAutoImportFailed,
            didImportSucceed: $didImportSucceed,
            didWebImportSucceed: $didWebImportSucceed,
            didTowerImportFail: $didTowerImportFail,
            autoImportFailedReason: $autoImportFailedReason,
            loadingState: loadingState
        )
        .navigationTitle("ViewTitle.Importer.Web")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.visible, for: .navigationBar)
        .background {
            ProgressView { Text(loadingState.label) }
        }
        .padding(0.0)
    }
}

struct WebViewForImporter: UIViewRepresentable, @preconcurrency UpdateScoreDataDelegate {

    @Environment(\.dismiss) var dismiss
    @Environment(ProgressReporter.self) var progressReporter

    @Binding var importToDate: Date
    @Binding var importMode: IIDXImportMode
    @Binding var isAutoImportFailed: Bool
    @Binding var didImportSucceed: Bool
    @Binding var didWebImportSucceed: Bool
    @Binding var didTowerImportFail: Bool
    @Binding var autoImportFailedReason: ImportFailedReason?

    let loadingState: WebImporterLoadingState

    @AppStorage(wrappedValue: IIDXVersion.zinrai, "Global.IIDX.Version") var iidxVersion: IIDXVersion
    @AppStorage(wrappedValue: Game.iidxArcade, "Global.SelectedGame") var selectedGame: Game

    var scoreSource: IIDXScoreSource {
        selectedGame == .iidxInfinitas ? .infinitas : .arcade(iidxVersion)
    }

    let webView = makeImporterWebView()

    func makeUIView(context: Context) -> WKWebView {
        webView.navigationDelegate = context.coordinator
        webView.addKonamiIDLoginAutofill()
        webView.layer.opacity = 0.0
        webView.load(URLRequest(url: scoreSource.loginPageRedirectURL(style: scoreSource.style(for: importMode))))
        #if DEBUG
        webView.isInspectable = true
        #endif
        return webView
    }

    func makeCoordinator() -> CoordinatorForImporter {
        Coordinator(delegate: self, importMode: importMode, source: scoreSource, loadingState: loadingState)
    }

    func updateUIView(_: WKWebView, context _: Context) {
    }

    func importScoreData(using csvString: String, towerData: String? = nil, towerFetchFailed: Bool = false) async {
        progressReporter.show(
            title: "Alert.Importing.Title",
            message: "Alert.Importing.Text"
        )
        let actor = IIDXImporter()
        let outcome = await IIDXWebImportLogic.executeImport(
            csvString: csvString,
            towerData: towerData,
            towerFetchFailed: towerFetchFailed,
            importMain: { csv in
                try await actor.importCSV(
                    csv: csv,
                    to: importToDate,
                    for: importMode,
                    from: iidxVersion,
                    isLampEligible: true
                ) { progress in
                    if let currentFileProgress = progress.currentFileProgress,
                       let currentFileTotal = progress.currentFileTotal,
                       currentFileTotal > 0 {
                        let percentage = (currentFileProgress * 100) / currentFileTotal
                        Task { @MainActor in progressReporter.updateProgress(percentage) }
                    }
                }
            },
            importTower: { towerCSV in
                try await actor.importCSV(
                    csv: towerCSV,
                    to: importToDate,
                    for: .tower,
                    from: iidxVersion
                )
            }
        )
        switch outcome {
        case .succeeded(_, let towerFailed):
            dismiss()
            progressReporter.hide()
            didTowerImportFail = towerFailed
            didWebImportSucceed = true
            didImportSucceed = true
        case .failed(let reason):
            stopProcessing(with: reason)
        }
    }

    func stopProcessing(with reason: ImportFailedReason) {
        dismiss()
        progressReporter.hide()
        autoImportFailedReason = reason
        isAutoImportFailed = true
    }
}

class CoordinatorForImporter: NSObject, WKNavigationDelegate {
    var delegate: UpdateScoreDataDelegate
    var importMode: IIDXImportMode
    var source: IIDXScoreSource
    let loadingState: WebImporterLoadingState

    var hasStartedExtraction: Bool = false
    var hasResolved: Bool = false
    var watchdog: Task<Void, Never>?
    var pendingScoreCSV: String?

    init(
        delegate: UpdateScoreDataDelegate,
        importMode: IIDXImportMode = .single,
        source: IIDXScoreSource,
        loadingState: WebImporterLoadingState
    ) {
        self.delegate = delegate
        self.importMode = importMode
        self.source = source
        self.loadingState = loadingState
        super.init()
    }

    func webView(_: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
        let loadingState = self.loadingState
        Task { @MainActor in loadingState.phase = .connecting }
    }

    func webView(_: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        #if DEBUG
        debugPrint("[IIDXWebImporter] navigate ->", navigationAction.request.url?.absoluteString ?? "nil")
        #endif
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish _: WKNavigation!) {
        guard let webViewURL = webView.url else { return }
        let urlString = webViewURL.absoluteString
        #if DEBUG
        debugPrint("[IIDXWebImporter] didFinish ->", urlString)
        #endif
        webView.evaluateJavaScript(importerCleanupJS) { _, _ in
            if urlString.starts(with: self.source.downloadPageURL().absoluteString) {
                webView.layer.opacity = 0.0
                webView.isUserInteractionEnabled = false
                if !self.hasStartedExtraction {
                    self.hasStartedExtraction = true
                    self.startExtractionWatchdog()
                }
                if urlString.contains("style=") {
                    self.handleStyledPageLoaded(webView, urlString: urlString)
                } else {
                    self.loadStyledPage(webView, style: self.source.style(for: self.importMode))
                }
            } else if urlString.starts(with: self.source.errorPageURL().absoluteString) {
                webView.layer.opacity = 0.0
                self.handleAction(
                    IIDXWebImportLogic.towerFailureAction(
                        reason: Self.failureReason(forErrorPageURL: urlString),
                        pendingScoreCSV: self.pendingScoreCSV
                    )
                )
            } else {
                webView.layer.opacity = 1.0
            }
        }
    }

    func loadStyledPage(_ webView: WKWebView, style: String) {
        webView.load(URLRequest(url: source.downloadPageURL(style: style)))
    }

    func handleStyledPageLoaded(_ webView: WKWebView, urlString: String) {
        let isTowerStyle = urlString.contains("style=tower")
        webView.callAsyncJavaScript(
            scoreDataReadBody,
            arguments: [:],
            in: nil,
            in: .page
        ) { result in
            let value = (try? result.get()) as? String
            self.handleAction(
                IIDXWebImportLogic.extractionAction(
                    value: value,
                    isTowerStyle: isTowerStyle,
                    pendingScoreCSV: self.pendingScoreCSV,
                    supportsTower: self.source.supportsTower
                ),
                in: webView
            )
        }
    }

    func handleAction(_ action: IIDXWebImportLogic.ExtractionAction, in webView: WKWebView? = nil) {
        switch action {
        case .loadTower(let scoreCSV):
            guard let webView else {
                resolveFailure(with: .serverError)
                return
            }
            self.pendingScoreCSV = scoreCSV
            self.startExtractionWatchdog()
            self.loadStyledPage(webView, style: "tower")
        case .complete(let scoreCSV, let towerCSV, let towerFailed):
            self.resolveSuccess(with: scoreCSV, towerCSV: towerCSV, towerFetchFailed: towerFailed)
        case .fail(let reason):
            self.resolveFailure(with: reason)
        }
    }

    func webView(_: WKWebView, didFail _: WKNavigation!, withError error: Error) {
        handleNavigationFailure(error)
    }

    func webView(_: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError error: Error) {
        handleNavigationFailure(error)
    }

    func handleNavigationFailure(_ error: Error) {
        let nsError = error as NSError
        #if DEBUG
        debugPrint("[IIDXWebImporter] navFail ->", nsError.domain, nsError.code, nsError.localizedDescription)
        #endif
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        if nsError.domain == "WebKitErrorDomain" && nsError.code == 102 { return }
        handleAction(
            IIDXWebImportLogic.towerFailureAction(
                reason: .serverError,
                pendingScoreCSV: pendingScoreCSV
            )
        )
    }

    func webView(_ webView: WKWebView, didCommit _: WKNavigation!) {
        let loadingState = self.loadingState
        Task { @MainActor in loadingState.phase = .loading }
        let webViewCookieStore = webView.configuration.websiteDataStore.httpCookieStore
        let nativeCookieStorage = HTTPCookieStorage.shared
        webViewCookieStore.getAllCookies { cookies in
            for cookie in cookies {
                nativeCookieStorage.setCookie(cookie)
            }
        }
    }

    func resolveSuccess(with csvString: String, towerCSV: String? = nil, towerFetchFailed: Bool = false) {
        guard !hasResolved else { return }
        hasResolved = true
        watchdog?.cancel()
        Task {
            await self.delegate.importScoreData(
                using: csvString,
                towerData: towerCSV,
                towerFetchFailed: towerFetchFailed
            )
        }
    }

    func resolveFailure(with reason: ImportFailedReason) {
        guard !hasResolved else { return }
        hasResolved = true
        watchdog?.cancel()
        Task { await MainActor.run { self.delegate.stopProcessing(with: reason) } }
    }

    func startExtractionWatchdog() {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            try? await Task.sleep(for: .seconds(25))
            if Task.isCancelled { return }
            await MainActor.run {
                guard let self else { return }
                self.handleAction(
                    IIDXWebImportLogic.towerFailureAction(
                        reason: .serverError,
                        pendingScoreCSV: self.pendingScoreCSV
                    )
                )
            }
        }
    }

    static func failureReason(forSentinel sentinel: String) -> ImportFailedReason {
        IIDXWebImportLogic.failureReason(forSentinel: sentinel)
    }

    static func failureReason(forErrorPageURL urlString: String) -> ImportFailedReason {
        IIDXWebImportLogic.failureReason(forErrorPageURL: urlString)
    }
}

protocol UpdateScoreDataDelegate: Sendable {
    func importScoreData(using newScoreData: String, towerData: String?, towerFetchFailed: Bool) async
    func stopProcessing(with reason: ImportFailedReason)
}

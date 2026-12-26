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
    var onScoresSavedBeforeLeave: @MainActor () -> Void = {}

    @State private var loadingState = WebImporterLoadingState()

    init(
        importToDate: Binding<Date> = .constant(Date()),
        importMode: IIDXImportMode,
        isAutoImportFailed: Binding<Bool>,
        didImportSucceed: Binding<Bool>,
        didWebImportSucceed: Binding<Bool> = .constant(false),
        didTowerImportFail: Binding<Bool> = .constant(false),
        autoImportFailedReason: Binding<ImportFailedReason?>,
        onScoresSavedBeforeLeave: @escaping @MainActor () -> Void = {}
    ) {
        self._importToDate = importToDate
        self._importMode = State(initialValue: importMode)
        self._isAutoImportFailed = isAutoImportFailed
        self._didImportSucceed = didImportSucceed
        self._didWebImportSucceed = didWebImportSucceed
        self._didTowerImportFail = didTowerImportFail
        self._autoImportFailedReason = autoImportFailedReason
        self.onScoresSavedBeforeLeave = onScoresSavedBeforeLeave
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
            onScoresSavedBeforeLeave: onScoresSavedBeforeLeave,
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
    let onScoresSavedBeforeLeave: @MainActor () -> Void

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
        let actor = IIDXImporter()
        let date = importToDate
        let mode = importMode
        let version = iidxVersion
        let session = IIDXWebImportLogic.Session(
            supportsTower: scoreSource.supportsTower,
            importMain: { csv in
                try await actor.importCSV(
                    csv: csv,
                    to: date,
                    for: mode,
                    from: version,
                    isLampEligible: true
                )
            },
            importTower: { towerCSV in
                try await actor.importCSV(
                    csv: towerCSV,
                    to: date,
                    for: .tower,
                    from: version
                )
            },
            onSavedScoresAfterLeave: onScoresSavedBeforeLeave
        )
        return Coordinator(
            delegate: self,
            importMode: importMode,
            source: scoreSource,
            loadingState: loadingState,
            session: session
        )
    }

    func updateUIView(_: WKWebView, context _: Context) {
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: CoordinatorForImporter) {
        uiView.navigationDelegate = nil
        uiView.stopLoading()
        coordinator.handleDisappear()
    }

    func completeImport(with outcome: IIDXWebImportLogic.ImportOutcome) {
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

    func handleLeftWithSavedScores() {
        progressReporter.hide()
        onScoresSavedBeforeLeave()
    }

    func stopProcessing(with reason: ImportFailedReason) {
        dismiss()
        progressReporter.hide()
        autoImportFailedReason = reason
        isAutoImportFailed = true
    }
}

@MainActor
class CoordinatorForImporter: NSObject, WKNavigationDelegate {
    var delegate: UpdateScoreDataDelegate
    var importMode: IIDXImportMode
    var source: IIDXScoreSource
    let loadingState: WebImporterLoadingState
    let session: IIDXWebImportLogic.Session

    var hasStartedExtraction: Bool = false
    var watchdog: Task<Void, Never>?

    init(
        delegate: UpdateScoreDataDelegate,
        importMode: IIDXImportMode = .single,
        source: IIDXScoreSource,
        loadingState: WebImporterLoadingState,
        session: IIDXWebImportLogic.Session
    ) {
        self.delegate = delegate
        self.importMode = importMode
        self.source = source
        self.loadingState = loadingState
        self.session = session
        super.init()
    }

    func webView(_: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
        loadingState.phase = .connecting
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
                self.applyStep(
                    self.session.handleFailure(reason: Self.failureReason(forErrorPageURL: urlString)),
                    in: nil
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
            self.watchdog?.cancel()
            Task { @MainActor in
                let step = await self.session.handleExtracted(value: value, isTowerStyle: isTowerStyle)
                self.applyStep(step, in: webView)
            }
        }
    }

    func applyStep(_ step: IIDXWebImportLogic.Session.StepResult, in webView: WKWebView?) {
        switch step {
        case .loadTower:
            guard let webView else {
                applyStep(session.handleFailure(reason: .serverError), in: nil)
                return
            }
            startExtractionWatchdog()
            loadStyledPage(webView, style: "tower")
        case .finished(let outcome):
            watchdog?.cancel()
            delegate.completeImport(with: outcome)
        case .ignored:
            break
        }
    }

    func handleDisappear() {
        watchdog?.cancel()
        if session.leave() {
            delegate.handleLeftWithSavedScores()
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
        applyStep(session.handleFailure(reason: .serverError), in: nil)
    }

    func webView(_ webView: WKWebView, didCommit _: WKNavigation!) {
        loadingState.phase = .loading
        let webViewCookieStore = webView.configuration.websiteDataStore.httpCookieStore
        let nativeCookieStorage = HTTPCookieStorage.shared
        webViewCookieStore.getAllCookies { cookies in
            for cookie in cookies {
                nativeCookieStorage.setCookie(cookie)
            }
        }
    }

    func startExtractionWatchdog() {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            try? await Task.sleep(for: .seconds(25))
            if Task.isCancelled { return }
            guard let self else { return }
            self.applyStep(self.session.handleFailure(reason: .serverError), in: nil)
        }
    }

    static func failureReason(forSentinel sentinel: String) -> ImportFailedReason {
        IIDXWebImportLogic.failureReason(forSentinel: sentinel)
    }

    static func failureReason(forErrorPageURL urlString: String) -> ImportFailedReason {
        IIDXWebImportLogic.failureReason(forErrorPageURL: urlString)
    }
}

@MainActor
protocol UpdateScoreDataDelegate {
    func completeImport(with outcome: IIDXWebImportLogic.ImportOutcome)
    func handleLeftWithSavedScores()
    func stopProcessing(with reason: ImportFailedReason)
}

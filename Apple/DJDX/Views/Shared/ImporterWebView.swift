import WebKit

let importerCleanupJS = """
\(globalJSFunctions)

\(globalCleanup)

\(loginPageCleanup)
"""

@MainActor
func makeImporterWebView() -> WKWebView {
    let contentController = WKUserContentController()
    contentController.addUserScript(
        WKUserScript(source: loginPageDarkModeUserScript,
                     injectionTime: .atDocumentStart,
                     forMainFrameOnly: false)
    )
    contentController.addUserScript(
        WKUserScript(source: otpAutofillUserScript,
                     injectionTime: .atDocumentStart,
                     forMainFrameOnly: false)
    )
    let configuration = WKWebViewConfiguration()
    configuration.userContentController = contentController
    return WKWebView(frame: .zero, configuration: configuration)
}

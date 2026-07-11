import Foundation
import SwiftUI
import WebKit

struct ReaderProgressMessage: Decodable, Hashable {
    var scrollY: Double
    var documentHeight: Double
    var viewportHeight: Double
    var totalProgression: Double
    var spineIndex: Int?
    var href: String?
    var chapterTitle: String?
    var chapterProgression: Double?
}

struct ReaderSpeedAdjustmentMessage: Decodable, Hashable {
    var delta: Double
}

struct ReaderScrollStateMessage: Decodable, Hashable {
    var running: Bool
    var reason: String?
}

struct ReaderNavigationRequest: Hashable {
    var id: UUID
    var href: String?
    var chapterProgression: Double?
    var fallbackProgress: Double?
    var scrollY: Double?
    var documentHeight: Double?
    var highlightId: UUID?

    init(
        id: UUID,
        href: String?,
        chapterProgression: Double? = nil,
        fallbackProgress: Double? = nil,
        scrollY: Double? = nil,
        documentHeight: Double? = nil,
        highlightId: UUID? = nil
    ) {
        self.id = id
        self.href = href
        self.chapterProgression = chapterProgression
        self.fallbackProgress = fallbackProgress
        self.scrollY = scrollY
        self.documentHeight = documentHeight
        self.highlightId = highlightId
    }
}

struct ReaderWebView: UIViewRepresentable {
    let html: String
    let expectedBridgeToken: String
    let expectedBookId: UUID
    let bookResourceRootURL: URL?
    let initialProgress: Double
    let navigationRequest: ReaderNavigationRequest?
    let highlights: [ReaderHighlightPayload]
    let progressRequestID: UUID?
    @Binding var speed: Double
    @Binding var isScrolling: Bool
    var onProgress: (ReaderProgressMessage) -> Void
    var onSelection: (ReaderSelectionPayload) -> Void
    var onReady: () -> Void
    var onTap: () -> Void
    var onSpeedAdjustment: (Double) -> Void
    var onScrollStateChanged: (ReaderScrollStateMessage) -> Void
    var onNavigationApplied: (UUID) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            expectedBridgeToken: expectedBridgeToken,
            currentHTML: html,
            currentInitialProgress: initialProgress,
            currentNavigationRequest: navigationRequest,
            currentHighlights: highlights,
            currentProgressRequestID: progressRequestID,
            currentSpeed: speed,
            currentIsScrolling: isScrolling,
            onProgress: onProgress,
            onSelection: onSelection,
            onReady: onReady,
            onTap: onTap,
            onSpeedAdjustment: onSpeedAdjustment,
            onScrollStateChanged: onScrollStateChanged,
            onNavigationApplied: onNavigationApplied
        )
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = false
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.setURLSchemeHandler(
            ReaderResourceSchemeHandler(expectedBookId: expectedBookId, bookResourceRootURL: bookResourceRootURL),
            forURLScheme: "readerflow"
        )
        configuration.userContentController.add(context.coordinator, name: "readerFlow")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.loadHTMLString(html, baseURL: nil)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.onProgress = onProgress
        context.coordinator.onSelection = onSelection
        context.coordinator.onReady = onReady
        context.coordinator.onTap = onTap
        context.coordinator.onSpeedAdjustment = onSpeedAdjustment
        context.coordinator.onScrollStateChanged = onScrollStateChanged
        context.coordinator.onNavigationApplied = onNavigationApplied
        context.coordinator.currentInitialProgress = initialProgress
        context.coordinator.currentNavigationRequest = navigationRequest
        context.coordinator.currentHighlights = highlights
        context.coordinator.currentProgressRequestID = progressRequestID
        context.coordinator.currentSpeed = speed
        context.coordinator.currentIsScrolling = isScrolling
        if context.coordinator.currentHTML != html {
            context.coordinator.currentHTML = html
            context.coordinator.isDocumentReady = false
            context.coordinator.hasAppliedInitialProgress = false
            context.coordinator.appliedHighlightsSignature = nil
            context.coordinator.pendingHighlightsSignature = nil
            context.coordinator.appliedNavigationRequestID = nil
            context.coordinator.pendingNavigationRequestID = nil
            context.coordinator.appliedProgressRequestID = nil
            context.coordinator.pendingProgressRequestID = nil
            webView.loadHTMLString(html, baseURL: nil)
            return
        }

        if context.coordinator.isDocumentReady {
            context.coordinator.applyReaderState(to: webView)
            context.coordinator.applyHighlightsIfNeeded(to: webView)
            context.coordinator.applyNavigationIfNeeded(to: webView)
            context.coordinator.applyProgressRequestIfNeeded(to: webView)
        }
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.reportProgressBeforeDismantle(from: webView)
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "readerFlow")
        webView.navigationDelegate = nil
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        let expectedBridgeToken: String
        var currentHTML: String
        var currentInitialProgress: Double
        var currentNavigationRequest: ReaderNavigationRequest?
        var currentHighlights: [ReaderHighlightPayload]
        var currentProgressRequestID: UUID?
        var appliedNavigationRequestID: UUID?
        var pendingNavigationRequestID: UUID?
        var appliedHighlightsSignature: String?
        var pendingHighlightsSignature: String?
        var appliedProgressRequestID: UUID?
        var pendingProgressRequestID: UUID?
        var currentSpeed: Double
        var currentIsScrolling: Bool
        var isDocumentReady = false
        var hasAppliedInitialProgress = false
        var onProgress: (ReaderProgressMessage) -> Void
        var onSelection: (ReaderSelectionPayload) -> Void
        var onReady: () -> Void
        var onTap: () -> Void
        var onSpeedAdjustment: (Double) -> Void
        var onScrollStateChanged: (ReaderScrollStateMessage) -> Void
        var onNavigationApplied: (UUID) -> Void

        init(
            expectedBridgeToken: String,
            currentHTML: String,
            currentInitialProgress: Double,
            currentNavigationRequest: ReaderNavigationRequest?,
            currentHighlights: [ReaderHighlightPayload],
            currentProgressRequestID: UUID?,
            currentSpeed: Double,
            currentIsScrolling: Bool,
            onProgress: @escaping (ReaderProgressMessage) -> Void,
            onSelection: @escaping (ReaderSelectionPayload) -> Void,
            onReady: @escaping () -> Void,
            onTap: @escaping () -> Void,
            onSpeedAdjustment: @escaping (Double) -> Void,
            onScrollStateChanged: @escaping (ReaderScrollStateMessage) -> Void,
            onNavigationApplied: @escaping (UUID) -> Void
        ) {
            self.expectedBridgeToken = expectedBridgeToken
            self.currentHTML = currentHTML
            self.currentInitialProgress = currentInitialProgress
            self.currentNavigationRequest = currentNavigationRequest
            self.currentHighlights = currentHighlights
            self.currentProgressRequestID = currentProgressRequestID
            self.currentSpeed = currentSpeed
            self.currentIsScrolling = currentIsScrolling
            self.onProgress = onProgress
            self.onSelection = onSelection
            self.onReady = onReady
            self.onTap = onTap
            self.onSpeedAdjustment = onSpeedAdjustment
            self.onScrollStateChanged = onScrollStateChanged
            self.onNavigationApplied = onNavigationApplied
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "readerFlow",
                  let body = message.body as? [String: Any],
                  let type = body["type"] as? String,
                  let token = body["token"] as? String,
                  token == expectedBridgeToken
            else {
                return
            }

            switch type {
            case "readerReady":
                onReady()
            case "progressChanged":
                decode(ReaderProgressMessage.self, from: body["payload"]).map(onProgress)
            case "selectionSaved":
                decode(ReaderSelectionPayload.self, from: body["payload"]).map(onSelection)
            case "readerTapped":
                onTap()
            case "speedAdjustment":
                decode(ReaderSpeedAdjustmentMessage.self, from: body["payload"]).map { onSpeedAdjustment($0.delta) }
            case "scrollStateChanged":
                decode(ReaderScrollStateMessage.self, from: body["payload"]).map(onScrollStateChanged)
            default:
                break
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else {
                return .cancel
            }

            if url.scheme == "about" || url.scheme == "readerflow" {
                return .allow
            }
            return .cancel
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isDocumentReady = true
            applyReaderState(to: webView)
            applyHighlightsIfNeeded(to: webView)
            applyNavigationIfNeeded(to: webView)
            applyProgressRequestIfNeeded(to: webView)
        }

        func applyNavigationIfNeeded(to webView: WKWebView) {
            guard let request = currentNavigationRequest,
                  request.id != appliedNavigationRequestID,
                  request.id != pendingNavigationRequestID
            else {
                return
            }
            pendingNavigationRequestID = request.id
            let hrefLiteral = javaScriptStringLiteral(request.href ?? "")
            let chapterProgression = boundedJavaScriptNumberLiteral(request.chapterProgression)
            let fallbackProgress = boundedJavaScriptNumberLiteral(request.fallbackProgress)
            let scrollY = nonNegativeJavaScriptNumberLiteral(request.scrollY)
            let documentHeight = nonNegativeJavaScriptNumberLiteral(request.documentHeight)
            let highlightID = javaScriptStringLiteral(request.highlightId?.uuidString ?? "")
            webView.evaluateJavaScript(
                """
                if (window.ReaderFlow) {
                  window.ReaderFlow.scrollToLocator(\(hrefLiteral), \(chapterProgression), \(fallbackProgress), \(scrollY), \(documentHeight));
                  window.ReaderFlow.pulseHighlight(\(highlightID));
                }
                """
            ) { [weak self] _, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if self.pendingNavigationRequestID == request.id {
                        self.pendingNavigationRequestID = nil
                    }
                    guard error == nil else { return }
                    self.appliedNavigationRequestID = request.id
                    self.onNavigationApplied(request.id)
                }
            }
        }

        func applyHighlightsIfNeeded(to webView: WKWebView) {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            guard let data = try? encoder.encode(currentHighlights),
                  let json = String(data: data, encoding: .utf8)
            else {
                return
            }
            let signature = data.base64EncodedString()
            guard signature != appliedHighlightsSignature,
                  signature != pendingHighlightsSignature
            else {
                return
            }
            pendingHighlightsSignature = signature
            webView.evaluateJavaScript("window.ReaderFlow && window.ReaderFlow.applyHighlights(\(json));") { [weak self] _, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if self.pendingHighlightsSignature == signature {
                        self.pendingHighlightsSignature = nil
                    }
                    if error == nil {
                        self.appliedHighlightsSignature = signature
                    }
                }
            }
        }

        func applyProgressRequestIfNeeded(to webView: WKWebView) {
            guard let requestID = currentProgressRequestID,
                  requestID != appliedProgressRequestID,
                  requestID != pendingProgressRequestID
            else {
                return
            }
            pendingProgressRequestID = requestID
            webView.evaluateJavaScript("window.ReaderFlow && window.ReaderFlow.reportProgress();") { [weak self] _, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if self.pendingProgressRequestID == requestID {
                        self.pendingProgressRequestID = nil
                    }
                    if error == nil {
                        self.appliedProgressRequestID = requestID
                    }
                }
            }
        }

        func reportProgressBeforeDismantle(from webView: WKWebView) {
            webView.evaluateJavaScript("window.ReaderFlow && window.ReaderFlow.reportProgress();") { [onProgress] result, _ in
                if let payload = result as? [String: Any] {
                    self.decode(ReaderProgressMessage.self, from: payload).map(onProgress)
                }
            }
        }

        func applyReaderState(to webView: WKWebView) {
            let initialProgressCommand: String
            if hasAppliedInitialProgress {
                initialProgressCommand = ""
            } else {
                hasAppliedInitialProgress = true
                initialProgressCommand = "window.ReaderFlow && window.ReaderFlow.scrollToProgress(\(boundedProgress(currentInitialProgress)));"
            }

            let command = """
            \(initialProgressCommand)
            window.ReaderFlow && window.ReaderFlow.setSpeed(\(boundedSpeed(currentSpeed)));
            window.ReaderFlow && window.ReaderFlow.\(currentIsScrolling ? "start" : "pause")();
            """
            webView.evaluateJavaScript(command)
        }

        private func boundedProgress(_ value: Double) -> Double {
            guard value.isFinite else { return 0 }
            return min(1, max(0, value))
        }

        private func boundedSpeed(_ value: Double) -> Double {
            guard value.isFinite else { return 25 }
            return min(120, max(5, value))
        }

        private func javaScriptStringLiteral(_ value: String) -> String {
            guard let data = try? JSONEncoder().encode(value),
                  let encoded = String(data: data, encoding: .utf8)
            else {
                return "\"\""
            }
            return encoded
        }

        private func boundedJavaScriptNumberLiteral(_ value: Double?) -> String {
            guard let value, value.isFinite else {
                return "null"
            }
            return String(min(1, max(0, value)))
        }

        private func nonNegativeJavaScriptNumberLiteral(_ value: Double?) -> String {
            guard let value,
                  value.isFinite
            else {
                return "null"
            }
            return String(max(0, value))
        }

        private func decode<T: Decodable>(_ type: T.Type, from object: Any?) -> T? {
            guard let object else { return nil }
            guard JSONSerialization.isValidJSONObject(object),
                  let data = try? JSONSerialization.data(withJSONObject: object)
            else {
                return nil
            }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try? decoder.decode(T.self, from: data)
        }
    }
}

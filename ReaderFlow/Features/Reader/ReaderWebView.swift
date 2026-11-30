import Foundation
import SwiftUI
import WebKit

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
}

import Foundation

struct ContinuousDocumentBuilder {
    private let sanitizer: EPUBContentSanitizer
    private let resolver: EPUBResourceResolver

    init(sanitizer: EPUBContentSanitizer, resolver: EPUBResourceResolver) {
        self.sanitizer = sanitizer
        self.resolver = resolver
    }

    func buildDocument(
        title: String,
        chapters: [ContinuousDocumentChapter],
        settings: ReaderSettingsEntity,
        bridgeToken: String,
        bookId: UUID? = nil,
        bookFingerprint: String = "",
        languageCode: String? = nil
    ) -> String {
        buildDocument(
            title: title,
            chapters: chapters,
            settings: ReaderDocumentSettings(settings),
            bridgeToken: bridgeToken,
            bookId: bookId,
            bookFingerprint: bookFingerprint,
            languageCode: languageCode
        )
    }

    func buildDocument(
        title: String,
        chapters: [ContinuousDocumentChapter],
        settings: ReaderDocumentSettings,
        bridgeToken: String,
        bookId: UUID? = nil,
        bookFingerprint: String = "",
        languageCode: String? = nil
    ) -> String {
        let scriptNonce = bridgeToken.replacingOccurrences(of: "-", with: "")
        let chapterHTML = chapters.enumerated()
            .map { index, chapter in
                sectionHTML(index: index, chapter: chapter)
            }
            .joined(separator: "\n")

        return """
        <!doctype html>
        <html lang="\(ReaderHTMLLanguage.attributeValue(for: languageCode))" dir="auto">
        <head>
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src readerflow: data:; media-src readerflow:; font-src readerflow:; style-src 'unsafe-inline' readerflow:; script-src 'nonce-\(scriptNonce)'">
          <style>
            \(ReaderWebAssets.css)
            \(settings.cssCustomProperties)
          </style>
          <title>\(title.htmlEscaped)</title>
        </head>
        <body data-readerflow-bridge-token="\(bridgeToken.htmlEscaped)" data-readerflow-book-id="\(bookId?.uuidString ?? "00000000-0000-0000-0000-000000000000")" data-readerflow-book-fingerprint="\(bookFingerprint.htmlEscaped)">
          <main id="book">
            \(chapterHTML)
          </main>
          <script nonce="\(scriptNonce)">
            \(ReaderWebAssets.javascript)
          </script>
        </body>
        </html>
        """
    }

    private func sectionHTML(index: Int, chapter: ContinuousDocumentChapter) -> String {
        let sanitizedBody = sanitizer.sanitizeHTML(chapter.bodyHTML)
        let title = chapter.title.htmlEscaped
        let href = chapter.href.htmlEscaped
        let normalizedHref = (resolver.normalizedResourcePath(chapter.href) ?? chapter.href).htmlEscaped
        return """
        <section id="rf-spine-\(index)" class="rf-chapter" dir="auto" data-spine-index="\(index)" data-href="\(href)" data-normalized-href="\(normalizedHref)" data-title="\(title)">
          \(sanitizedBody)
        </section>
        """
    }
}

struct ContinuousDocumentChapter: Hashable {
    var href: String
    var title: String
    var bodyHTML: String
}

struct ReaderDocumentSettings: Hashable, Sendable {
    var textSize: Double
    var lineHeight: Double
    var marginScale: Double
    var theme: ReaderTheme
    var fontFamily: ReaderFontFamily

    init(
        textSize: Double = 18,
        lineHeight: Double = 1.55,
        marginScale: Double = 1,
        theme: ReaderTheme = .system,
        fontFamily: ReaderFontFamily = .systemSerif
    ) {
        self.textSize = textSize
        self.lineHeight = lineHeight
        self.marginScale = marginScale
        self.theme = theme
        self.fontFamily = fontFamily
    }

    init(_ settings: ReaderSettingsEntity) {
        textSize = settings.textSize
        lineHeight = settings.lineHeight
        marginScale = settings.marginScale
        theme = ReaderTheme(rawValue: settings.theme) ?? .system
        fontFamily = ReaderFontFamily(rawValue: settings.fontFamily) ?? .systemSerif
    }

    var cssCustomProperties: String {
        switch theme {
        case .system:
            """
            :root {
              \(baseCSSVariables(colors: .light))
            }
            @media (prefers-color-scheme: dark) {
              :root {
                \(baseCSSVariables(colors: .dark))
              }
            }
            """
        case .paper:
            """
            :root {
              \(baseCSSVariables(colors: .light))
            }
            """
        case .sepia:
            fixedThemeCSS(.sepia)
        case .dusk:
            fixedThemeCSS(.dusk)
        case .forest:
            fixedThemeCSS(.forest)
        case .dark:
            fixedThemeCSS(.dark)
        case .oled:
            fixedThemeCSS(.oled)
        }
    }

    private func fixedThemeCSS(_ colors: ReaderDocumentColors) -> String {
        """
        :root {
          \(baseCSSVariables(colors: colors))
        }
        """
    }

    private func baseCSSVariables(colors: ReaderDocumentColors) -> String {
        """
        --rf-bg: \(colors.background);
        --rf-text: \(colors.text);
        --rf-muted-text: \(colors.mutedText);
        --rf-selection: \(colors.selection);
        --rf-font-family: \(fontFamily.cssFontStack);
        --rf-text-size: \(clamped(textSize, min: 14, max: 34))px;
        --rf-line-height: \(clamped(lineHeight, min: 1.15, max: 2.2));
        --rf-horizontal-padding: \(Int((22 * clamped(marginScale, min: 0.75, max: 1.6)).rounded()))px;
        """
    }

    private func clamped(_ value: Double, min minValue: Double, max maxValue: Double) -> Double {
        min(max(value, minValue), maxValue)
    }
}

private struct ReaderDocumentColors: Hashable {
    var background: String
    var text: String
    var mutedText: String
    var selection: String

    static let light = ReaderDocumentColors(
        background: "#fbfaf7",
        text: "#171717",
        mutedText: "#5f5a52",
        selection: "rgba(255, 214, 94, 0.58)"
    )

    static let dark = ReaderDocumentColors(
        background: "#121212",
        text: "#f1eee8",
        mutedText: "#b8b1a7",
        selection: "rgba(255, 202, 80, 0.42)"
    )

    static let sepia = ReaderDocumentColors(
        background: "#f4ecd8",
        text: "#352f25",
        mutedText: "#716451",
        selection: "rgba(214, 161, 63, 0.42)"
    )

    static let dusk = ReaderDocumentColors(
        background: "#eae7f2",
        text: "#292534",
        mutedText: "#655f72",
        selection: "rgba(151, 123, 204, 0.34)"
    )

    static let forest = ReaderDocumentColors(
        background: "#17231d",
        text: "#e8e3d5",
        mutedText: "#afa998",
        selection: "rgba(196, 164, 82, 0.42)"
    )

    static let oled = ReaderDocumentColors(
        background: "#000000",
        text: "#f4f1ea",
        mutedText: "#aaa69d",
        selection: "rgba(255, 203, 71, 0.46)"
    )
}

private extension ReaderFontFamily {
    var cssFontStack: String {
        switch self {
        case .systemSerif:
            "ui-serif, Georgia, \"Times New Roman\", serif"
        case .systemSans:
            "-apple-system, BlinkMacSystemFont, \"SF Pro Text\", \"Helvetica Neue\", sans-serif"
        case .atkinsonHyperlegible:
            "\"ReaderFlow Atkinson Hyperlegible\", -apple-system, BlinkMacSystemFont, \"SF Pro Text\", sans-serif"
        case .literata:
            "\"ReaderFlow Literata\", ui-serif, Georgia, \"Times New Roman\", serif"
        case .sourceSerif4:
            "\"ReaderFlow Source Serif 4\", ui-serif, Georgia, \"Times New Roman\", serif"
        case .georgia:
            "Georgia, \"Times New Roman\", ui-serif, serif"
        case .palatino:
            "Palatino, \"Palatino Linotype\", Georgia, ui-serif, serif"
        case .avenirNext:
            "\"Avenir Next\", Avenir, -apple-system, BlinkMacSystemFont, sans-serif"
        case .monospaced:
            "ui-monospace, \"SF Mono\", Menlo, Consolas, monospace"
        }
    }
}

extension String {
    var htmlEscaped: String {
        replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
}

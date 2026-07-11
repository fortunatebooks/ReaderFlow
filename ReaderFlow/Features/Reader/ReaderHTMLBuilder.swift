import Foundation

enum ReaderHTMLBuilder {
    static func placeholderHTML(book: BookEntity, settings: ReaderSettingsEntity, bridgeToken: String) -> String {
        let escapedTitle = book.title.htmlEscaped
        let documentSettings = ReaderDocumentSettings(settings)
        let escapedBridgeToken = bridgeToken.htmlEscaped
        let scriptNonce = bridgeToken.replacingOccurrences(of: "-", with: "")
        return """
        <!doctype html>
        <html lang="\(ReaderHTMLLanguage.attributeValue(for: book.languageCode))" dir="auto">
        <head>
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src readerflow: data:; media-src readerflow:; font-src readerflow:; style-src 'unsafe-inline' readerflow:; script-src 'nonce-\(scriptNonce)'">
          <style>
            \(ReaderWebAssets.css)
            \(documentSettings.cssCustomProperties)
          </style>
        </head>
        <body data-readerflow-bridge-token="\(escapedBridgeToken)" data-readerflow-book-id="\(book.id.uuidString)" data-readerflow-book-fingerprint="\(book.contentFingerprint.htmlEscaped)">
          <main id="book">
            <section id="rf-spine-0" class="rf-chapter" dir="auto" data-spine-index="0" data-href="placeholder.xhtml" data-normalized-href="placeholder.xhtml" data-title="Imported Book">
              <h1>\(escapedTitle)</h1>
              <p>Preparing the reading view…</p>
            </section>
          </main>
          <script nonce="\(scriptNonce)">
            \(ReaderWebAssets.javascript)
          </script>
        </body>
        </html>
        """
    }
}

enum ReaderWebAssets {
    static let css = loadResource(named: "reader", extension: "css")
    static let javascript = loadResource(named: "reader", extension: "js")

    private static func loadResource(named name: String, extension fileExtension: String) -> String {
        guard let url = Bundle.main.url(
            forResource: name,
            withExtension: fileExtension,
            subdirectory: "ReaderWeb"
        ), let content = try? String(contentsOf: url, encoding: .utf8)
        else {
            assertionFailure("Missing bundled ReaderWeb/\(name).\(fileExtension)")
            return ""
        }
        return content
    }
}

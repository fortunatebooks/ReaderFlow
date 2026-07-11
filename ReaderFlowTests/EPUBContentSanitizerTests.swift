@testable import ReaderFlow
import Testing

struct EPUBContentSanitizerTests {
    @Test func removesScriptTagsAndInlineHandlers() {
        let html = #"<body onload="steal()"><script>alert(1)</script><p onclick="tap()">Text</p></body>"#

        let sanitized = EPUBContentSanitizer().sanitizeHTML(html)

        #expect(!sanitized.localizedCaseInsensitiveContains("<script"))
        #expect(!sanitized.localizedCaseInsensitiveContains("onload"))
        #expect(!sanitized.localizedCaseInsensitiveContains("onclick"))
        #expect(sanitized.contains("Text"))
    }

    @Test func removesDangerousURLsAndRemoteLoads() {
        let html = #"<a href="javascript:alert(1)">Bad</a><img src="https://example.com/a.png"><style>p{background:url("http://example.com/a.png")}</style>"#

        let sanitized = EPUBContentSanitizer().sanitizeHTML(html)

        #expect(!sanitized.localizedCaseInsensitiveContains("javascript:"))
        #expect(!sanitized.localizedCaseInsensitiveContains("https://example.com"))
        #expect(!sanitized.localizedCaseInsensitiveContains("http://example.com"))
    }

    @Test func removesUnquotedHandlersObfuscatedSchemesAndEmbeddedDocuments() {
        let html = #"<img src=x onerror=steal()><a href=" java&#x0A;script:alert(1) ">Bad</a><iframe srcdoc="<script>steal()</script>"/><form action="https://evil.example"><button formaction="https://evil.example">Send</button></form>"#

        let sanitized = EPUBContentSanitizer().sanitizeHTML(html)

        #expect(!sanitized.localizedCaseInsensitiveContains("onerror"))
        #expect(!sanitized.localizedCaseInsensitiveContains("javascript:"))
        #expect(!sanitized.localizedCaseInsensitiveContains("srcdoc"))
        #expect(!sanitized.localizedCaseInsensitiveContains("iframe"))
        #expect(!sanitized.localizedCaseInsensitiveContains("formaction"))
        #expect(!sanitized.localizedCaseInsensitiveContains("evil.example"))
    }
}

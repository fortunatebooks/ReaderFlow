import Foundation
import Testing

struct AppManifestTests {
    @Test func appSupportsBothPhoneAndTablet() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let deviceFamilies = try #require(info["UIDeviceFamily"] as? [Int])

        #expect(Set(deviceFamilies) == Set([1, 2]))
        #expect((info["UISupportedInterfaceOrientations"] as? [String])?.contains("UIInterfaceOrientationLandscapeLeft") == true)
    }

    @Test func appDeclaresEverySupportedImportFormat() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let documentTypes = try #require(info["CFBundleDocumentTypes"] as? [[String: Any]])
        let identifiers = Set(documentTypes.flatMap { documentType in
            documentType["LSItemContentTypes"] as? [String] ?? []
        })

        #expect(identifiers.isSuperset(of: [
            "org.idpf.epub-container",
            "org.openxmlformats.wordprocessingml.document",
            "public.plain-text",
            "net.daringfireball.markdown",
            "public.html",
        ]))
    }

    @Test func releaseComplianceKeysAndPrivacyManifestAreBundled() throws {
        let info = try #require(Bundle.main.infoDictionary)
        #expect(info["ITSAppUsesNonExemptEncryption"] as? Bool == false)
        #expect(info["UIApplicationSupportsIndirectInputEvents"] as? Bool == true)
        let launchScreen = try #require(info["UILaunchScreen"] as? [String: Any])
        #expect(launchScreen["UIColorName"] as? String == "LaunchBackground")
        let privacyURL = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let privacyData = try Data(contentsOf: privacyURL)
        let privacy = try #require(PropertyListSerialization.propertyList(from: privacyData, format: nil) as? [String: Any])
        #expect(privacy["NSPrivacyTracking"] as? Bool == false)
        #expect((privacy["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
        let fonts = try #require(info["UIAppFonts"] as? [String])
        #expect(fonts.contains("Fonts/AtkinsonHyperlegible/AtkinsonHyperlegible-Regular.otf"))
        #expect(fonts.contains("Fonts/Literata/Literata.ttf"))
        #expect(fonts.contains("Fonts/SourceSerif4/SourceSerif4Variable-Roman.ttf"))
    }
}

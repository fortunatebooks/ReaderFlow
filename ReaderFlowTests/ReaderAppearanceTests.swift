import Foundation
@testable import ReaderFlow
import Testing

struct ReaderAppearanceTests {
    @Test func everyThemeHasReadableDocumentColors() {
        for theme in ReaderTheme.allCases {
            let css = ReaderDocumentSettings(theme: theme).cssCustomProperties

            #expect(css.contains("--rf-bg:"))
            #expect(css.contains("--rf-text:"))
            #expect(css.contains("--rf-selection:"))
        }
    }

    @Test func curatedThemesProduceDistinctBackgrounds() {
        let backgrounds = ReaderTheme.allCases.compactMap { theme in
            ReaderDocumentSettings(theme: theme)
                .cssCustomProperties
                .split(separator: "\n")
                .first { $0.contains("--rf-bg:") }
        }

        #expect(Set(backgrounds).count >= 6)
    }

    @Test func typographyValuesAreClampedForSafeRendering() {
        let css = ReaderDocumentSettings(
            textSize: 100,
            lineHeight: 5,
            marginScale: 10
        ).cssCustomProperties

        #expect(css.contains("--rf-text-size: 34.0px"))
        #expect(css.contains("--rf-line-height: 2.2"))
        #expect(css.contains("--rf-horizontal-padding: 35px"))
    }

    @Test func everyForegroundBackgroundPairExceedsWCAGAA() {
        for theme in ReaderTheme.allCases {
            let pairs = colorPairs(in: ReaderDocumentSettings(theme: theme).cssCustomProperties)
            #expect(!pairs.isEmpty, "Missing colors for \(theme.rawValue)")
            for pair in pairs {
                #expect(contrastRatio(pair.foreground, pair.background) >= 4.5, "Insufficient contrast for \(theme.rawValue)")
            }
        }
    }

    @Test func everyMutedForegroundRemainsReadable() {
        for theme in ReaderTheme.allCases {
            let css = ReaderDocumentSettings(theme: theme).cssCustomProperties
            let backgrounds = css.split(separator: "\n").compactMap { line in
                line.contains("--rf-bg:") ? hexColor(in: String(line)) : nil
            }
            let muted = css.split(separator: "\n").compactMap { line in
                line.contains("--rf-muted-text:") ? hexColor(in: String(line)) : nil
            }
            #expect(backgrounds.count == muted.count)
            for (background, foreground) in zip(backgrounds, muted) {
                #expect(contrastRatio(foreground, background) >= 4.5, "Muted text is too faint for \(theme.rawValue)")
            }
        }
    }

    @Test func readerCSSHonorsReducedMotion() {
        let css = ReaderWebAssets.css
        #expect(css.contains("prefers-reduced-motion: reduce"))
        #expect(css.contains("animation: none !important"))
    }

    @Test func readerSpeedLevelsRoundTripAndStayWithinBounds() {
        let speeds = ReaderSpeedScale.levelRange.map(ReaderSpeedScale.speed(for:))

        #expect(speeds == speeds.sorted())
        #expect(speeds.first == ReaderSpeedScale.minimumSpeed)
        #expect(speeds.last == ReaderSpeedScale.maximumSpeed)
        for level in ReaderSpeedScale.levelRange {
            #expect(ReaderSpeedScale.level(for: ReaderSpeedScale.speed(for: level)) == level)
        }
        #expect(ReaderSpeedScale.level(for: -.infinity) == ReaderSpeedScale.defaultLevel)
        #expect(ReaderSpeedScale.level(for: .infinity) == ReaderSpeedScale.defaultLevel)
    }

    private func colorPairs(in css: String) -> [(foreground: RGB, background: RGB)] {
        var background: RGB?
        var pairs: [(RGB, RGB)] = []
        for line in css.split(separator: "\n").map(String.init) {
            if line.contains("--rf-bg:"), let color = hexColor(in: line) {
                background = color
            } else if line.contains("--rf-text:"), let foreground = hexColor(in: line), let background {
                pairs.append((foreground, background))
            }
        }
        return pairs
    }

    private func hexColor(in line: String) -> RGB? {
        guard let hash = line.firstIndex(of: "#") else { return nil }
        let value = String(line[line.index(after: hash)...].prefix(6))
        guard value.count == 6, let integer = UInt64(value, radix: 16) else { return nil }
        return RGB(
            red: Double((integer >> 16) & 0xFF) / 255,
            green: Double((integer >> 8) & 0xFF) / 255,
            blue: Double(integer & 0xFF) / 255
        )
    }

    private func contrastRatio(_ foreground: RGB, _ background: RGB) -> Double {
        let lighter = max(foreground.luminance, background.luminance)
        let darker = min(foreground.luminance, background.luminance)
        return (lighter + 0.05) / (darker + 0.05)
    }
}

private struct RGB {
    var red: Double
    var green: Double
    var blue: Double

    var luminance: Double {
        0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    private func linear(_ component: Double) -> Double {
        component <= 0.04045
            ? component / 12.92
            : pow((component + 0.055) / 1.055, 2.4)
    }
}

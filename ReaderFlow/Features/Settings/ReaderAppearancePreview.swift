import SwiftUI

struct ReaderAppearancePreview: View {
    @Environment(\.colorScheme) private var colorScheme
    let settings: ReaderSettingsEntity

    private var theme: ReaderTheme {
        ReaderTheme(rawValue: settings.theme) ?? .system
    }

    private var font: Font {
        let size = settings.textSize
        return switch ReaderFontFamily(rawValue: settings.fontFamily) ?? .systemSerif {
        case .systemSerif: .system(size: size, design: .serif)
        case .systemSans: .system(size: size, design: .default)
        case .atkinsonHyperlegible: .custom("AtkinsonHyperlegible-Regular", size: size, relativeTo: .body)
        case .literata: .custom("Literata-Regular", size: size, relativeTo: .body)
        case .sourceSerif4: .custom("SourceSerif4Variable-Roman", size: size, relativeTo: .body)
        case .georgia: .custom("Georgia", size: size, relativeTo: .body)
        case .palatino: .custom("Palatino-Roman", size: size, relativeTo: .body)
        case .avenirNext: .custom("AvenirNext-Regular", size: size, relativeTo: .body)
        case .monospaced: .system(size: size, design: .monospaced)
        }
    }

    private var previewColors: (background: String, text: String) {
        if theme == .system, colorScheme == .dark {
            return ReaderTheme.dark.previewColors
        }
        return theme.previewColors
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("A good book rewards unhurried attention.")
                .font(font)
                .lineSpacing(max(0, settings.lineHeight - 1) * settings.textSize)
                .foregroundStyle(Color(hex: previewColors.text))
            Text(theme.detail)
                .font(.caption)
                .foregroundStyle(Color(hex: previewColors.text).opacity(0.68))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(hex: previewColors.background), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Reading appearance preview. \(theme.detail)")
    }
}

private extension Color {
    init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }
}

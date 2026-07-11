import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [ReaderSettingsEntity]
    @State private var saveError: String?

    var body: some View {
        Group {
            if let activeSettings = settings.first {
                settingsForm(activeSettings)
            } else {
                ProgressView()
                    .onAppear(perform: ensureSettings)
            }
        }
        .navigationTitle("Settings")
        .alert("Settings Could Not Be Saved", isPresented: saveErrorPresentation) {
            Button("OK") { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
    }

    private func settingsForm(_ activeSettings: ReaderSettingsEntity) -> some View {
        Form {
            Section("Reading") {
                Picker("Theme", selection: binding(activeSettings, \.theme)) {
                    ForEach(ReaderTheme.allCases) { theme in
                        Text(theme.displayName).tag(theme.rawValue)
                    }
                }
                .pickerStyle(.navigationLink)

                ReaderAppearancePreview(settings: activeSettings)

                Picker("Font", selection: binding(activeSettings, \.fontFamily)) {
                    ForEach(ReaderFontFamily.allCases) { font in
                        Text(font.displayName).tag(font.rawValue)
                    }
                }
                .pickerStyle(.navigationLink)

                LabeledContent("Text Size") {
                    Stepper(
                        value: binding(activeSettings, \.textSize),
                        in: 14 ... 30,
                        step: 1
                    ) {
                        Text("\(Int(activeSettings.textSize))")
                            .monospacedDigit()
                    }
                }

                LabeledContent("Line Height") {
                    Stepper(
                        value: binding(activeSettings, \.lineHeight),
                        in: 1.2 ... 2.0,
                        step: 0.05
                    ) {
                        Text(activeSettings.lineHeight, format: .number.precision(.fractionLength(2)))
                            .monospacedDigit()
                    }
                }

                LabeledContent("Margins") {
                    Stepper(
                        value: binding(activeSettings, \.marginScale),
                        in: 0.75 ... 1.6,
                        step: 0.05
                    ) {
                        Text(activeSettings.marginScale, format: .number.precision(.fractionLength(2)))
                            .monospacedDigit()
                    }
                }

                LabeledContent("Speed") {
                    Stepper(value: binding(activeSettings, \.autoscrollSpeed), in: 5 ... 120, step: 5) {
                        Text("\(Int(activeSettings.autoscrollSpeed))")
                            .monospacedDigit()
                    }
                }
            }

            Section("Excerpts") {
                Toggle("Auto-copy saved excerpts", isOn: binding(activeSettings, \.autoCopyHighlights))
                Toggle("Haptic confirmation", isOn: binding(activeSettings, \.hapticsEnabled))
            }

            Section {
                NavigationLink("About & Privacy") {
                    AboutPrivacyView()
                }
            }
        }
    }

    private func ensureSettings() {
        guard settings.isEmpty else { return }
        modelContext.insert(ReaderSettingsEntity())
        saveSettings()
    }

    private func binding<T>(
        _ activeSettings: ReaderSettingsEntity,
        _ keyPath: ReferenceWritableKeyPath<ReaderSettingsEntity, T>
    ) -> Binding<T> {
        Binding(
            get: { activeSettings[keyPath: keyPath] },
            set: { newValue in
                activeSettings[keyPath: keyPath] = newValue
                saveSettings()
            }
        )
    }

    private func saveSettings() {
        do {
            try modelContext.save()
        } catch {
            saveError = error.localizedDescription
        }
    }

    private var saveErrorPresentation: Binding<Bool> {
        Binding(
            get: { saveError != nil },
            set: {
                if !$0 {
                    saveError = nil
                }
            }
        )
    }
}

private struct ReaderAppearancePreview: View {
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
            Text("A beautiful book rewards unhurried attention.")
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

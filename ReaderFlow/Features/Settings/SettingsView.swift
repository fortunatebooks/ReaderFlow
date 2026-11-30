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
        .navigationTitle("Reading Settings")
        .alert("Settings Could Not Be Saved", isPresented: saveErrorPresentation) {
            Button("OK") { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
    }

    private func settingsForm(_ activeSettings: ReaderSettingsEntity) -> some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: binding(activeSettings, \.theme)) {
                    ForEach(ReaderTheme.allCases) { theme in
                        Text(theme.displayName).tag(theme.rawValue)
                    }
                }
                .pickerStyle(.menu)

                ReaderAppearancePreview(settings: activeSettings)

                Picker("Font", selection: binding(activeSettings, \.fontFamily)) {
                    ForEach(ReaderFontFamily.allCases) { font in
                        Text(font.displayName).tag(font.rawValue)
                    }
                }
                .pickerStyle(.menu)

                LabeledContent("Text Size") {
                    Stepper(
                        value: binding(activeSettings, \.textSize),
                        in: 14 ... 30,
                        step: 1
                    ) {
                        Text("\(Int(activeSettings.textSize)) pt")
                            .monospacedDigit()
                    }
                }

                LabeledContent("Line Spacing") {
                    Stepper(
                        value: binding(activeSettings, \.lineHeight),
                        in: 1.2 ... 2.0,
                        step: 0.05
                    ) {
                        Text(activeSettings.lineHeight, format: .number.precision(.fractionLength(2)))
                            .monospacedDigit()
                        + Text("×")
                    }
                }

                LabeledContent("Page Margins") {
                    Stepper(
                        value: binding(activeSettings, \.marginScale),
                        in: 0.75 ... 1.6,
                        step: 0.05
                    ) {
                        Text(activeSettings.marginScale, format: .number.precision(.fractionLength(2)))
                            .monospacedDigit()
                        + Text("×")
                    }
                }

            }

            Section("Flow") {
                LabeledContent("Scrolling Speed") {
                    Stepper(value: speedLevelBinding(activeSettings), in: ReaderSpeedScale.levelRange) {
                        Text("Level \(ReaderSpeedScale.level(for: activeSettings.autoscrollSpeed))")
                            .monospacedDigit()
                    }
                }

                Toggle("Haptic Feedback", isOn: binding(activeSettings, \.hapticsEnabled))
            }

            Section("Excerpts") {
                Toggle("Copy New Excerpts Automatically", isOn: binding(activeSettings, \.autoCopyHighlights))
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

    private func speedLevelBinding(_ settings: ReaderSettingsEntity) -> Binding<Int> {
        Binding(
            get: { ReaderSpeedScale.level(for: settings.autoscrollSpeed) },
            set: {
                settings.autoscrollSpeed = ReaderSpeedScale.speed(for: $0)
                saveSettings()
            }
        )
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

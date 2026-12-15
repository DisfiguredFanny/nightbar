import SwiftUI

/// The colors of the dark and the light menu bar side by side, so either can change without
/// switching the wallpaper.
struct ColorsView: View {
    let model: MenuBarColorsModel

    var body: some View {
        Form {
            if !model.isNightbarOn {
                Section {
                    Label("Colors take effect when Nightbar is on.", systemImage: "info.circle")
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(MenuBarAppearance.allCases, id: \.self) { appearance in
                AppearanceColors(model: model, appearance: appearance)
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The colors of one menu bar appearance, marked when macOS draws the menu bar that way now.
private struct AppearanceColors: View {
    let model: MenuBarColorsModel
    let appearance: MenuBarAppearance

    private var colors: MenuBarColors {
        model.colors(for: appearance)
    }

    private var isTextAutomatic: Binding<Bool> {
        Binding(
            get: { colors.text == nil },
            set: { model.setTextAutomatic($0, for: appearance) }
        )
    }

    var body: some View {
        Section {
            colorPicker("Background color", color: \.background, set: model.setBackground)
            Toggle("Automatic text color", isOn: isTextAutomatic)
                .toggleStyle(.switch)
                .controlSize(.regular)
            colorPicker("Text color", color: \.effectiveText, set: model.setText)
                .disabled(isTextAutomatic.wrappedValue)
        } header: {
            HStack(spacing: 6) {
                Text(appearance.isDark ? "Dark menu bar" : "Light menu bar")
                if model.currentAppearance == appearance {
                    Text(model.isNightbarOn ? "In use" : "Current")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(.tint.opacity(0.15), in: Capsule())
                }
            }
        } footer: {
            HStack {
                Spacer()
                Button("Reset to Black") { model.reset(appearance) }
                    .disabled(colors == .standard)
            }
        }
    }

    private func colorPicker(
        _ title: LocalizedStringKey, color: KeyPath<MenuBarColors, SRGBColor>,
        set: @escaping (SRGBColor, MenuBarAppearance) -> Void
    ) -> some View {
        LabeledContent(title) {
            ColorCircle(title: title, color: colors[keyPath: color]) { set($0, appearance) }
        }
    }
}

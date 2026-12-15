import SwiftUI

/// The colours of the dark and the light menu bar side by side, so either can change without
/// switching the wallpaper.
struct ColoursView: View {
    let model: MenuBarColoursModel

    var body: some View {
        Form {
            if !model.isNightbarOn {
                Section {
                    Label("Colours take effect when Nightbar is on.", systemImage: "info.circle")
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(MenuBarAppearance.allCases, id: \.self) { appearance in
                AppearanceColours(model: model, appearance: appearance)
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The colours of one menu bar appearance, marked when macOS draws the menu bar that way now.
private struct AppearanceColours: View {
    let model: MenuBarColoursModel
    let appearance: MenuBarAppearance

    private var colours: MenuBarColours {
        model.colours(for: appearance)
    }

    private var isTextAutomatic: Binding<Bool> {
        Binding(
            get: { colours.text == nil },
            set: { model.setTextAutomatic($0, for: appearance) }
        )
    }

    var body: some View {
        Section {
            colourPicker("Background colour", colour: \.background, set: model.setBackground)
            Toggle("Automatic text colour", isOn: isTextAutomatic)
                .toggleStyle(.switch)
                .controlSize(.regular)
            colourPicker("Text colour", colour: \.effectiveText, set: model.setText)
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
                    .disabled(colours == .standard)
            }
        }
    }

    private func colourPicker(
        _ title: LocalizedStringKey, colour: KeyPath<MenuBarColours, RGBColour>,
        set: @escaping (RGBColour, MenuBarAppearance) -> Void
    ) -> some View {
        LabeledContent(title) {
            ColourCircle(title: title, colour: colours[keyPath: colour]) { set($0, appearance) }
        }
    }
}

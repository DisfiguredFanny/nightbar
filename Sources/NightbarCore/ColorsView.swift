import SwiftUI

/// The colors of the dark and the light menu bar side by side, so either can change without
/// switching the wallpaper, and below them the Dock's, where Nightbar can color it.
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
            if model.isDockAvailable {
                DockColorsSection(model: model)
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

/// The Dock's color and transparency, apart from the menu bar's.
private struct DockColorsSection: View {
    let model: MenuBarColorsModel

    private var isColored: Binding<Bool> {
        Binding(get: { model.isDockColored }, set: { model.isDockColored = $0 })
    }

    private var isEdgeSolid: Binding<Bool> {
        Binding(get: { model.isDockEdgeSolid }, set: { model.isDockEdgeSolid = $0 })
    }

    private var matchesMenuBar: Binding<Bool> {
        Binding(get: { model.dockColors.color == nil }, set: { model.setDockMatchesMenuBar($0) })
    }

    private var transparency: Binding<Double> {
        Binding(
            get: { Double(model.dockColors.transparency) },
            set: { model.setDockTransparency(Float($0)) })
    }

    private var transparencyRow: some View {
        LabeledContent("Transparency") {
            HStack {
                Slider(value: transparency, in: 0...1)
                    .frame(width: 160)
                Text(transparency.wrappedValue, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }
        }
    }

    var body: some View {
        Section {
            Toggle("Color the Dock", isOn: isColored)
                .toggleStyle(.switch)
                .controlSize(.regular)
            Group {
                Toggle("Same color as menu bar", isOn: matchesMenuBar)
                    .toggleStyle(.switch)
                    .controlSize(.regular)
                LabeledContent("Dock color") {
                    ColorCircle(title: "Dock color", color: model.effectiveDockColor, set: model.setDockColor)
                }
                .disabled(matchesMenuBar.wrappedValue)
                transparencyRow
                Toggle("Solid edges", isOn: isEdgeSolid)
                    .toggleStyle(.switch)
                    .controlSize(.regular)
                    .help("Hides the glass along the Dock's edges with a soft shadow in the Dock's color.")
            }
            .disabled(!isColored.wrappedValue)
        } header: {
            Text("Dock")
        } footer: {
            HStack {
                Spacer()
                Button("Reset Dock") { model.resetDock() }
                    .disabled(model.dockColors == .standard)
            }
        }
    }
}

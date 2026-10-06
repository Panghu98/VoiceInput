import SwiftUI

struct SettingsActionButtonStyle: ButtonStyle {
    var isDestructive = false

    func makeBody(configuration: Configuration) -> some View {
        SettingsActionButtonBody(configuration: configuration, isDestructive: isDestructive)
    }
}

private struct SettingsActionButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isDestructive: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .font(AppTypography.primary)
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(backgroundColor, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(foregroundColor.opacity(0.35), lineWidth: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .opacity(isEnabled ? 1 : 0.45)
            .onHover { isHovered = $0 }
    }

    private var foregroundColor: Color {
        Color(nsColor: isDestructive ? .systemRed : .labelColor)
    }

    private var backgroundColor: Color {
        let baseOpacity: Double = if isDestructive {
            colorScheme == .dark ? 0.18 : 0.09
        } else {
            colorScheme == .dark ? 0.12 : 0.06
        }
        let interactionOpacity: Double = if !isEnabled {
            0
        } else if configuration.isPressed {
            0.07
        } else if isHovered {
            0.03
        } else {
            0
        }
        return foregroundColor.opacity(baseOpacity + interactionOpacity)
    }
}

struct SettingsSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        SettingsSwitchBody(configuration: configuration)
    }
}

private struct SettingsSwitchBody: View {
    let configuration: ToggleStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    var body: some View {
        Capsule()
            .fill(trackColor)
            .overlay(alignment: .leading) {
                Circle()
                    .fill(.white)
                    .frame(width: 16, height: 16)
                    .offset(x: configuration.isOn ? 16 : 2)
            }
            .overlay {
                if contrast == .increased {
                    Capsule()
                        .strokeBorder(Color(nsColor: .labelColor).opacity(0.5), lineWidth: 1)
                }
            }
            .frame(width: 34, height: 20)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isOn)
            .opacity(isEnabled ? 1 : 0.45)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .onTapGesture {
                guard isEnabled else { return }
                isFocused = true
                toggle()
            }
            .focusable(isEnabled)
            .focused($isFocused)
            .focusEffectDisabled()
            .overlay {
                if isFocused && isEnabled {
                    Capsule()
                        .stroke(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                        .frame(width: 40, height: 26)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .onKeyPress(.space, phases: .down) { _ in
                guard isEnabled else { return .ignored }
                toggle()
                return .handled
            }
    }

    private var trackColor: Color {
        if configuration.isOn {
            Color(nsColor: .systemBlue)
        } else {
            Color(nsColor: .labelColor).opacity(colorScheme == .dark ? 0.28 : 0.2)
        }
    }

    private func toggle() {
        guard isEnabled else { return }
        configuration.isOn.toggle()
    }
}

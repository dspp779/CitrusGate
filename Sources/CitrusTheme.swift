import SwiftUI

/// Small native design vocabulary shared by the main flow and update sheet.
enum CitrusTheme {
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 1, green: 0.64, blue: 0.29, alpha: 1)
            : NSColor(calibratedRed: 0.66, green: 0.27, blue: 0.06, alpha: 1)
    })
    static let secondary = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedWhite: 0.73, alpha: 1)
            : NSColor(calibratedWhite: 0.39, alpha: 1)
    })
    /// Fill for the one primary action per screen. Dark mode uses a bright
    /// fill with dark text instead of the light-mode fill dimmed.
    static let fill = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 1, green: 0.56, blue: 0.18, alpha: 1)
            : NSColor(calibratedRed: 0.77, green: 0.32, blue: 0.06, alpha: 1)
    })
    static let onFill = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.16, green: 0.08, blue: 0.02, alpha: 1)
            : NSColor.white
    })
    /// Success green that stays readable on both window backgrounds.
    static let ok = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.33, green: 0.80, blue: 0.47, alpha: 1)
            : NSColor(calibratedRed: 0.10, green: 0.52, blue: 0.24, alpha: 1)
    })
    static let surface = Color(nsColor: .controlBackgroundColor)
    static let hairline = Color.primary.opacity(0.10)
    static let secondaryFill = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedWhite: 1, alpha: 0.20)
            : NSColor.white
    })
    static let secondaryBorder = Color.primary.opacity(0.16)
    /// Shared by every filled button that is disabled.
    static let disabledFill = Color.primary.opacity(0.08)
    static let disabledLabel = Color.primary.opacity(0.40)
}

struct CitrusPrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 20)
            .frame(minHeight: 42)
            .frame(maxWidth: .infinity)
            .foregroundStyle(enabled ? CitrusTheme.onFill : CitrusTheme.disabledLabel)
            .background(enabled ? CitrusTheme.fill : CitrusTheme.disabledFill)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(configuration.isPressed ? 0.78 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Size shared by the prominent and secondary styles, so the two always match
/// when they sit side by side. Follows the surrounding `controlSize`.
private struct CitrusButtonLabel: ViewModifier {
    @Environment(\.controlSize) private var controlSize
    let foreground: Color
    let background: Color
    let border: Color
    let isPressed: Bool

    func body(content: Content) -> some View {
        let metrics: (font: CGFloat, height: CGFloat, padding: CGFloat, radius: CGFloat) = {
            switch controlSize {
            case .mini, .small: return (11, 22, 9, 6)
            case .large: return (14, 34, 16, 9)
            default: return (13, 26, 12, 7)
            }
        }()
        let shape = RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)
        return content
            .font(.system(size: metrics.font, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, metrics.padding)
            .frame(minHeight: metrics.height)
            .foregroundStyle(foreground)
            .background(background)
            .clipShape(shape)
            .overlay(shape.strokeBorder(border))
            .opacity(isPressed ? 0.78 : 1)
            .contentShape(shape)
    }
}

/// Replacement for `.borderedProminent`: the system style always draws a white
/// label on the tint, which is unreadable on the light dark-mode accent.
struct CitrusProminentButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(CitrusButtonLabel(
            foreground: enabled ? CitrusTheme.onFill : CitrusTheme.disabledLabel,
            background: enabled ? CitrusTheme.fill : CitrusTheme.disabledFill,
            border: .clear,
            isPressed: configuration.isPressed
        ))
    }
}

/// Every other button with a frame. Use this instead of `.bordered` or the
/// default style, which are shorter than the prominent button beside them.
struct CitrusSecondaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(CitrusButtonLabel(
            foreground: enabled ? Color.primary : CitrusTheme.disabledLabel,
            background: enabled ? CitrusTheme.secondaryFill : CitrusTheme.disabledFill,
            border: enabled ? CitrusTheme.secondaryBorder : .clear,
            isPressed: configuration.isPressed
        ))
    }
}

extension ButtonStyle where Self == CitrusProminentButton {
    static var citrusProminent: CitrusProminentButton { CitrusProminentButton() }
}

extension ButtonStyle where Self == CitrusSecondaryButton {
    static var citrusSecondary: CitrusSecondaryButton { CitrusSecondaryButton() }
}

/// The only text-link style, for links and buttons without a frame.
struct CitrusLinkStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(enabled ? CitrusTheme.accent : CitrusTheme.disabledLabel)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == CitrusLinkStyle {
    static var citrusLink: CitrusLinkStyle { CitrusLinkStyle() }
}

struct CitrusLinkButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action).buttonStyle(.citrusLink).fixedSize()
    }
}

struct CitrusSectionHeading: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 27, weight: .bold, design: .rounded))
            .tracking(-0.5)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LaunchReadinessView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            CitrusSectionHeading(title: "啟動前檢查")
            ReadinessCard(rows: model.readinessItems.map { item in
                ReadinessRow(state: item.isReady ? .ok : .warn, title: item.title, detail: item.detail)
            })
            HStack(spacing: 8) {
                Button(model.chooseExecutableStandaloneTitle) { model.chooseExecutable(); model.refreshLaunchReadiness() }
                if model.selectedGame?.id == GameDefinition.mapleStoryClassic.id && !model.isNexonPlugHandler {
                    Button("設定登入連結") { model.claimNexonPlugHandler(); model.refreshLaunchReadiness() }
                }
                Button("重新檢查") { model.refreshLaunchReadiness() }
                Spacer(minLength: 0)
            }
            .buttonStyle(.citrusSecondary)
            // A quiet link here: the launch pad makes it a button only when the
            // environment is missing and reading the guide is the next step.
            Link("查看安裝說明", destination: URL(string: model.selectedGame?.id == GameDefinition.mapleStoryClassic.id
                ? "https://github.com/dspp779/CitrusGate/blob/main/docs/macos-player-guide-classic.md"
                : "https://github.com/dspp779/CitrusGate/blob/main/docs/macos-player-guide.md")!)
            .buttonStyle(.citrusLink)
        }
        .padding(28)
        .frame(width: 440)
        .tint(CitrusTheme.accent)
    }
}

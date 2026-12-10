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
    static let surface = Color(nsColor: .controlBackgroundColor)
    static let hairline = Color.primary.opacity(0.10)
}

struct CitrusPrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 20)
            .frame(minHeight: 42)
            .frame(maxWidth: .infinity)
            .foregroundStyle(enabled ? CitrusTheme.onFill : Color.white)
            .background(enabled ? CitrusTheme.fill : Color.gray)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(configuration.isPressed ? 0.78 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Replacement for `.borderedProminent`: the system style always draws a white
/// label on the tint, which is unreadable on the light dark-mode accent.
/// Uses fill/onFill instead and follows the surrounding `controlSize`.
struct CitrusProminentButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var controlSize

    func makeBody(configuration: Configuration) -> some View {
        let metrics: (font: CGFloat, height: CGFloat, padding: CGFloat, radius: CGFloat) = {
            switch controlSize {
            case .mini, .small: return (11, 22, 9, 6)
            case .large: return (14, 34, 16, 9)
            default: return (13, 26, 12, 7)
            }
        }()
        return configuration.label
            .font(.system(size: metrics.font, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, metrics.padding)
            .frame(minHeight: metrics.height)
            .foregroundStyle(enabled ? CitrusTheme.onFill : Color.secondary)
            .background(enabled ? CitrusTheme.fill : Color.primary.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: metrics.radius, style: .continuous))
            .opacity(configuration.isPressed ? 0.78 : 1)
            .contentShape(RoundedRectangle(cornerRadius: metrics.radius, style: .continuous))
    }
}

extension ButtonStyle where Self == CitrusProminentButton {
    static var citrusProminent: CitrusProminentButton { CitrusProminentButton() }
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
        VStack(alignment: .leading, spacing: 18) {
            CitrusSectionHeading(title: "啟動前檢查")
            ForEach(model.readinessItems) { item in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: item.isReady ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundStyle(item.isReady ? Color.green : CitrusTheme.accent)
                        .font(.title3)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title).font(.headline)
                        Text(item.detail).font(.callout).foregroundStyle(CitrusTheme.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(item.title)，\(item.isReady ? "已就緒" : "需要處理")，\(item.detail)")
            }
            HStack {
                Button("選擇遊戲主程式…") { model.chooseExecutable(); model.refreshLaunchReadiness() }
                if model.selectedGame?.id == GameDefinition.mapleStoryClassic.id && !model.isNexonPlugHandler {
                    Button("設定登入連結") { model.claimNexonPlugHandler(); model.refreshLaunchReadiness() }
                }
            }
            Link("查看安裝說明", destination: URL(string: model.selectedGame?.id == GameDefinition.mapleStoryClassic.id
                ? "https://github.com/dspp779/CitrusGate/blob/main/docs/macos-player-guide-classic.md"
                : "https://github.com/dspp779/CitrusGate/blob/main/docs/macos-player-guide.md")!)
            .foregroundStyle(CitrusTheme.accent)
            Button("重新檢查") { model.refreshLaunchReadiness() }
        }
        .padding(28)
        .frame(width: 440)
        .tint(CitrusTheme.accent)
    }
}

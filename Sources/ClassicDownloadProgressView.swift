import SwiftUI

struct ClassicDownloadProgressView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let state = model.classicDownloadProgress
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top) {
                Text(model.gameClientDownloadTitle)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                Image(systemName: state.phase == .patching ? "wrench.and.screwdriver" : "arrow.down.circle")
                    .font(.system(size: 30, weight: .light)).foregroundStyle(CitrusTheme.accent).accessibilityHidden(true)
            }
            DownloadPhaseBar(current: state.phase, indeterminate: state.overall == nil)
            VStack(alignment: .leading, spacing: 12) {
                Text(state.isCheckingIntegrity ? "檢查檔案完整性" : state.phase.rawValue).font(.headline)
                if let overall = state.overall {
                    HStack(alignment: .lastTextBaseline, spacing: 16) {
                        Text(overall.fraction, format: .percent.precision(.fractionLength(0)))
                            .font(.system(size: 52, weight: .semibold, design: .rounded)).monospacedDigit()
                            .contentTransition(.numericText())
                            .accessibilityLabel("\(state.phase.rawValue)，\(Int(overall.fraction * 100))%")
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 3) {
                            Text("\(overall.downloadedText) / \(overall.totalText)")
                            if !state.isCheckingIntegrity { Text(overall.speedText) }
                            if !state.isCheckingIntegrity, let remaining = overall.remainingTimeText {
                                Text("剩餘 \(remaining)")
                            }
                        }
                        .font(.callout.monospacedDigit()).foregroundStyle(CitrusTheme.secondary)
                        .padding(.bottom, 8)
                    }
                    ProgressView(value: overall.fraction).tint(CitrusTheme.accent)
                        .accessibilityHidden(true)
                } else {
                    Text(phaseDescription(state.phase)).font(.callout).foregroundStyle(CitrusTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let names = state.currentFileNamesText {
                Label(names, systemImage: "doc")
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(CitrusTheme.secondary)
                    .lineLimit(2).truncationMode(.middle).help(names)
            }
            Divider()
            HStack(alignment: .center, spacing: 16) {
                Text("取消會保留既有安裝；重試可能重新下載。")
                    .font(.caption).foregroundStyle(CitrusTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(model.isCancellingClientDownload ? "正在取消…" : "取消更新") { model.cancelClassicDownload() }
                    .disabled(model.isCancellingClientDownload)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(28)
        .frame(width: 460)
        .tint(CitrusTheme.accent)
    }

    private func phaseDescription(_ phase: ClientDownloadPhase) -> String {
        switch phase {
        case .preparing: return "正在確認本機版本、更新路線與磁碟空間。"
        case .checking: return "比對既有檔案，確認需要更新的內容。"
        case .downloading: return "正在取得遊戲檔案，進度將隨下載更新。"
        case .patching: return "正在將補丁套用至遊戲檔案，請保留此視窗。"
        case .minorPatch: return "正在更新遊戲主程式。"
        case .finishing: return "正在校驗新檔案；校驗通過後才會切換，既有遊戲不受影響。"
        }
    }
}

/// Five-stage strip so a long update shows where it is, not just a percentage.
struct DownloadPhaseBar: View {
    let current: ClientDownloadPhase
    /// No byte count yet: the active segment shows moving stripes instead of a fill.
    var indeterminate = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let stages = ["準備", "檢查", "下載", "套用", "完成"]

    static func stageIndex(_ phase: ClientDownloadPhase) -> Int {
        switch phase {
        case .preparing: return 0
        case .checking: return 1
        case .downloading: return 2
        case .patching, .minorPatch: return 3
        case .finishing: return 4
        }
    }

    var body: some View {
        let active = Self.stageIndex(current)
        HStack(spacing: 6) {
            ForEach(Array(Self.stages.enumerated()), id: \.offset) { index, title in
                VStack(alignment: .leading, spacing: 6) {
                    Group {
                        if index == active && indeterminate && !reduceMotion {
                            FlowingStripes()
                        } else {
                            Capsule().fill(index < active ? CitrusTheme.ok : index == active ? CitrusTheme.fill : CitrusTheme.hairline)
                        }
                    }
                    .frame(height: 4)
                    HStack(spacing: 3) {
                        if index < active {
                            Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(CitrusTheme.ok)
                        }
                        Text(title)
                            .font(.system(size: 11.5, weight: index == active ? .semibold : .regular))
                            .foregroundStyle(index == active ? Color.primary : CitrusTheme.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("第 \(active + 1) 階段，共 \(Self.stages.count) 階段：\(Self.stages[active])")
    }
}

private struct FlowingStripes: View {
    var body: some View {
        TimelineView(.animation) { context in
            let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
            Canvas { canvas, size in
                canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(CitrusTheme.fill.opacity(0.35)))
                let step: CGFloat = 10
                var x = -step * 2 + CGFloat(phase) * step
                while x < size.width + step {
                    var stripe = Path()
                    stripe.move(to: CGPoint(x: x, y: size.height))
                    stripe.addLine(to: CGPoint(x: x + step / 2, y: size.height))
                    stripe.addLine(to: CGPoint(x: x + step, y: 0))
                    stripe.addLine(to: CGPoint(x: x + step / 2, y: 0))
                    canvas.fill(stripe, with: .color(CitrusTheme.fill))
                    x += step
                }
            }
        }
        .clipShape(Capsule())
    }
}

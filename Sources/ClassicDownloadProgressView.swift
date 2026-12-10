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
            DownloadPhaseBar(current: state.phase)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(state.isCheckingIntegrity ? "檢查檔案完整性" : state.phase.rawValue).font(.headline)
                    Spacer()
                    if let overall = state.overall {
                        Text(overall.fraction, format: .percent.precision(.fractionLength(0)))
                            .font(.system(size: 30, weight: .semibold, design: .rounded)).monospacedDigit()
                            .contentTransition(.numericText())
                    }
                }
                if let overall = state.overall {
                    ProgressView(value: overall.fraction).tint(CitrusTheme.accent)
                        .accessibilityLabel(state.phase.rawValue)
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(overall.downloadedText) / \(overall.totalText)")
                        Spacer()
                        if !state.isCheckingIntegrity { Text(overall.speedText) }
                    }
                    .font(.callout.monospacedDigit()).foregroundStyle(CitrusTheme.secondary)
                    if !state.isCheckingIntegrity, let remaining = overall.remainingTimeText {
                        Text("預估剩餘 \(remaining)").font(.caption).foregroundStyle(CitrusTheme.secondary)
                    }
                } else {
                    ProgressView().progressViewStyle(.linear).tint(CitrusTheme.accent)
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
        case .finishing: return "正在確認本次更新結果。"
        }
    }
}

/// Five-stage strip so a long update shows where it is, not just a percentage.
struct DownloadPhaseBar: View {
    let current: ClientDownloadPhase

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
                    Capsule()
                        .fill(index < active ? CitrusTheme.ok : index == active ? CitrusTheme.fill : CitrusTheme.hairline)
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

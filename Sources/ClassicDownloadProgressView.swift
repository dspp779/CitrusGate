import SwiftUI

struct ClassicDownloadProgressView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let stages = model.classicUpdateStages
        let files = model.classicDownloadProgress.currentFileNamesText
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top) {
                Text(model.gameClientDownloadTitle)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                Image(systemName: icon(for: stages.slot))
                    .font(.system(size: 30, weight: .light)).foregroundStyle(CitrusTheme.accent).accessibilityHidden(true)
            }
            DownloadPhaseBar(titles: stages.slots.map(stages.title(of:)), current: stages.currentIndex,
                             indeterminate: stages.progress == nil)
            if let notice = stages.notice {
                Label(notice, systemImage: "arrow.triangle.branch")
                    .font(.callout).foregroundStyle(CitrusTheme.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(stages.currentTitle).font(.headline)
                Text(model.isCancellingClientDownload ? "正在停止更新；原安裝保持不變…" : stages.detail).font(.callout).foregroundStyle(CitrusTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let progress = stages.progress {
                    HStack(alignment: .lastTextBaseline, spacing: 16) {
                        Text(progress.fraction, format: .percent.precision(.fractionLength(0)))
                            .font(.system(size: 52, weight: .semibold, design: .rounded)).monospacedDigit()
                            .contentTransition(.numericText())
                            .accessibilityLabel("\(stages.currentTitle)，\(Int(progress.fraction * 100))%")
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 3) {
                            Text("\(progress.downloadedText) / \(progress.totalText)")
                            if stages.showsRate, !progress.speedText.isEmpty { Text(progress.speedText) }
                            if stages.showsRate, let remaining = progress.remainingTimeText { Text("剩餘 \(remaining)") }
                        }
                        .font(.callout.monospacedDigit()).foregroundStyle(CitrusTheme.secondary)
                        .padding(.bottom, 8)
                    }
                    ProgressView(value: progress.fraction).tint(CitrusTheme.accent)
                        .accessibilityHidden(true)
                }
            }
            if let files, stages.slot == .download || stages.slot == .compare {
                Label(files, systemImage: "doc")
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(CitrusTheme.secondary)
                    .lineLimit(2).truncationMode(.middle).help(files)
            }
            Divider()
            HStack(alignment: .center, spacing: 16) {
                Text("取消會保留既有安裝；重試可能重新下載。")
                    .font(.caption).foregroundStyle(CitrusTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(model.isCancellingClientDownload ? "正在取消…" : "取消更新") { model.cancelClassicDownload() }
                    .buttonStyle(.citrusSecondary)
                    .disabled(model.isCancellingClientDownload)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(28)
        .frame(width: 460)
        .tint(CitrusTheme.accent)
    }

    private func icon(for slot: ClientUpdateSlot) -> String {
        switch slot {
        case .apply: return "wrench.and.screwdriver"
        case .compare, .confirm: return "checkmark.shield"
        case .prepare, .download: return "arrow.down.circle"
        }
    }
}

/// Stage strip for one update route. Earlier slots are done, so nothing gets
/// a check mark without having run; see `ClientUpdateStages`.
struct DownloadPhaseBar: View {
    let titles: [String]
    let current: Int
    /// No bar for the current step: the active segment shows moving stripes.
    var indeterminate = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                VStack(alignment: .leading, spacing: 6) {
                    Group {
                        if index == current && indeterminate && !reduceMotion {
                            FlowingStripes()
                        } else {
                            Capsule().fill(index < current ? CitrusTheme.ok : index == current ? CitrusTheme.fill : CitrusTheme.hairline)
                        }
                    }
                    .frame(height: 4)
                    HStack(spacing: 3) {
                        if index < current {
                            Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(CitrusTheme.ok)
                        }
                        Text(title)
                            .font(.system(size: 11.5, weight: index == current ? .semibold : .regular))
                            .foregroundStyle(index == current ? Color.primary : CitrusTheme.secondary)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("第 \(current + 1) 階段，共 \(titles.count) 階段：\(titles[min(current, titles.count - 1)])")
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

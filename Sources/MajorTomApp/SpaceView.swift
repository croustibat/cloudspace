import Charts
import GroundControl
import MajorTomCore
import SwiftUI

/// The home screen: how full the disk is, what could still be freed, what CloudSpace already freed.
struct SpaceView: View {
    @Environment(GroundControlModel.self) private var model
    let select: (SidebarSelection) -> Void

    var body: some View {
        let s = model.spaceSummary
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .lastTextBaseline) {
                    Text("Space").font(.system(size: 44, weight: .light, design: .rounded))
                    Spacer()
                    ScanStatusLine().foregroundStyle(Sky.subtext)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 18) {
                        DiskCard(summary: s, volumeName: volumeName).frame(minWidth: 300, maxWidth: 380)
                        cards(s).frame(minWidth: 458)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 18) {
                        DiskCard(summary: s, volumeName: volumeName)
                        cards(s)
                    }
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
        }
        .scrollContentBackground(.hidden)
        .task { if model.offloadCandidatesState == .idle { await model.scanOffloadCandidates() } }
    }

    private func cards(_ s: SpaceSummary) -> some View {
        VStack(spacing: 18) {
            HStack(spacing: 18) {
                ReadyCard(summary: s, scanned: model.hasScanned) { select(.all) }
                FreedCard(summary: s)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 18) {
                MoveCard(count: model.offloadCandidates.count, bytes: s.movable, busy: model.isScanningOffloadCandidates || model.offloadCandidatesState == .idle,
                         noDestination: model.destinationCheck == .notSet) { select(.offload) }
                CloudCard(summary: s, onNAS: !(model.destinationIsICloud || model.destinationCheck == .notSet)) {
                    select(.offloaded)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var volumeName: String {
        (try? model.environment.volumeURL.resourceValues(forKeys: [.volumeNameKey]).volumeName) ?? "This disk"
    }
}

private struct DiskCard: View {
    let summary: SpaceSummary
    let volumeName: String

    var body: some View {
        let disk = summary.disk
        let (word, color): (String, Color) = switch summary.health {
        case .comfortable: ("Comfortable", Sky.mint)
        case .gettingTight: ("Getting tight", Sky.amber)
        case .almostFull: ("Almost full", Sky.coral)
        }
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Disk").foregroundStyle(Sky.subtext)
                Text(word).font(Sky.number(30)).foregroundStyle(color)
            }
            DiskRing(summary: summary)
                .frame(maxWidth: 270)
                .frame(maxWidth: .infinity)
            HStack(spacing: 18) {
                Label { Text("Free \(Text(Sky.size(disk.freeBytes)).bold())") } icon: { Circle().fill(Sky.mint).frame(width: 9, height: 9) }
                Label { Text("Within reach \(Text("+" + Sky.size(summary.readyBytes)).bold())") } icon: {
                    Circle().fill(Sky.cyan.opacity(0.7)).frame(width: 9, height: 9)
                }
            }
            .labelStyle(DotLabelStyle())
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                HStack {
                    Text(volumeName).fontWeight(.semibold)
                    Spacer()
                    Text("\(ByteFormat.string(disk.usedBytes)) used of \(ByteFormat.string(disk.totalBytes))")
                        .foregroundStyle(Sky.subtext).monospacedDigit()
                }
                GeometryReader { geo in
                    Capsule().fill(.white.opacity(0.1))
                        .overlay(alignment: .leading) {
                            Capsule().fill(LinearGradient(colors: [Color(hex: 0xC9CCF2), Color(hex: 0xEEF0FF)],
                                                          startPoint: .leading, endPoint: .trailing))
                                .frame(width: geo.size.width * fraction(disk.usedBytes, of: disk.totalBytes))
                        }
                }
                .frame(height: 6)
                .accessibilityHidden(true)
            }
        }
        .glassCard(padding: 26)
    }
}

/// Free space in mint, what could still be freed in cyan right after it.
private struct DiskRing: View {
    let summary: SpaceSummary

    var body: some View {
        let free = fraction(summary.disk.freeBytes, of: summary.disk.totalBytes)
        let reach = min(1, free + fraction(summary.readyBytes, of: summary.disk.totalBytes))
        ZStack {
            Circle().stroke(.white.opacity(0.08), lineWidth: 16)
            Circle().trim(from: free, to: reach)
                .stroke(Sky.cyan.opacity(0.55), style: StrokeStyle(lineWidth: 16))
                .rotationEffect(.degrees(-90))
            Circle().trim(from: 0, to: free)
                .stroke(Sky.mint, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: Sky.mint.opacity(0.8), radius: 10)
            VStack(spacing: 6) {
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(LinearGradient(colors: [Color(hex: 0xE9FFF6), Color(hex: 0x7CD8F0)],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
                Text(Sky.size(summary.disk.freeBytes)).font(Sky.number(26)).monospacedDigit()
                Text("free of \(ByteFormat.string(summary.disk.totalBytes))").font(.caption).foregroundStyle(Sky.subtext)
            }
        }
        .padding(8)
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Sky.size(summary.disk.freeBytes)) free of \(ByteFormat.string(summary.disk.totalBytes)), \(Sky.size(summary.readyBytes)) more within reach")
    }
}

private struct ReadyCard: View {
    let summary: SpaceSummary
    let scanned: Bool
    let review: () -> Void

    var body: some View {
        let parts: [(String, Int64, Color)] = [(Tier.safe.fate, summary.safe, Tier.safe.sky),
                                               (Tier.costsTime.fate, summary.rebuilds, Tier.costsTime.sky),
                                               (Tier.review.fate, summary.review, Tier.review.sky),
                                               ("To move", summary.movable, Sky.cyan)].filter { $0.1 > 0 }
        VStack(alignment: .leading, spacing: 14) {
            Text("Ready to free").foregroundStyle(Sky.subtext)
            if scanned {
                Text(Sky.size(summary.readyBytes)).font(Sky.number(36)).monospacedDigit()
            } else {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Scanning…").foregroundStyle(Sky.subtext) }
                    .frame(height: 43)
            }
            SegmentBar(parts: parts.map { ($0.1, $0.2) })
            VStack(spacing: 7) {
                ForEach(parts, id: \.0) { LegendRow(color: $0.2, label: $0.0, bytes: $0.1) }
            }
            Spacer(minLength: 0)
            Button("Review what to clean", action: review).buttonStyle(GlassButtonStyle())
        }
        .glassCard()
    }
}

private struct SegmentBar: View {
    let parts: [(Int64, Color)]

    var body: some View {
        let total = max(1, parts.reduce(0) { $0 + $1.0 })
        GeometryReader { geo in
            let room = geo.size.width - CGFloat(max(0, parts.count - 1)) * 3
            HStack(spacing: 3) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    Capsule().fill(part.1)
                        .frame(width: max(6, room * CGFloat(part.0) / CGFloat(total)))
                        .shadow(color: part.1.opacity(0.7), radius: 5)
                }
            }
        }
        .frame(height: 12)
        .padding(4)
        .background(.white.opacity(0.07), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.1)))
        .accessibilityHidden(true)
    }
}

private struct FreedCard: View {
    let summary: SpaceSummary

    var body: some View {
        let weekAgo = Date().addingTimeInterval(-7 * 86_400)
        let series = summary.freedSeries + (summary.freedSeries.last.map { [SpaceSummary.Point(date: .now, bytes: $0.bytes)] } ?? [])
        VStack(alignment: .leading, spacing: 10) {
            Text("Freed with CloudSpace").foregroundStyle(Sky.subtext)
            Text(Sky.size(summary.freedBytes)).font(Sky.number(36)).monospacedDigit()
            if let first = summary.freedSeries.first {
                Text("since \(first.date.formatted(.dateTime.day().month(.abbreviated))) · \(Sky.size(summary.freed(since: weekAgo))) this week")
                    .foregroundStyle(Sky.subtext)
                Chart(series, id: \.date) { point in
                    AreaMark(x: .value("Date", point.date), y: .value("Freed", point.bytes))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(LinearGradient(colors: [Color(hex: 0x7B5CFF).opacity(0.55), Color(hex: 0x7B5CFF).opacity(0)],
                                                        startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Date", point.date), y: .value("Freed", point.bytes))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(Sky.violet)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 54)
                .accessibilityHidden(true)
            } else {
                Text("Nothing freed yet.").foregroundStyle(Sky.subtext)
            }
            VStack(spacing: 7) {
                LegendRow(color: Sky.cyan, label: "Moved", bytes: summary.moved)
                LegendRow(color: Sky.mint, label: "Cleaned", bytes: summary.cleaned)
            }
        }
        .glassCard()
    }
}

private struct MoveCard: View {
    let count: Int
    let bytes: Int64
    let busy: Bool
    let noDestination: Bool
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: -8) {
                ForEach([30.0, 24, 17, 12, 8], id: \.self) { r in
                    Circle().fill(Sky.cyan.opacity(0.12 + r / 100)).frame(width: r * 2, height: r * 2)
                }
            }
            .frame(height: 64, alignment: .bottom)
            .accessibilityHidden(true)
            Text(busy ? "Looking for cold items…" : "\(count) item\(count == 1 ? "" : "s") you haven't opened in months")
                .foregroundStyle(Sky.subtext)
            Text(Sky.size(bytes)).font(Sky.number(30)).monospacedDigit()
            Spacer(minLength: 0)
            Button(noDestination ? "Choose where to move" : "Choose what to move", action: open)
                .buttonStyle(GlassButtonStyle())
        }
        .glassCard()
    }
}

private struct CloudCard: View {
    let summary: SpaceSummary
    let onNAS: Bool
    let open: () -> Void

    var body: some View {
        let (text, color): (String, Color) =
            summary.cloudCount == 0 ? ("Nothing moved yet", Sky.subtext)
            : summary.uploadingCount > 0 ? ("\(summary.uploadingCount) uploading", Sky.cyan)
            : summary.localCopyBytes + summary.originalsBytes > 0
                ? ("\(Sky.size(summary.localCopyBytes + summary.originalsBytes)) still on this Mac", Sky.amber)
            : ("All done · 0 bytes on this Mac", Sky.mint)
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: onNAS ? "externaldrive.fill" : "icloud.fill")
                .font(.system(size: 50))
                .foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0x8FDFFF)], startPoint: .top, endPoint: .bottom))
                .frame(height: 64, alignment: .bottom)
                .accessibilityHidden(true)
            Text("\(onNAS ? "On the NAS" : "In iCloud") · \(summary.cloudCount) item\(summary.cloudCount == 1 ? "" : "s")")
                .foregroundStyle(Sky.subtext)
            Text(Sky.size(summary.cloudBytes)).font(Sky.number(30)).monospacedDigit()
            HStack(spacing: 7) {
                Circle().fill(color).frame(width: 8, height: 8).shadow(color: color, radius: 4).accessibilityHidden(true)
                Text(text).foregroundStyle(color)
            }
            Spacer(minLength: 0)
            Button("Open", action: open).buttonStyle(GlassButtonStyle())
        }
        .glassCard()
    }
}

private struct DotLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) { configuration.icon; configuration.title }
    }
}

private func fraction(_ part: Int64, of whole: Int64) -> CGFloat {
    whole > 0 ? min(1, max(0, CGFloat(part) / CGFloat(whole))) : 0
}

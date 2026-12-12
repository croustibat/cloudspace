import AppKit
import Charts
import GroundControl
import MajorTomCore
import SwiftUI

/// What CloudSpace freed over time, and every clean and move, newest first.
struct HistoryView: View {
    @Environment(GroundControlModel.self) private var model
    let select: (SidebarSelection) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .lastTextBaseline) {
                    Text("History").font(.system(size: 44, weight: .light, design: .rounded))
                    Spacer()
                    Text("A move counts once it is out of this Mac and out of the Trash.").foregroundStyle(Sky.subtext)
                }
                if model.history.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "chart.line.uptrend.xyaxis").font(.system(size: 40)).foregroundStyle(Sky.violet)
                            .accessibilityHidden(true)
                        Text("Nothing freed yet").font(.title3.weight(.semibold))
                        Text("Every clean and move is logged here, with the space it freed.").foregroundStyle(Sky.subtext)
                        Button("Review What to Clean") { select(.all) }.buttonStyle(BrightButtonStyle())
                    }
                    .frame(maxWidth: .infinity, minHeight: 300)
                    .glassCard()
                } else {
                    FreedCard(summary: model.spaceSummary)
                    HStack {
                        Text("\(model.history.count) action\(model.history.count == 1 ? "" : "s")").foregroundStyle(Sky.subtext)
                        Spacer()
                        Button("Show Log File") { NSWorkspace.shared.activateFileViewerSelecting([model.environment.history.url]) }
                            .buttonStyle(.link)
                    }
                    LazyVStack(spacing: 8) {
                        ForEach(model.historyLines, id: \.entry.id) { row in
                            HistoryRow(entry: row.entry, line: row.line, ruleTitle: { model.rule(id: $0)?.title ?? $0 })
                        }
                    }
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
        }
        .scrollContentBackground(.hidden)
        .onAppear { model.reloadHistory() }
    }
}

/// Freed in total, this week, and the cumulative curve.
private struct FreedCard: View {
    let summary: SpaceSummary

    var body: some View {
        let week = summary.freed(since: Date().addingTimeInterval(-7 * 86400))
        let series = summary.freedSeries
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 40) {
                figure("Freed in total", Sky.size(summary.freedBytes), Sky.text)
                figure("This week", Sky.size(week), week > 0 ? Sky.mint : Sky.subtext)
            }
            if let first = series.first, let last = series.last {
                // From zero just before the first gain to today, stepping up at each gain.
                let points = [SpaceSummary.Point(date: first.date.addingTimeInterval(-1), bytes: 0)] + series
                    + [SpaceSummary.Point(date: max(Date(), last.date), bytes: last.bytes)]
                Chart(Array(points.enumerated()), id: \.offset) { _, p in
                    AreaMark(x: .value("Date", p.date), y: .value("Freed", p.bytes))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(LinearGradient(colors: [Color(hex: 0x7B5CFF).opacity(0.5), Color(hex: 0x7B5CFF).opacity(0)],
                                                        startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Date", p.date), y: .value("Freed", p.bytes))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(Sky.violet)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartYScale(domain: 0...Double(max(last.bytes, 1)) * 1.08)
                .frame(height: 170)
                .accessibilityLabel("\(Sky.size(summary.freedBytes)) freed since \(first.date.formatted(date: .abbreviated, time: .omitted)), \(Sky.size(week)) this week")
                HStack {
                    Text(first.date.formatted(.dateTime.day().month()))
                    Spacer()
                    Text("Today")
                }
                .font(.caption)
                .foregroundStyle(Sky.subtext)
            } else {
                Text("Nothing freed yet: a move counts once its copy and its original have left this Mac.")
                    .foregroundStyle(Sky.subtext)
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 24)
        .padding(.bottom, 14)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.11)))
    }

    private func figure(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).foregroundStyle(Sky.subtext)
            Text(value).font(Sky.number(36)).foregroundStyle(color).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry
    let line: HistoryLine
    let ruleTitle: (String) -> String
    @State private var expanded = false

    var body: some View {
        let (status, color) = statusLook
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.snappy) { expanded.toggle() } } label: {
                HStack(spacing: 16) {
                    Circle().fill(color).frame(width: 10, height: 10).shadow(color: color, radius: 5)
                        .accessibilityHidden(true)
                    Text(entry.date.formatted(.dateTime.day().month().hour().minute()))
                        .foregroundStyle(Sky.subtext).monospacedDigit()
                        .frame(width: 120, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.title).fontWeight(.semibold).lineLimit(1)
                        Text(line.detail).font(.caption).foregroundStyle(Sky.subtext).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text(status).font(.caption.weight(.semibold)).foregroundStyle(color)
                    Text(Sky.size(line.bytes)).font(Sky.number(16)).monospacedDigit().frame(width: 84, alignment: .trailing)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Sky.subtext)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(expanded ? "Hides the items" : "Shows the items")
            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(entry.items.enumerated()), id: \.offset) { _, item in
                        ItemLine(item: item, ruleTitle: ruleTitle)
                    }
                }
                .padding(.leading, 26)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14))
    }

    private var statusLook: (String, Color) {
        switch line.status {
        case .done: ("Done", Sky.mint)
        case .inProgress: ("In progress", Sky.amber)
        case .partlyDone: ("Partly done", Sky.amber)
        case .failed: ("Failed", Sky.coral)
        }
    }
}

/// One item of a clean or move: what it was, how, and what went wrong if anything did.
private struct ItemLine: View {
    let item: HistoryEntry.ItemRecord
    let ruleTitle: (String) -> String

    var body: some View {
        let partial = item.partial == true
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: item.succeeded ? "checkmark.circle" : partial ? "circle.lefthalf.filled" : "xmark.circle")
                .foregroundStyle(item.succeeded ? Sky.subtext : partial ? Sky.amber : Sky.coral)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.displayName)
                Text([ruleTitle(item.ruleID), item.method, item.path].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Sky.subtext)
                    .lineLimit(1).truncationMode(.middle)
                if let error = item.error {
                    Text(partial ? "Partly done: \(error)" : error)
                        .font(.caption).foregroundStyle(partial ? Sky.amber : Sky.coral)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                ForEach(item.leftBehind ?? [], id: \.self) { left in
                    Text("Left: \(left.path) — \(left.advice)")
                        .font(.caption).foregroundStyle(Sky.subtext)
                        .lineLimit(2).truncationMode(.middle)
                        .textSelection(.enabled)
                }
                if let underlying = item.underlyingError {
                    Text(underlying).font(.caption2.monospaced()).foregroundStyle(Sky.subtext)
                        .lineLimit(3).truncationMode(.tail)
                        .textSelection(.enabled)
                }
            }
            Spacer()
            Text(item.estimatedBytes.map(Sky.size) ?? "").monospacedDigit().foregroundStyle(Sky.subtext)
        }
    }
}

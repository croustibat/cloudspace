import AppKit
import GroundControl
import MajorTomCore
import SwiftUI

/// Move to iCloud / NAS: what hasn't been opened in months, as bubbles sized by space. Click to pick; the panel says
/// what moving each one involves; the existing review sheet does the move.
struct MoveView: View {
    @Environment(GroundControlModel.self) private var model
    @State private var kind: OffloadKind?

    var body: some View {
        Group {
            if model.offloadDestination == nil {
                NoDestinationCard()
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .task { await model.refreshDestinationNow() }
            } else {
                board
            }
        }
    }

    private var board: some View {
        let cloud = model.destinationIsICloud
        let all = model.offloadCandidates.sorted { ($0.size ?? 0) > ($1.size ?? 0) }
        let shown = kind.map { k in all.filter { $0.kind == k } } ?? all
        // ponytail: the 24 biggest are bubbles, the rest a folded list; more bubbles stop being readable.
        let bubbles = Array(shown.prefix(24))
        let rest = Array(shown.dropFirst(24))
        let kinds = OffloadKind.allCases.filter { k in all.contains { $0.kind == k } }
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .lastTextBaseline) {
                    Text(cloud ? "Move to iCloud" : "Move to NAS").font(.system(size: 44, weight: .light, design: .rounded))
                    Spacer()
                    if model.isScanningOffloadCandidates {
                        HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Looking for cold items…") }
                            .foregroundStyle(Sky.subtext)
                    } else {
                        Button { Task { await model.scanOffloadCandidates() } } label: {
                            Label("Rescan", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Sky.cyan)
                    }
                }
                if !model.destinationCheck.isReady { DestinationStrip() }
                if kinds.count > 1 {
                    HStack(spacing: 8) {
                        FilterChip(title: "Everything", selected: kind == nil) { kind = nil }
                        ForEach(kinds, id: \.self) { k in FilterChip(title: k.title, selected: kind == k) { kind = k } }
                    }
                }
                if bubbles.isEmpty {
                    VStack(spacing: 10) {
                        if model.isScanningOffloadCandidates || model.offloadCandidatesState == .idle {
                            ProgressView()
                        } else {
                            Image(systemName: "moon.stars").font(.system(size: 34)).foregroundStyle(Sky.violet)
                                .accessibilityHidden(true)
                            Text("Nothing has sat unopened for months. Nothing to move.").foregroundStyle(Sky.subtext)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 260)
                    .glassCard()
                } else {
                    Text("Things you haven't opened in months. Bigger bubble, more space.").foregroundStyle(Sky.subtext)
                    HStack(alignment: .top, spacing: 18) {
                        BubbleField(candidates: bubbles)
                            .padding(20)
                            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.1)))
                        PickPanel(cloud: cloud).frame(width: 330)
                    }
                    .containerRelativeFrame(.vertical) { height, _ in max(380, height - 300) }
                }
                if !rest.isEmpty { SmallerItems(candidates: rest) }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
        }
        .scrollContentBackground(.hidden)
        .task {
            // Let the sidebar finish its update first, as the old offload view did.
            await Task.yield()
            if model.offloadCandidatesState == .idle { await model.scanOffloadCandidates() } else { await model.refreshDestinationNow() }
        }
    }
}

private struct BubbleField: View {
    @Environment(GroundControlModel.self) private var model
    let candidates: [OffloadCandidate]

    var body: some View {
        GeometryReader { geo in
            let bubbles = BubblePack.layout(candidates.map { Double($0.size ?? 0) }, in: geo.size)
            ForEach(Array(zip(candidates, bubbles)), id: \.0.id) { c, b in
                BubbleView(candidate: c, radius: b.radius, on: model.isOffloadChecked(c)) {
                    model.setOffloadChecked(!model.isOffloadChecked(c), c)
                }
                .position(b.center)
            }
        }
    }
}

private struct BubbleView: View {
    @Environment(GroundControlModel.self) private var model
    let candidate: OffloadCandidate
    let radius: CGFloat
    let on: Bool
    let toggle: () -> Void

    var body: some View {
        let c = candidate
        let big = radius > 58
        let fill = on
            ? RadialGradient(colors: [Color(hex: 0xD9F7FF), Sky.cyan, Color(hex: 0x2B7FD6)], center: UnitPoint(x: 0.32, y: 0.28),
                             startRadius: 0, endRadius: radius * 1.5)
            : RadialGradient(colors: [.white.opacity(0.22), .white.opacity(0.07), .white.opacity(0.03)],
                             center: UnitPoint(x: 0.32, y: 0.28), startRadius: 0, endRadius: radius * 1.5)
        Button(action: toggle) {
            ZStack {
                Circle().fill(fill)
                Circle().strokeBorder(on ? Color(hex: 0xD9F7FF) : .white.opacity(0.18))
                VStack(spacing: 2) {
                    if radius > 30 {
                        Text(c.path.lastPathComponent)
                            .font(.system(size: big ? 13 : 11, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Text(Sky.size(c.size ?? 0)).font(Sky.number(big ? 19 : 12)).monospacedDigit()
                    if big, let used = c.lastUsed {
                        Text(unused(since: used, kind: c.kind)).font(.system(size: 11))
                            .foregroundStyle(on ? Sky.ink.opacity(0.7) : Sky.subtext)
                    }
                }
                .foregroundStyle(on ? Sky.ink : Sky.text)
                .frame(width: radius * 1.55)
            }
            .frame(width: radius * 2, height: radius * 2)
            .shadow(color: on ? Sky.cyan.opacity(0.55) : .clear, radius: 18)
            .overlay {
                if !c.warnings.isEmpty {
                    Circle().fill(Sky.amber).frame(width: 9, height: 9).shadow(color: Sky.amber, radius: 5)
                        .offset(x: radius * 0.68, y: -radius * 0.68)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("\(c.displayName) · \(tildePath(c.path, model))")
        .accessibilityLabel("\(c.path.lastPathComponent), \(Sky.size(c.size ?? 0))")
        .accessibilityValue(on ? "Picked" : "Not picked")
        .contextMenu { RevealMenu(url: c.path) }
    }
}

/// What's picked, what moving each involves, and the move button.
private struct PickPanel: View {
    @Environment(GroundControlModel.self) private var model
    let cloud: Bool

    var body: some View {
        let picked = model.checkedOffloadCandidates
        let bytes = picked.reduce(Int64(0)) { $0 + ($1.size ?? 0) }
        VStack(alignment: .leading, spacing: 12) {
            Text(picked.isEmpty ? "Nothing picked yet" : "Picked to move").foregroundStyle(Sky.subtext)
            Text(Sky.size(bytes)).font(Sky.number(40)).monospacedDigit()
            if picked.isEmpty {
                Text("Click a bubble to pick it. Moving works like this:").foregroundStyle(Sky.subtext)
                Step(n: 1, text: "Copied to \(cloud ? "iCloud Drive" : "the NAS"), then the copy is checked.")
                Step(n: 2, text: "Only then the original goes to the Trash.")
                Step(n: 3, text: cloud ? "Once macOS has uploaded it, CloudSpace frees the copy on this Mac."
                                       : "It stays on the NAS; restore it any time.")
            } else {
                ScrollView {
                    VStack(spacing: 10) { ForEach(picked) { PickRow(candidate: $0) } }
                }
                .scrollIndicators(.automatic)
            }
            Spacer(minLength: 0)
            Button { Task { await model.reviewOffload() } } label: {
                Text(picked.isEmpty ? "Pick something"
                     : "Move \(picked.count) to \(cloud ? "iCloud" : "the NAS")…").frame(maxWidth: .infinity)
            }
            .buttonStyle(BrightButtonStyle())
            .disabled(picked.isEmpty || model.offloadSession != nil)
            .help("Opens the review; nothing moves before you confirm")
        }
        .glassCard()
    }
}

private struct Step: View {
    let n: Int
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").font(.caption.weight(.bold)).foregroundStyle(Sky.ink)
                .frame(width: 20, height: 20).background(Sky.cyan, in: Circle())
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PickRow: View {
    @Environment(GroundControlModel.self) private var model
    let candidate: OffloadCandidate

    var body: some View {
        let c = candidate
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(c.path.lastPathComponent).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                Text(Sky.size(c.size ?? 0)).monospacedDigit()
                Button { model.setOffloadChecked(false, c) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Sky.subtext)
                    .accessibilityLabel("Unpick \(c.path.lastPathComponent)")
            }
            Text(tildePath(c.path.deletingLastPathComponent(), model)).font(.caption).foregroundStyle(Sky.subtext)
                .lineLimit(1).truncationMode(.middle)
            if let used = c.lastUsed {
                Text(unused(since: used, kind: c.kind)).font(.caption).foregroundStyle(Sky.subtext)
            }
            ForEach(c.warnings, id: \.self) { w in
                Text("\(w). It goes into the copy too.").font(.caption).foregroundStyle(Sky.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if c.shouldHibernateFirst {
                Button("Remove \(Sky.size(c.strippableBytes)) of build output first…") {
                    Task { await model.hibernateBeforeOffload(c) }
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.18)))
                .help("Dependencies and build output (\(c.strippableDirs.prefix(3).joined(separator: ", "))) would be copied too; hibernating first leaves them out")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .contextMenu { RevealMenu(url: c.path) }
    }
}

/// Everything past the bubbles, folded away by default.
private struct SmallerItems: View {
    @Environment(GroundControlModel.self) private var model
    let candidates: [OffloadCandidate]
    @State private var open = false

    var body: some View {
        let bytes = candidates.reduce(Int64(0)) { $0 + ($1.size ?? 0) }
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(.easeOut(duration: 0.15)) { open.toggle() }
            } label: {
                Label("\(candidates.count) smaller item\(candidates.count == 1 ? "" : "s") · \(Sky.size(bytes))",
                      systemImage: open ? "chevron.down" : "chevron.right")
                    .foregroundStyle(Sky.subtext)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ForEach(candidates) { c in
                    let on = model.isOffloadChecked(c)
                    Button { model.setOffloadChecked(!on, c) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(Sky.cyan)
                            Text(c.path.lastPathComponent).lineLimit(1)
                            Text(tildePath(c.path.deletingLastPathComponent(), model)).font(.caption)
                                .foregroundStyle(Sky.subtext).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 8)
                            if !c.warnings.isEmpty {
                                Circle().fill(Sky.amber).frame(width: 7, height: 7).help(c.warnings.joined(separator: "\n"))
                            }
                            Text(Sky.size(c.size ?? 0)).fontWeight(.semibold).monospacedDigit()
                        }
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(on ? "Picked" : "Not picked")
                    .contextMenu { RevealMenu(url: c.path) }
                }
            }
        }
        .glassCard(padding: 16, radius: 20)
    }
}

/// Shown when the destination is set but can't be used right now.
private struct DestinationStrip: View {
    @Environment(GroundControlModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let check = model.destinationCheck
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Sky.amber).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(model.destinationName) isn't available").fontWeight(.semibold)
                Text(check.message.isEmpty ? "Checking…" : check.message).foregroundStyle(Sky.subtext).lineLimit(2)
            }
            Spacer()
            if !model.destinationIsICloud {
                Button("Open Finder") {
                    // Connecting is the user's call (Finder → Go → Connect to Server, ⌘K); CloudSpace never mounts anything.
                    NSWorkspace.shared.open(URL(filePath: "/System/Library/CoreServices/Finder.app"))
                }
            }
            Button("Check Again") { model.refreshDestination() }
            Button("Settings…") { openSettings() }
        }
        .padding(14)
        .background(Sky.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Sky.amber.opacity(0.3)))
    }
}

private struct NoDestinationCard: View {
    @Environment(GroundControlModel.self) private var model

    var body: some View {
        VStack(spacing: 16) {
            GlyphTile(systemImage: "icloud.and.arrow.up.fill", colors: [Color(hex: 0x9BE7FF), Color(hex: 0x4C7DFF)], size: 64)
            Text("Choose where to move things").font(.system(size: 24, weight: .semibold, design: .rounded))
            Text("CloudSpace copies what you haven't opened in months to a folder in iCloud Drive or on a NAS, checks the copy, and only then moves the original to the Trash. For a NAS, connect it in Finder first (Go → Connect to Server, ⌘K).")
                .multilineTextAlignment(.center)
                .foregroundStyle(Sky.subtext)
                .frame(maxWidth: 520)
            Button { FolderPickers.chooseNASFolder(model) } label: { Text("Choose a Folder…") }
                .buttonStyle(BrightButtonStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassCard(padding: 40)
    }
}

private struct RevealMenu: View {
    let url: URL

    var body: some View {
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        Button("Copy Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url.path, forType: .string)
        }
    }
}

@MainActor private func tildePath(_ url: URL, _ model: GroundControlModel) -> String {
    url.path.replacingOccurrences(of: model.environment.context.home.path, with: "~")
}

/// "8 months asleep" for projects, "unopened for 8 months" for the rest.
private func unused(since date: Date, kind: OffloadKind) -> String {
    let months = max(1, Calendar.current.dateComponents([.month], from: date, to: .now).month ?? 0)
    let span = months >= 12 ? "\(months / 12) year\(months >= 24 ? "s" : "")" : "\(months) month\(months == 1 ? "" : "s")"
    return kind == .project ? "\(span) asleep" : "unopened for \(span)"
}

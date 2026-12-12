import AppKit
import GroundControl
import MajorTomCore
import SwiftUI

/// In iCloud / On the NAS: where the space of everything moved is right now, the one next step, and each item.
struct CloudView: View {
    @Environment(GroundControlModel.self) private var model
    let select: (SidebarSelection) -> Void

    var body: some View {
        let cloud = model.destinationIsICloud || model.destinationCheck == .notSet
        let s = model.spaceSummary
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .lastTextBaseline) {
                    Text(cloud ? "In iCloud" : "On the NAS").font(.system(size: 44, weight: .light, design: .rounded))
                    Spacer()
                    Text("Where the space of everything you moved is, right now.").foregroundStyle(Sky.subtext)
                }
                if model.offloadDestination != nil, !model.destinationCheck.isReady { DestinationStrip() }
                if !model.incompleteCopies.isEmpty { IncompleteCopiesStrip() }
                if model.offloadRecords.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: cloud ? "icloud" : "externaldrive").font(.system(size: 40)).foregroundStyle(Sky.cyan)
                            .accessibilityHidden(true)
                        Text("Nothing moved yet").font(.title3.weight(.semibold))
                        Text("What you move off this Mac shows up here, with where its space is and a way back.")
                            .foregroundStyle(Sky.subtext)
                        Button("Choose What to Move") { select(.offload) }.buttonStyle(BrightButtonStyle())
                    }
                    .frame(maxWidth: .infinity, minHeight: 300)
                    .glassCard()
                } else {
                    Journey(summary: s, cloud: cloud, stations: stations)
                        .frame(height: 270)
                        .padding(.horizontal, 20)
                        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.1)))
                    NextStep(summary: s, cloud: cloud)
                    if let message = model.offloadMessage {
                        Text(message).foregroundStyle(Sky.subtext).textSelection(.enabled)
                    }
                    LazyVStack(spacing: 8) {
                        ForEach(model.offloadRecords.sorted { $0.manifest.createdAt > $1.manifest.createdAt }) { record in
                            RecordRow(record: record, cloud: cloud, reachable: model.reachableOffloads.contains(record.id))
                        }
                    }
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
        }
        .scrollContentBackground(.hidden)
        .task {
            await Task.yield()
            await model.refreshDestinationNow()
        }
    }

    /// Uploading, and uploaded but still here (iCloud only).
    private var stations: (uploading: Int, uploadedHere: Int, cloudOnly: Int) {
        let results = model.evictionPreview?.results ?? []
        return (results.filter { $0.status == .notUploaded }.count,
                results.filter { $0.status == .wouldEvict }.count,
                results.filter { $0.status == .alreadyEvicted || $0.status == .evicted }.count)
    }
}

/// This Mac on the left, the cloud (or NAS) on the right, an arc between with the steps an item goes through.
private struct Journey: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let summary: SpaceSummary
    let cloud: Bool
    let stations: (uploading: Int, uploadedHere: Int, cloudOnly: Int)

    var body: some View {
        let onMac = summary.localCopyBytes + summary.originalsBytes
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let from = CGPoint(x: w * 0.23, y: h * 0.70), control = CGPoint(x: w * 0.5, y: h * 0.12)
            let to = CGPoint(x: w * 0.77, y: h * 0.66)
            let arc = Path { p in p.move(to: from); p.addQuadCurve(to: to, control: control) }
            ZStack {
                arc.stroke(LinearGradient(colors: [Sky.amber, Sky.cyan], startPoint: .leading, endPoint: .trailing),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 9]))
                if stations.uploading > 0, !reduceMotion {
                    TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                        Canvas { ctx, _ in
                            let time = context.date.timeIntervalSinceReferenceDate
                            for (offset, r) in [(0.0, 6.0), (0.35, 4.0), (0.65, 5.0)] {
                                let t = (time / 2.6 + offset).truncatingRemainder(dividingBy: 1)
                                let p = point(t, from, control, to)
                                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                                         with: .color(Sky.cyan))
                            }
                        }
                    }
                }
                Column(value: Sky.size(onMac), label: "still on this Mac", color: onMac > 0 ? Sky.amber : Sky.mint)
                    .position(x: w * 0.15, y: 40)
                Column(value: Sky.size(summary.moved), label: "freed so far", color: Sky.mint)
                    .position(x: w * 0.5, y: 32)
                Column(value: Sky.size(summary.cloudBytes), label: cloud ? "in iCloud Drive" : "on the NAS", color: Sky.text)
                    .position(x: w * 0.87, y: 40)
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 86, weight: .light))
                    .foregroundStyle(LinearGradient(colors: [Color(hex: 0xE9FFF6), Color(hex: 0x7CD8F0)],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
                    .position(x: w * 0.15, y: h * 0.66)
                Text(summary.originalsCount > 0
                     ? "\(summary.originalsCount) original\(summary.originalsCount == 1 ? "" : "s") in the Trash (\(Sky.size(summary.originalsBytes)))"
                     : "No originals left in the Trash")
                    .font(.caption)
                    .foregroundStyle(summary.originalsCount > 0 ? Sky.amber : Sky.subtext)
                    .position(x: w * 0.15, y: h * 0.92)
                ZStack {
                    Image(systemName: cloud ? "icloud.fill" : "externaldrive.fill")
                        .font(.system(size: 110))
                        .foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0x8FDFFF)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Color(hex: 0x8FDFFF).opacity(0.5), radius: 18)
                    VStack(spacing: 0) {
                        Text("\(cloud ? stations.cloudOnly : summary.cloudCount)").font(Sky.number(24, weight: .semibold))
                        Text(cloud ? "only in iCloud" : "on the NAS").font(.system(size: 10))
                    }
                    .foregroundStyle(cloud ? Sky.ink : Sky.text)
                    .offset(y: cloud ? 10 : 58)
                }
                .position(x: w * 0.85, y: h * 0.68)
                if cloud {
                    Station(count: stations.uploading, label: "Uploading", color: Sky.cyan)
                        .position(point(0.3, from, control, to))
                    Station(count: stations.uploadedHere, label: "Uploaded, copy still here", color: Sky.amber)
                        .position(point(0.62, from, control, to))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Sky.size(onMac)) still on this Mac, \(Sky.size(summary.moved)) freed so far, \(Sky.size(summary.cloudBytes)) \(cloud ? "in iCloud Drive" : "on the NAS")"
            + (cloud ? ", \(stations.uploading) uploading, \(stations.uploadedHere) uploaded with a copy still here" : ""))
    }

    private func point(_ t: Double, _ a: CGPoint, _ c: CGPoint, _ b: CGPoint) -> CGPoint {
        let u = 1 - t
        return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x, y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
    }
}

private struct Column: View {
    let value: String
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(Sky.number(28)).foregroundStyle(color).monospacedDigit()
            Text(label).font(.system(size: 13)).foregroundStyle(Sky.subtext)
        }
        .fixedSize()
    }
}

private struct Station: View {
    let count: Int
    let label: String
    let color: Color

    var body: some View {
        let on = count > 0
        VStack(spacing: 6) {
            Text("\(count)")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(on ? Sky.ink : Sky.subtext)
                .frame(width: 30, height: 30)
                .background(on ? color : Color(hex: 0x1B1F4E), in: Circle())
                .overlay(Circle().strokeBorder(on ? color : .white.opacity(0.25), lineWidth: 2))
                .shadow(color: on ? color.opacity(0.8) : .clear, radius: 10)
            Text(label).font(.system(size: 12)).foregroundStyle(Color(hex: 0xD5D8F5)).fixedSize()
        }
        .offset(y: 14)
    }
}

/// The one thing to do next, in order: wait for the upload, free the local copies, delete the originals.
private struct NextStep: View {
    @Environment(GroundControlModel.self) private var model
    let summary: SpaceSummary
    let cloud: Bool
    @State private var confirmDelete = false

    var body: some View {
        let evictable = model.evictionPreview?.evictableBytes ?? 0
        let deletable = model.deletableOriginals
        let deletableBytes = deletable.reduce(Int64(0)) { $0 + $1.manifest.contentBytes }
        let uploadingBytes = (model.evictionPreview?.results ?? []).filter { $0.status == .notUploaded }
            .reduce(Int64(0)) { $0 + $1.localBytes }
        HStack(spacing: 16) {
            if summary.uploadingCount > 0 {
                card(Sky.cyan, "iCloud is uploading \(Sky.size(uploadingBytes))",
                     "Nothing to do. The copies stay on this Mac until the upload ends.")
                Button("Check Again") { Task { await model.refreshEvictionPreview() } }.buttonStyle(.plain)
                    .foregroundStyle(Sky.cyan)
            } else if evictable > 0 {
                card(Sky.amber, "\(Sky.size(evictable)) is safe in iCloud, but still on this Mac",
                     "Freeing removes only the local copy. It downloads again if you restore.")
                Button("Free \(Sky.size(evictable))") { Task { await model.freeLocalCopies() } }.buttonStyle(BrightButtonStyle())
            } else if !deletable.isEmpty {
                card(Sky.amber, "The originals wait in the Trash (\(Sky.size(deletableBytes)))",
                     "Only these items are deleted, not the rest of your Trash. Each one is checked against its copy first.")
                Button("Delete Originals…") { confirmDelete = true }.buttonStyle(BrightButtonStyle())
            } else if summary.originalsCount > 0 {
                card(Sky.amber, "\(Sky.size(summary.originalsBytes)) of originals are still on this Mac",
                     cloud ? "They can be deleted once iCloud has their copy. Check again in a moment."
                           : "They can be deleted once the NAS is reachable.")
                Button("Check Again") { model.refreshDestination() }.buttonStyle(.plain).foregroundStyle(Sky.cyan)
            } else {
                card(Sky.mint, "All done",
                     cloud ? "Everything you moved is only in iCloud. 0 bytes left on this Mac."
                           : "Everything you moved is on the NAS. Nothing of it is left on this Mac.")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.11)))
        .confirmationDialog("Delete \(deletable.count) original\(deletable.count == 1 ? "" : "s") from the Trash?",
                            isPresented: $confirmDelete) {
            Button("Delete \(deletable.count) from the Trash (\(Sky.size(deletableBytes)))", role: .destructive) {
                Task { await model.deleteOffloadedOriginals() }
            }
        } message: {
            let names = deletable.prefix(8).map { URL(filePath: $0.manifest.sourcePath).lastPathComponent }
            Text(names.joined(separator: ", ") + (deletable.count > 8 ? " and \(deletable.count - 8) more" : "")
                 + ".\n\nThis can't be undone. Their copies stay \(cloud ? "in iCloud Drive" : "on the NAS"); the rest of the Trash isn't touched.")
        }
    }

    private func card(_ color: Color, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Circle().fill(color).frame(width: 12, height: 12).shadow(color: color, radius: 6).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(detail).foregroundStyle(Sky.subtext)
            }
            Spacer(minLength: 8)
        }
    }
}

private struct RecordRow: View {
    @Environment(GroundControlModel.self) private var model
    let record: OffloadRecord
    let cloud: Bool
    let reachable: Bool

    var body: some View {
        let m = record.manifest
        let source = URL(filePath: m.sourcePath)
        let (status, color) = pill
        HStack(spacing: 14) {
            Image(systemName: m.kind.symbol).foregroundStyle(Sky.subtext).frame(width: 20).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(source.lastPathComponent).fontWeight(.semibold).lineLimit(1)
                Text("\(tilde(source.deletingLastPathComponent().path)) · moved \(m.createdAt.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption).foregroundStyle(Sky.subtext).lineLimit(1).truncationMode(.middle)
                if case .kept(let why) = record.original {
                    Text("Original kept: \(why)").font(.caption).foregroundStyle(Sky.amber).lineLimit(2)
                }
                ForEach(record.restores, id: \.self) { r in
                    Text("Restored to \(tilde(r.path)) \(r.date.formatted(.relative(presentation: .named)))")
                        .font(.caption).foregroundStyle(Sky.mint)
                }
            }
            Spacer(minLength: 8)
            if let here = localNote {
                Text(here).font(.caption).foregroundStyle(Sky.amber)
            }
            Text(status).font(.caption.weight(.semibold)).foregroundStyle(Sky.ink)
                .padding(.horizontal, 11).padding(.vertical, 4)
                .background(color, in: RoundedRectangle(cornerRadius: 10))
            Text(Sky.size(m.payloadBytes)).fontWeight(.semibold).monospacedDigit().frame(width: 76, alignment: .trailing)
            HStack(spacing: 6) {
                Button("Restore") { Task { await model.reviewRestore(record) } }
                Menu {
                    Button("Restore To…") { chooseFolder() }
                    Button("Show Archive in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: m.payloadPath)]) }
                        .disabled(!reachable)
                    Button("Copy Restore Command") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(m.restoreCommand, forType: .string)
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
            }
            .controlSize(.small)
            .disabled(!reachable || model.restoreSession != nil)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14))
        .help(reachable ? m.archivePath : "Archive not reachable: \(m.archivePath)")
    }

    private var result: EvictionResult.Status? {
        model.evictionPreview?.results.first { $0.id == record.id }?.status
    }

    private var pill: (String, Color) {
        switch result {
        case .notUploaded?: ("Uploading", Sky.cyan)
        case .wouldEvict?: ("Uploaded", Sky.amber)
        case .evicted?, .alreadyEvicted?: ("In iCloud", Sky.mint)
        case .missing?: ("Not found", Sky.coral)
        case .failed?: ("Problem", Sky.coral)
        default: reachable ? (cloud ? "In iCloud" : "On the NAS", Sky.mint) : ("Not reachable", Sky.coral)
        }
    }

    private var localNote: String? {
        if record.originalInTrash { return "original in the Trash" }
        if result == .notUploaded || result == .wouldEvict { return "copy still on this Mac" }
        return nil
    }

    private func tilde(_ path: String) -> String {
        path.replacingOccurrences(of: model.environment.context.home.path, with: "~")
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = model.environment.context.home
        panel.prompt = "Restore Here"
        panel.message = "CloudSpace restores “\(URL(filePath: record.manifest.sourcePath).lastPathComponent)” into this folder. It never overwrites anything."
        if panel.runModal() == .OK, let url = panel.url { Task { await model.reviewRestore(record, into: url) } }
    }
}

/// Copies an interrupted offload left at the destination (their originals were never touched).
private struct IncompleteCopiesStrip: View {
    @Environment(GroundControlModel.self) private var model
    @State private var confirm = false

    var body: some View {
        let n = model.incompleteCopies.count
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Sky.amber).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(n) incomplete cop\(n == 1 ? "y" : "ies") at the destination").fontWeight(.semibold)
                Text("Left by an interrupted move (folders ending in “.partial”). Their originals were never touched.")
                    .foregroundStyle(Sky.subtext)
            }
            Spacer()
            Button("Remove…") { confirm = true }
        }
        .padding(14)
        .background(Sky.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Sky.amber.opacity(0.3)))
        .confirmationDialog("Remove the incomplete copies from the destination?", isPresented: $confirm) {
            Button("Remove \(n) Incomplete Cop\(n == 1 ? "y" : "ies")", role: .destructive) {
                Task { await model.removeIncompleteCopies() }
            }
        } message: {
            Text(model.incompleteCopies.map(\.path).joined(separator: "\n"))
        }
    }
}

extension OffloadKind {
    var symbol: String {
        switch self {
        case .project: "folder"
        case .xcodeArchive: "archivebox"
        case .file: "doc"
        }
    }
}

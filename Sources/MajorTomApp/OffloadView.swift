import AppKit
import GroundControl
import MajorTomCore
import SwiftUI

/// Is the NAS there? Shown on top of both offload views.
struct DestinationBanner: View {
    @Environment(GroundControlModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let check = model.destinationCheck
        HStack(spacing: 10) {
            Image(systemName: check.isReady ? (model.destinationIsICloud ? "icloud.fill" : "externaldrive.connected.to.line.below.fill") : "externaldrive.badge.xmark")
                .font(.title3)
                .foregroundStyle(check.isReady ? .green : .orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(check.isReady ? "\(model.destinationIsICloud ? "iCloud Drive" : "NAS") ready — \(model.offloadDestination?.path ?? "")"
                     : check == .notSet ? "No destination chosen" : "Destination not available")
                    .fontWeight(.semibold)
                // No fixedSize here: above a List it inflates the window's content height (drawn off-window).
                Text(check.isReady ? check.message : check.message.isEmpty ? "Checking…" : check.message)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            Spacer()
            if check == .notSet {
                Button("Choose Destination…") { FolderPickers.chooseNASFolder(model) }
            } else if !check.isReady {
                Button("Open Finder") {
                    // Connecting is the user's call (Finder → Go → Connect to Server, ⌘K); CloudSpace never mounts anything.
                    NSWorkspace.shared.open(URL(filePath: "/System/Library/CoreServices/Finder.app"))
                }
                .help("Connect the share in Finder with Go → Connect to Server (⌘K), then Check Again")
            }
            Button("Check Again") { model.refreshDestination() }
            Button("Settings…") { openSettings() }
        }
        .font(.callout)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background((check.isReady ? Color.green : Color.orange).opacity(0.10))
    }
}

/// Everything offloaded: where it is on the NAS, what happened to the original, restore.
struct OffloadedView: View {
    @Environment(GroundControlModel.self) private var model
    @State private var confirmRemovePartials = false

    var body: some View {
        VStack(spacing: 0) {
            DestinationBanner()
            Divider()
            if !model.incompleteCopies.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(model.incompleteCopies.count) incomplete cop\(model.incompleteCopies.count == 1 ? "y" : "ies") at the destination")
                            .fontWeight(.semibold)
                        Text("Left by an interrupted offload (folders ending in “.partial”). Their originals were never touched.")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Remove…") { confirmRemovePartials = true }
                }
                .font(.callout)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.orange.opacity(0.08))
                Divider()
            }
            if model.destinationIsICloud, let preview = model.evictionPreview,
               preview.evictableBytes > 0 || preview.waitingForUpload > 0 {
                HStack(spacing: 10) {
                    Image(systemName: "icloud.and.arrow.up").foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(preview.evictableBytes > 0
                             ? "\(ByteFormat.string(preview.evictableBytes)) of uploaded archives still on this Mac"
                             : "Waiting for iCloud to finish uploading")
                            .fontWeight(.semibold)
                        Text(preview.waitingForUpload > 0
                             ? "\(preview.waitingForUpload) archive\(preview.waitingForUpload == 1 ? " is" : "s are") still uploading and stay\(preview.waitingForUpload == 1 ? "s" : "") here until macOS reports the upload done. Freeing removes only the local copy; the archive stays in iCloud Drive."
                             : "Freeing removes only the local copy; the archive stays in iCloud Drive and downloads again when you restore it.")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Check Again") { Task { await model.refreshEvictionPreview() } }
                    Button("Free Local Copies") { Task { await model.freeLocalCopies() } }
                        .disabled(preview.evictableBytes == 0)
                }
                .font(.callout)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.blue.opacity(0.08))
                Divider()
            }
            if let message = model.offloadMessage {
                Text(message).font(.callout).foregroundStyle(.secondary).padding(.vertical, 6)
            }
            List(model.offloadRecords) { record in
                OffloadedRow(record: record, reachable: model.reachableOffloads.contains(record.id))
            }
            .listStyle(.inset)
            .overlay {
                if model.offloadRecords.isEmpty {
                    ContentUnavailableView("Nothing offloaded yet", systemImage: "externaldrive",
                                           description: Text("Things you offload show up here, ready to restore."))
                }
            }
        }
        .task {
            await Task.yield()
            await model.refreshDestinationNow()
        }
        .confirmationDialog("Remove the incomplete copies from the destination?", isPresented: $confirmRemovePartials) {
            Button("Remove \(model.incompleteCopies.count) Incomplete Cop\(model.incompleteCopies.count == 1 ? "y" : "ies")", role: .destructive) {
                Task { await model.removeIncompleteCopies() }
            }
        } message: {
            Text(model.incompleteCopies.map { $0.path }.joined(separator: "\n"))
        }
    }
}

private struct OffloadedRow: View {
    @Environment(GroundControlModel.self) private var model
    let record: OffloadRecord
    let reachable: Bool

    var body: some View {
        let m = record.manifest
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: m.kind.symbol).font(.title3).foregroundStyle(.secondary).frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(m.displayName).fontWeight(.medium)
                    Text(m.kind.title.lowercased()).font(.caption).foregroundStyle(.secondary)
                }
                Text("From \(m.sourcePath.replacingOccurrences(of: model.environment.context.home.path, with: "~"))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Text("Archive: \(m.archivePath)").font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                Text("\(m.fileCount) files · \(m.format == .tar ? "one tar archive" : "plain copy") · verified \(m.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
                originalLine
                ForEach(record.restores, id: \.self) { r in
                    Label("Restored to \(r.path.replacingOccurrences(of: model.environment.context.home.path, with: "~")) \(r.date.formatted(.relative(presentation: .named)))",
                          systemImage: "arrow.uturn.backward.circle")
                        .font(.caption).foregroundStyle(.green)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Text(ByteFormat.string(m.payloadBytes)).monospacedDigit()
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
                if !reachable {
                    Text("Archive not reachable").font(.caption).foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var originalLine: some View {
        switch record.original {
        case .trashed(let date):
            Label("Original moved to the Trash \(date.formatted(.relative(presentation: .named))) — empty the Trash to free the space",
                  systemImage: "trash").font(.caption).foregroundStyle(.secondary)
        case .kept(let why):
            Label("Original kept: \(why)", systemImage: "info.circle").font(.caption).foregroundStyle(.orange)
                .lineLimit(3)
        }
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

extension OffloadKind {
    var symbol: String {
        switch self {
        case .project: "folder"
        case .xcodeArchive: "archivebox"
        case .file: "doc"
        }
    }
}

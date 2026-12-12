import Foundation

extension OffloadRecord {
    /// The original still takes space on this Mac: still in the Trash, or back where it came from (put back or
    /// restored). Offloads made before the Trash location was recorded only count when back in place.
    public var originalStillHere: Bool {
        switch original {
        case .kept: return true
        case .deleted: return Self.present(manifest.sourcePath)
        case .trashed: return trashedPath.map(Self.present) == true || Self.present(manifest.sourcePath)
        }
    }

    /// Its original sits in the Trash where this app put it.
    public var originalInTrash: Bool {
        guard case .trashed = original, let trashedPath else { return false }
        return Self.present(trashedPath)
    }

    /// lstat says it's there, or can't tell (no Full Disk Access to look in the Trash): assume it's there.
    static func present(_ path: String) -> Bool {
        var st = stat()
        return lstat(path, &st) == 0 || errno != ENOENT
    }
}

/// What happened to one original asked to be deleted from the Trash.
public struct OriginalDeletion: Sendable {
    public enum Status: Sendable, Equatable {
        case deleted
        /// Not in the Trash any more and not back in place: the Trash was emptied. Recorded, nothing removed.
        case alreadyGone
        /// One of the checks failed; nothing was removed.
        case refused(String)
        case failed(String)
    }

    public var record: OffloadRecord
    public var status: Status
}

extension OffloadEngine {
    /// Deletes from the Trash originals this app put there after offloading them, so the space comes back without
    /// emptying the rest of the Trash. The one exception to "originals only ever go to the Trash" (CLAUDE.md rule 4),
    /// asked for by the user and confirmed per call. Each original is deleted only if:
    /// - its place in the Trash was recorded when it was trashed, and it is still directly in that Trash;
    /// - its copy is confirmed: the archive is where the manifest says and, in iCloud Drive, macOS reports it uploaded;
    /// - the item in the Trash is the one that was copied: same files, folders and links with the same sizes as the
    ///   local manifest (Finder's `.DS_Store` files aside).
    /// Removal goes through `FileRemover.delete` (`TreeRemover`: no symlink followed, no volume crossed). Freed space
    /// is measured and logged in History.
    public func deleteTrashedOriginals(_ records: [OffloadRecord]) -> (results: [OriginalDeletion], reclaimedBytes: Int64) {
        let before = VolumeInfo.availableBytes(at: context.home) ?? 0
        var results: [OriginalDeletion] = []
        for var record in records {
            var status: OriginalDeletion.Status
            do {
                let url = try checkTrashedOriginal(record)
                if let url {
                    let removal = remover.delete(url, keepingFolder: false)
                    status = removal.isComplete && removal.rootRemoved ? .deleted
                        : .failed(removal.leftBehind.first.map { "\($0.path): \($0.advice)" } ?? "partly removed")
                } else {
                    status = .alreadyGone
                }
            } catch let refusal as Refusal {
                status = .refused(refusal.why)
            } catch {
                status = .failed((error as? OffloadError)?.description ?? error.localizedDescription)
            }
            if status == .deleted || status == .alreadyGone {
                record.original = .deleted(Date())
                try? store.save(record)
            }
            results.append(OriginalDeletion(record: record, status: status))
        }
        let reclaimed = (VolumeInfo.availableBytes(at: context.home) ?? 0) - before
        appendDeletionHistory(results, reclaimed: reclaimed)
        return (results, reclaimed)
    }

    private struct Refusal: Error { let why: String }

    /// The original's URL in the Trash once every check passes; nil when it's already gone. Throws `Refusal`
    /// when a check fails.
    func checkTrashedOriginal(_ record: OffloadRecord) throws -> URL? {
        guard case .trashed = record.original, let path = record.trashedPath else {
            throw Refusal(why: "its place in the Trash wasn't recorded")
        }
        let url = URL(filePath: path)
        guard remover.isInTrash(url) else { throw Refusal(why: "it isn't directly in the Trash") }
        var st = stat()
        if lstat(path, &st) != 0 {
            guard errno == ENOENT else { throw Refusal(why: "can't look in the Trash (Full Disk Access?)") }
            if OffloadRecord.present(record.manifest.sourcePath) { throw Refusal(why: "it was put back") }
            return nil
        }
        // The copy.
        let payload = URL(filePath: record.manifest.payloadPath)
        guard FS.exists(payload) else {
            throw Refusal(why: "its copy isn't reachable")
        }
        guard let volume = probe.status(of: URL(filePath: record.manifest.archivePath, directoryHint: .isDirectory)) else {
            throw Refusal(why: "its destination isn't available")
        }
        if volume.isICloud, cloud.state(of: payload)?.isUploaded != true {
            throw Refusal(why: "iCloud hasn't finished uploading its copy")
        }
        // The item itself.
        guard let full = store.manifest(id: record.id), !full.entries.isEmpty else {
            throw Refusal(why: "no local manifest to check it against")
        }
        let walk = try SourceTree.walk(url)
        let found = Set(walk.nodes.compactMap { Self.fingerprint(path: $0.rel, kind: $0.type, size: $0.size) })
        let copied = Set(full.entries.compactMap { Self.fingerprint(path: $0.path, kind: $0.kind, size: $0.size) })
        guard found == copied else { throw Refusal(why: "what's in the Trash doesn't match what was copied") }
        return url
    }

    /// Path, kind and (for files and links) size; nil for Finder's `.DS_Store`, which it may add while browsing.
    private static func fingerprint(path: String, kind: OffloadEntry.Kind, size: Int64) -> String? {
        if (path as NSString).lastPathComponent == ".DS_Store" { return nil }
        return "\(kind.rawValue)\t\(kind == .directory ? 0 : size)\t\(path)"
    }

    private func appendDeletionHistory(_ results: [OriginalDeletion], reclaimed: Int64) {
        let attempted = results.filter { r in
            if r.status == .deleted { return true }
            if case .failed = r.status { return true }
            return false
        }
        guard !attempted.isEmpty else { return }
        let items = attempted.map { r -> HistoryEntry.ItemRecord in
            var error: String?
            if case .failed(let e) = r.status { error = e }
            return HistoryEntry.ItemRecord(ruleID: "offload:delete-originals", itemID: r.record.id.uuidString,
                                           displayName: r.record.manifest.displayName, path: r.record.trashedPath ?? "",
                                           method: "delete the original from the Trash (copy confirmed)",
                                           estimatedBytes: r.record.manifest.contentBytes, succeeded: r.status == .deleted,
                                           error: error)
        }
        let estimate = attempted.filter { $0.status == .deleted }.reduce(Int64(0)) { $0 + $1.record.manifest.contentBytes }
        try? history.append(HistoryEntry(id: UUID(), date: Date(), ruleIDs: ["offload:delete-originals"], items: items,
                                         estimatedBytes: estimate, reclaimedBytes: reclaimed))
    }
}

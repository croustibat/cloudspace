import Foundation
import MajorTomCore

/// One History row: what happened, in words, with a size that is never negative.
public struct HistoryLine: Sendable, Equatable {
    public enum Status: Sendable, Equatable {
        case done
        /// A move whose copy or original still takes space on this Mac.
        case inProgress
        case partlyDone
        case failed
    }

    public var title: String
    public var detail: String
    public var status: Status
    public var bytes: Int64

    /// - Parameters:
    ///   - ruleTitle: a clean rule's title from its id.
    ///   - destination: "iCloud" or "the NAS", for moves.
    ///   - stillHere: standardized source paths of offloads whose copy or original is still on this Mac.
    public static func make(_ entry: HistoryEntry, ruleTitle: (String) -> String, destination: String,
                            stillHere: Set<String>) -> HistoryLine {
        let ok = entry.items.filter(\.succeeded)
        let n = ok.count
        let measured = entry.reclaimedBytes > 0
        // A measured delta can be disturbed by anything else writing to the disk: fall back to the estimate.
        let freed = measured ? entry.reclaimedBytes : entry.estimatedBytes
        let ids = entry.ruleIDs
        var line: HistoryLine
        if ids.contains("offload:evict") {
            line = HistoryLine(title: "Freed the local copy of \(count(n, "archive"))",
                               detail: "Uploaded first; they stay in iCloud Drive.", status: .done, bytes: freed)
        } else if ids.contains("offload:delete-originals") {
            line = HistoryLine(title: "Deleted \(count(n, "original")) from the Trash",
                               detail: "Each was checked against its copy first.", status: .done, bytes: freed)
        } else if ids.contains(where: { $0.hasPrefix("offload:") }) {
            // The measured delta of a move is negative (the copy lands before the original leaves): never shown.
            let what = n == 1 ? ok[0].displayName : count(n, "item")
            let waiting = ok.contains { stillHere.contains(standard($0.path ?? "")) }
            line = HistoryLine(title: "Moved \(what) to \(destination)",
                               detail: waiting ? "Copied and checked; part of it is still on this Mac (see \(destination == "iCloud" ? "In iCloud" : "On the NAS"))."
                                                : "Copied and checked; none of it is left on this Mac.",
                               status: waiting ? .inProgress : .done,
                               bytes: ok.reduce(Int64(0)) { $0 + ($1.estimatedBytes ?? 0) })
        } else if let project = ids.compactMap(ProjectHibernation.projectPath(ruleID:)).first {
            line = HistoryLine(title: "Removed build output of \(project.lastPathComponent)",
                               detail: "\(count(n, "folder")) · \(measured ? "measured on disk" : "estimated")",
                               status: .done, bytes: freed)
        } else {
            let titles = ids.map(ruleTitle)
            line = HistoryLine(title: "Cleaned \(count(n, "item"))",
                               detail: (titles.count > 3 ? titles.prefix(3) + ["\(titles.count - 3) more"] : titles)
                                   .joined(separator: ", ") + " · \(measured ? "measured on disk" : "estimated")",
                               status: .done, bytes: freed)
        }
        if n == 0, !entry.items.isEmpty {
            line.status = .failed
            line.bytes = 0
        } else if n < entry.items.count {
            line.status = .partlyDone
        }
        line.bytes = max(0, line.bytes)
        return line
    }

    static func standard(_ path: String) -> String {
        (path as NSString).standardizingPath  // also drops a trailing slash
    }

    private static func count(_ n: Int, _ noun: String) -> String { "\(n) \(noun)\(n == 1 ? "" : "s")" }
}

extension GroundControlModel {
    /// Source paths of offloads whose copy (still uploading, or uploaded but not freed) or original is on this Mac.
    public var offloadsStillHere: Set<String> {
        let local = Set((evictionPreview?.results ?? []).filter { $0.status == .notUploaded || $0.status == .wouldEvict }.map(\.id))
        return Set(offloadRecords.filter { local.contains($0.id) || $0.originalStillHere }
            .map { HistoryLine.standard($0.manifest.sourcePath) })
    }

    /// History, newest first, each with its row.
    public var historyLines: [(entry: HistoryEntry, line: HistoryLine)] {
        let stillHere = offloadsStillHere, destination = destinationIsICloud ? "iCloud" : "the NAS"
        return history.map { entry in
            (entry, HistoryLine.make(entry, ruleTitle: { rule(id: $0)?.title ?? $0 }, destination: destination,
                                     stillHere: stillHere))
        }
    }
}

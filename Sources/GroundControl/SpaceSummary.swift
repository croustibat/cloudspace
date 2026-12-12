import Foundation
import MajorTomCore

/// What the Space screen shows: the disk, what could still be freed, and what CloudSpace has freed so far.
public struct SpaceSummary: Sendable, Equatable {
    public enum Health: Sendable, Equatable {
        case comfortable, gettingTight, almostFull

        /// 15 % free or more is comfortable, under 8 % is almost full.
        public init(freeBytes: Int64, totalBytes: Int64) {
            guard totalBytes > 0 else { self = .comfortable; return }
            let share = Double(freeBytes) / Double(totalBytes)
            self = share >= 0.15 ? .comfortable : share >= 0.08 ? .gettingTight : .almostFull
        }
    }

    /// Cumulative bytes freed up to `date`.
    public struct Point: Sendable, Equatable {
        public var date: Date
        public var bytes: Int64

        public init(date: Date, bytes: Int64) {
            self.date = date
            self.bytes = bytes
        }
    }

    public var disk: DiskStatus
    public var health: Health

    /// Ready to free, by what it costs you.
    public var safe: Int64
    public var rebuilds: Int64
    public var review: Int64
    /// Offload candidates (stale projects, archives, cold files).
    public var movable: Int64
    public var readyBytes: Int64 { safe + rebuilds + review + movable }

    /// Measured by cleans and hibernations.
    public var cleaned: Int64
    /// Originals of offloads whose copy no longer takes space on this Mac.
    public var moved: Int64
    public var freedBytes: Int64 { cleaned + moved }
    /// Oldest first; the last point's `bytes` is `freedBytes`.
    public var freedSeries: [Point]

    public var cloudCount: Int
    public var cloudBytes: Int64
    public var uploadingCount: Int
    /// Offloaded archives still on this Mac (uploading, or uploaded but not freed yet).
    public var localCopyBytes: Int64
    /// Originals moved to the Trash that still take space here (Trash not emptied, or put back).
    public var originalsCount: Int
    public var originalsBytes: Int64

    public func freed(since date: Date) -> Int64 {
        freedBytes - (freedSeries.last { $0.date < date }?.bytes ?? 0)
    }

    public static func make(disk: DiskStatus, tiers: [Tier: Int64], movable: Int64, history: [HistoryEntry],
                            records: [OffloadRecord], eviction: EvictionReport?,
                            originalsHere: Set<UUID> = []) -> SpaceSummary {
        let status = Dictionary((eviction?.results ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var gains: [(Date, Int64)] = []
        for entry in history where !entry.ruleIDs.contains(where: { $0.hasPrefix("offload:") }) && entry.reclaimedBytes > 0 {
            gains.append((entry.date, entry.reclaimedBytes))
        }
        let cleaned = gains.reduce(0) { $0 + $1.1 }
        var moved: Int64 = 0, uploading = 0, local: Int64 = 0, originals = 0, originalsBytes: Int64 = 0
        for record in records {
            let originalHere = originalsHere.contains(record.id)
            if originalHere, case .trashed = record.original {
                originals += 1
                originalsBytes += record.manifest.contentBytes
            }
            switch status[record.id]?.status {
            case .notUploaded?:
                uploading += 1
                local += status[record.id]?.localBytes ?? 0
            case .wouldEvict?:
                local += status[record.id]?.localBytes ?? 0
            default:
                // Freed once both the copy and the original have left this Mac.
                if originalHere { continue }
                if case .kept = record.original { continue }
                moved += record.manifest.contentBytes
                gains.append((record.manifest.createdAt, record.manifest.contentBytes))
            }
        }
        var running: Int64 = 0
        let series = gains.sorted { $0.0 < $1.0 }.map { gain -> Point in
            running += gain.1
            return Point(date: gain.0, bytes: running)
        }
        return SpaceSummary(
            disk: disk, health: Health(freeBytes: disk.freeBytes, totalBytes: disk.totalBytes),
            safe: tiers[.safe] ?? 0, rebuilds: tiers[.costsTime] ?? 0, review: tiers[.review] ?? 0, movable: movable,
            cleaned: cleaned, moved: moved, freedSeries: series,
            cloudCount: records.count, cloudBytes: records.reduce(0) { $0 + $1.manifest.payloadBytes },
            uploadingCount: uploading, localCopyBytes: local, originalsCount: originals, originalsBytes: originalsBytes)
    }
}

extension GroundControlModel {
    public var spaceSummary: SpaceSummary {
        SpaceSummary.make(disk: disk, tiers: reclaimableByTier, movable: offloadCandidateTotal, history: history,
                          records: offloadRecords, eviction: evictionPreview,
                          originalsHere: Set(offloadRecords.filter(\.originalStillHere).map(\.id)))
    }
}

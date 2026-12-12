import Foundation
import Testing
@testable import GroundControl
@testable import MajorTomCore

@Suite("Space summary")
struct SpaceSummaryTests {
    let day = Date(timeIntervalSince1970: 1_800_000_000)

    func entry(_ rule: String, reclaimed: Int64, at offset: TimeInterval = 0) -> HistoryEntry {
        HistoryEntry(id: UUID(), date: day.addingTimeInterval(offset), ruleIDs: [rule], items: [],
                     estimatedBytes: abs(reclaimed), reclaimedBytes: reclaimed)
    }

    func record(content: Int64, original: OffloadRecord.OriginalState = .trashed(Date()),
                at offset: TimeInterval = 0) -> OffloadRecord {
        let manifest = OffloadManifest(
            version: 1, id: UUID(), kind: .project, displayName: "p", sourcePath: "~/Projects/p", sourceHost: "mac",
            createdAt: day.addingTimeInterval(offset), format: .tar, payloadName: "p.tar", payloadBytes: content + 10,
            payloadSHA256: "", archivePath: "/cloud/p", contentBytes: content, fileCount: 1, directoryCount: 0,
            symlinkCount: 0, checksumCapBytes: 0, skipped: [], fileXattrs: nil, restoreCommand: "", notes: [],
            entries: [])
        return OffloadRecord(manifest: manifest, original: original, restores: [], importedFromShare: false)
    }

    func summary(history: [HistoryEntry] = [], records: [OffloadRecord] = [],
                 states: [(OffloadRecord, EvictionResult.Status, Int64)]? = nil,
                 originalsHere: [OffloadRecord] = []) -> SpaceSummary {
        let eviction = states.map { list in
            EvictionReport(dryRun: true, results: list.map { EvictionResult(record: $0.0, status: $0.1, localBytes: $0.2) },
                           reclaimedBytes: 0)
        }
        return SpaceSummary.make(disk: DiskStatus(totalBytes: 1000, freeBytes: 200), tiers: [.safe: 5, .review: 7],
                                 movable: 11, history: history, records: records, eviction: eviction,
                                 originalsHere: Set(originalsHere.map(\.id)))
    }

    @Test func healthFollowsTheShareOfFreeSpace() {
        #expect(SpaceSummary.Health(freeBytes: 150, totalBytes: 1000) == .comfortable)
        #expect(SpaceSummary.Health(freeBytes: 149, totalBytes: 1000) == .gettingTight)
        #expect(SpaceSummary.Health(freeBytes: 80, totalBytes: 1000) == .gettingTight)
        #expect(SpaceSummary.Health(freeBytes: 79, totalBytes: 1000) == .almostFull)
        #expect(SpaceSummary.Health(freeBytes: 0, totalBytes: 0) == .comfortable)
    }

    @Test func readyToFreeAddsTiersAndOffloadCandidates() {
        let s = summary()
        #expect(s.readyBytes == 23)
        #expect(s.rebuilds == 0)
    }

    /// An offload's measured delta is negative (copy here, original in the Trash): it must never count.
    @Test func cleanedCountsMeasuredGainsOfCleansOnly() {
        let s = summary(history: [entry("app-caches", reclaimed: 300), entry("hibernate:/p", reclaimed: 50),
                                  entry("offload:project", reclaimed: -900), entry("offload:evict", reclaimed: 0),
                                  entry("logs", reclaimed: -2)])
        #expect(s.cleaned == 350)
        #expect(s.moved == 0)
    }

    @Test func movedCountsOnlyOriginalsWhoseCopyLeftThisMac() {
        let inCloud = record(content: 100), uploading = record(content: 40), uploaded = record(content: 30)
        let kept = record(content: 20, original: .kept("busy")), onNAS = record(content: 7)
        let s = summary(records: [inCloud, uploading, uploaded, kept, onNAS],
                        states: [(inCloud, .alreadyEvicted, 0), (uploading, .notUploaded, 45),
                                 (uploaded, .wouldEvict, 35), (kept, .alreadyEvicted, 0)])
        #expect(s.moved == 107)
        #expect(s.uploadingCount == 1)
        #expect(s.localCopyBytes == 80)
        #expect(s.cloudCount == 5)
    }

    /// The original sitting in the Trash still takes the space: freed only once it's gone too.
    @Test func anOriginalStillInTheTrashIsNotFreedYet() {
        let inTrash = record(content: 100), gone = record(content: 40, original: .deleted(Date()))
        let putBack = record(content: 9, original: .deleted(Date()))
        let s = summary(records: [inTrash, gone, putBack], originalsHere: [inTrash, putBack])
        #expect(s.moved == 40)
        #expect(s.originalsCount == 1)
        #expect(s.originalsBytes == 100)
    }

    @Test func theSeriesIsCumulativeOldestFirst() {
        let s = summary(history: [entry("app-caches", reclaimed: 300, at: 7200), entry("logs", reclaimed: 10, at: 0)],
                        records: [record(content: 100, at: 3600)])
        #expect(s.freedSeries.map(\.bytes) == [10, 110, 410])
        #expect(s.freedBytes == 410)
        #expect(s.freed(since: day.addingTimeInterval(3600)) == 400)
        #expect(s.freed(since: day.addingTimeInterval(9999)) == 0)
    }
}

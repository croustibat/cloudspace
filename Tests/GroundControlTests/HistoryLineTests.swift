import Foundation
import Testing
@testable import GroundControl
@testable import MajorTomCore

@Suite("History lines")
struct HistoryLineTests {
    func item(_ rule: String, _ name: String = "x", path: String? = nil, bytes: Int64 = 10, ok: Bool = true) -> HistoryEntry.ItemRecord {
        HistoryEntry.ItemRecord(ruleID: rule, itemID: name, displayName: name, path: path, method: "m",
                                estimatedBytes: bytes, succeeded: ok)
    }

    func line(_ ids: [String], _ items: [HistoryEntry.ItemRecord], estimated: Int64 = 0, reclaimed: Int64,
              stillHere: Set<String> = []) -> HistoryLine {
        HistoryLine.make(HistoryEntry(id: UUID(), date: Date(), ruleIDs: ids, items: items, estimatedBytes: estimated,
                                      reclaimedBytes: reclaimed),
                         ruleTitle: { $0.uppercased() }, destination: "iCloud", stillHere: stillHere)
    }

    @Test func aMoveNeverShowsItsNegativeDeltaAndIsDoneOnceNothingIsLeftHere() {
        let items = [item("offload:project", "rusty", path: "/Users/me/Projects/rusty/", bytes: 300),
                     item("offload:file", "a.mov", path: "/Users/me/Movies/a.mov", bytes: 200)]
        let waiting = line(["offload:file", "offload:project"], items, estimated: 500, reclaimed: -900,
                           stillHere: ["/Users/me/Projects/rusty"])
        #expect(waiting == HistoryLine(title: "Moved 2 items to iCloud",
                                       detail: "Copied and checked; part of it is still on this Mac (see In iCloud).",
                                       status: .inProgress, bytes: 500))
        let done = line(["offload:project"], [items[0]], estimated: 300, reclaimed: -400)
        #expect(done.title == "Moved rusty to iCloud")
        #expect(done.status == .done)
        #expect(done.bytes == 300)
    }

    @Test func cleansShowTheMeasureOrTheEstimateNeverBelowZero() {
        let measured = line(["logs", "npm"], [item("logs"), item("npm")], estimated: 50, reclaimed: 40)
        #expect(measured == HistoryLine(title: "Cleaned 2 items", detail: "LOGS, NPM · measured on disk", status: .done, bytes: 40))
        let disturbed = line(["logs"], [item("logs")], estimated: 50, reclaimed: -2)
        #expect(disturbed.bytes == 50)
        #expect(disturbed.detail == "LOGS · estimated")
        let many = line(["a", "b", "c", "d", "e"], [item("a")], estimated: 1, reclaimed: 1)
        #expect(many.detail == "A, B, C, 2 more · measured on disk")
    }

    @Test func failuresAndPartialRuns() {
        let failed = line(["logs"], [item("logs", ok: false)], estimated: 0, reclaimed: 30)
        #expect(failed.status == .failed)
        #expect(failed.bytes == 0)
        let partly = line(["logs"], [item("logs"), item("logs", ok: false)], estimated: 10, reclaimed: 10)
        #expect(partly.status == .partlyDone)
        #expect(partly.title == "Cleaned 1 item")
    }

    @Test func hibernationEvictionAndOriginalDeletion() {
        let hib = line([ProjectHibernation.ruleID(for: URL(filePath: "/Users/me/Projects/stellar"))],
                       [item("h"), item("h")], estimated: 90, reclaimed: 80)
        #expect(hib.title == "Removed build output of stellar")
        #expect(hib.detail == "2 folders · measured on disk")
        #expect(line(["offload:evict"], [item("offload:evict")], estimated: 70, reclaimed: 0).title
                == "Freed the local copy of 1 archive")
        let originals = line(["offload:delete-originals"], [item("o"), item("o")], estimated: 60, reclaimed: 55)
        #expect(originals.title == "Deleted 2 originals from the Trash")
        #expect(originals.bytes == 55)
    }
}

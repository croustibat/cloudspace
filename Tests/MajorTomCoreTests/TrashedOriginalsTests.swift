import Foundation
import Testing
@testable import MajorTomCore

/// Deleting offload originals from the Trash (the exception to rule 4): only the recorded item, only once its copy
/// is confirmed, only if it's still what was copied. The "Trash" is a folder inside the fixture.
@Suite("Offload originals in the Trash")
struct TrashedOriginalsTests {
    typealias World = ICloudOffloadTests.World

    @Test func theTrashLocationIsRecordedAndTheOriginalCountsUntilItIsGone() async throws {
        let w = try World()
        let record = try await w.offloaded()
        let path = try #require(record.trashedPath)
        #expect(w.remover.isInTrash(URL(filePath: path)))
        #expect(FileManager.default.fileExists(atPath: path))
        #expect(record.originalStillHere)
        try FileManager.default.removeItem(atPath: path)  // the user empties the Trash
        #expect(!record.originalStillHere)
    }

    @Test func deletesOnlyThatItemOnceTheCopyIsUploaded() async throws {
        let w = try World()
        let record = try await w.offloaded()
        let other = try w.fx.file("keep-me.txt", bytes: 10, in: w.fx.root.appending(path: "Trash"))

        let early = w.engine.deleteTrashedOriginals([record])
        #expect(early.results.first?.status == .refused("iCloud hasn't finished uploading its copy"))
        #expect(FileManager.default.fileExists(atPath: record.trashedPath!))

        w.cloud.uploaded = true
        let done = w.engine.deleteTrashedOriginals([record])
        #expect(done.results.first?.status == .deleted)
        #expect(!FileManager.default.fileExists(atPath: record.trashedPath!))
        #expect(FileManager.default.fileExists(atPath: other.path), "the rest of the Trash is untouched")
        #expect(FileManager.default.fileExists(atPath: record.manifest.payloadPath), "the copy stays")
        let saved = try #require(w.store.records().first)
        if case .deleted = saved.original {} else { Issue.record("expected deleted, got \(saved.original)") }
        #expect(!saved.originalStillHere)
        let entry = try #require(w.fx.historyLog.entries().last)
        #expect(entry.ruleIDs == ["offload:delete-originals"])
        let allSucceeded = !entry.items.isEmpty && entry.items.allSatisfy(\.succeeded)
        #expect(allSucceeded)
    }

    @Test func refusesWhatNoLongerMatchesTheCopy() async throws {
        let w = try World()
        w.cloud.uploaded = true
        let record = try await w.offloaded()
        let inTrash = URL(filePath: record.trashedPath!)
        try w.fx.file(".DS_Store", bytes: 6148, in: inTrash)  // Finder browsing the Trash: tolerated
        try w.fx.file("src/new.rs", bytes: 10, in: inTrash)  // something else: refused
        let result = w.engine.deleteTrashedOriginals([record])
        #expect(result.results.first?.status == .refused("what's in the Trash doesn't match what was copied"))
        #expect(FileManager.default.fileExists(atPath: inTrash.path))

        try FileManager.default.removeItem(at: inTrash.appending(path: "src/new.rs"))
        #expect(w.engine.deleteTrashedOriginals([record]).results.first?.status == .deleted)
    }

    @Test func refusesWithoutARecordedPlaceOrOutsideTheTrash() async throws {
        let w = try World()
        w.cloud.uploaded = true
        var record = try await w.offloaded()
        let real = record.trashedPath!

        record.trashedPath = nil  // offloaded before the location was recorded
        #expect(w.engine.deleteTrashedOriginals([record]).results.first?.status == .refused("its place in the Trash wasn't recorded"))

        let elsewhere = try w.fx.dir("Elsewhere", in: w.fx.root)
        try FileManager.default.moveItem(atPath: real, toPath: elsewhere.appending(path: "rusty").path)
        record.trashedPath = elsewhere.appending(path: "rusty").path
        #expect(w.engine.deleteTrashedOriginals([record]).results.first?.status == .refused("it isn't directly in the Trash"))
        #expect(FileManager.default.fileExists(atPath: elsewhere.appending(path: "rusty").path))
    }

    @Test func aPutBackOriginalIsRefusedAndAnEmptiedTrashIsRecorded() async throws {
        let w = try World()
        w.cloud.uploaded = true
        let record = try await w.offloaded()
        let source = record.manifest.sourcePath

        try FileManager.default.moveItem(atPath: record.trashedPath!, toPath: source)  // Put Back
        #expect(w.engine.deleteTrashedOriginals([record]).results.first?.status == .refused("it was put back"))
        #expect(FileManager.default.fileExists(atPath: source))
        #expect(record.originalStillHere)

        try FileManager.default.removeItem(atPath: source)  // gone for good, nothing for us to remove
        #expect(w.engine.deleteTrashedOriginals([record]).results.first?.status == .alreadyGone)
        if case .deleted = try #require(w.store.records().first).original {} else { Issue.record("expected deleted") }
    }

    @Test func refusesWhenTheCopyIsMissing() async throws {
        let w = try World()
        w.cloud.uploaded = true
        let record = try await w.offloaded()
        try FileManager.default.removeItem(atPath: record.manifest.payloadPath)
        #expect(w.engine.deleteTrashedOriginals([record]).results.first?.status == .refused("its copy isn't reachable"))
        #expect(FileManager.default.fileExists(atPath: record.trashedPath!))
    }
}

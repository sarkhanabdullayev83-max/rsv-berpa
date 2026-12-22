import XCTest
@testable import RSVCore

final class CoreTests: XCTestCase {
    private var folder: URL!
    private let header: [UInt8] = [0, 0x1c, 1, 0, 0x20, 0xf3, 0x2a, 0xf1, 0xf0, 1, 0, 0x10]

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func write(_ name: String, _ data: Data) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        return url
    }

    private func makeRSV() throws -> RSVFile {
        try RSVFile(url: write("C0002.RSV", Data(header) + Data(count: 1_100_000)))
    }

    private func makeTool(_ script: String) throws -> RecoveryEngine {
        let url = try write("tool.sh", Data("#!/bin/sh\n\(script)\n".utf8))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return RecoveryEngine(tool: url)
    }

    private func leftovers() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.contains("yarimciq") }
    }

    func testAcceptsSonyHeaderAndRejectsOthers() throws {
        XCTAssertEqual(try makeRSV().size, 1_100_012)
        let empty = try write("a.RSV", Data())
        XCTAssertThrowsError(try RSVFile(url: empty)) { XCTAssertEqual($0 as? RSVError, .empty) }
        let other = try write("b.RSV", Data(count: 2_000_000))
        XCTAssertThrowsError(try RSVFile(url: other)) { XCTAssertEqual($0 as? RSVError, .notRSV) }
        let missing = folder.appendingPathComponent("yox.RSV")
        XCTAssertThrowsError(try RSVFile(url: missing)) { XCTAssertEqual($0 as? RSVError, .unreadable) }
    }

    func testScannerFindsClipsButIgnoresProxyAndHiddenFiles() throws {
        for path in ["CLIP/C1.RSV", "CLIP/._C1.RSV", "CLIP/C2.MP4", "SUB/C1S03.RSV"] {
            _ = try write("PRIVATE/M4ROOT/" + path, Data([1]))
        }
        XCTAssertEqual(CardScanner.unfinishedClips(onCard: folder).map(\.lastPathComponent), ["C1.RSV"])
    }

    func testNearestClipComesFirst() {
        let urls = ["C9530.MP4", "C9541.MP4", "C9549.MP4"].map { URL(fileURLWithPath: "/x/" + $0) }
        let sorted = ReferenceFinder.sortedByDistance(urls, from: URL(fileURLWithPath: "/x/C9540.RSV"))
        XCTAssertEqual(sorted.map(\.lastPathComponent), ["C9541.MP4", "C9549.MP4", "C9530.MP4"])
    }

    func testNeverReusesAnExistingName() throws {
        let rsv = URL(fileURLWithPath: "/x/C1.RSV")
        XCTAssertEqual(Destination.freeURL(for: rsv, in: folder).lastPathComponent, "C1_berpa.mp4")
        _ = try write("C1_berpa.mp4", Data([1]))
        XCTAssertEqual(Destination.freeURL(for: rsv, in: folder).lastPathComponent, "C1_berpa-2.mp4")
    }

    func testSpaceChecks() {
        XCTAssertNoThrow(try Destination.check(needed: 5, free: 10, maximumFileSize: nil))
        XCTAssertThrowsError(try Destination.check(needed: 11, free: 10, maximumFileSize: nil))
        XCTAssertThrowsError(try Destination.check(needed: 5, free: 10, maximumFileSize: 4)) {
            XCTAssertEqual($0 as? RSVError, .fileTooBigForDisk)
        }
    }

    func testParserReadsBothPhasesAcrossSplitChunks() {
        var parser = OutputParser()
        parser.feed("Info: reading\n12.")
        parser.feed("5%  \r")
        XCTAssertEqual(parser.progress, RecoveryProgress(phase: .scanning, fraction: 0.125))
        parser.feed("Info: saving /a.mp4\n50%  \r")
        XCTAssertEqual(parser.progress, RecoveryProgress(phase: .saving, fraction: 0.5))
        XCTAssertEqual(parser.messages, ["Info: reading", "Info: saving /a.mp4"])
    }

    func testEngineMovesFinishedFileIntoPlace() async throws {
        let engine = try makeTool("echo '50%'; printf video > \"$4\"")
        let output = folder.appendingPathComponent("out.mp4")
        try await engine.recover(rsv: makeRSV(), reference: folder, to: output) { _ in }
        XCTAssertEqual(try String(contentsOf: output, encoding: .utf8), "video")
        XCTAssertEqual(try leftovers(), [])
    }

    func testEngineFailureLeavesNoFileAndShowsReason() async throws {
        let output = folder.appendingPathComponent("out.mp4")
        for script in ["printf x > \"$4\"; echo 'pis fayl'; exit 1", "echo 'pis fayl'"] {
            do {
                try await makeTool(script).recover(rsv: makeRSV(), reference: folder, to: output) { _ in }
                XCTFail("must throw")
            } catch { XCTAssertEqual(error as? RSVError, .engineFailed("pis fayl")) }
            XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
            XCTAssertEqual(try leftovers(), [])
        }
    }

    func testCancelStopsEngineAndCleansUp() async throws {
        let engine = try makeTool("printf x > \"$4\"; echo '1%'; exec sleep 30")
        let output = folder.appendingPathComponent("out.mp4")
        let start = Date()
        do {
            try await engine.recover(rsv: makeRSV(), reference: folder, to: output) { _ in engine.cancel() }
            XCTFail("must throw")
        } catch { XCTAssertEqual(error as? RSVError, .cancelled) }
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
        XCTAssertEqual(try leftovers(), [])
    }

    func testDamageAtTheVeryEndIsExpected() {
        XCTAssertEqual(Verifier.classify(failed: false, position: 99.98, duration: 100), .clean)
        XCTAssertEqual(Verifier.classify(failed: true, position: 99.5, duration: 100), .cleanExceptEnd)
        XCTAssertEqual(Verifier.classify(failed: true, position: 40, duration: 100), .damaged(at: 40))
    }
}

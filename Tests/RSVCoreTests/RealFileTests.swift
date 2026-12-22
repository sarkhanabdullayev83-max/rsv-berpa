import XCTest
@testable import RSVCore

/// Runs only with RSV_TEST_DIR (folder with a real RSV + MP4) and RSV_TOOL set.
final class RealFileTests: XCTestCase {
    func testRecoversRealRecording() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["RSV_TEST_DIR"], let tool = env["RSV_TOOL"] else { throw XCTSkip("no real files") }
        let folder = URL(fileURLWithPath: dir)
        let source = try XCTUnwrap(CardScanner.files(in: folder, withExtension: "rsv").first)
        let rsv = try RSVFile(url: source)
        let found = await ReferenceFinder.best(for: rsv)
        let reference = try XCTUnwrap(found)
        XCTAssertTrue(reference.isConfirmed)

        let output = Destination.freeURL(for: source, in: FileManager.default.temporaryDirectory)
        defer { try? FileManager.default.removeItem(at: output) }
        try await RecoveryEngine(tool: URL(fileURLWithPath: tool))
            .recover(rsv: rsv, reference: reference.url, to: output) { _ in }
        let report = try await Verifier.quickCheck(output)
        print("REPORT", reference.url.lastPathComponent, report.duration, report.width, report.height,
              report.framesPerSecond, report.hasAudio, report.audioLengthDifference, report.thumbnails.count)
        XCTAssertTrue(report.looksHealthy)
        let start = Date()
        let full = try await Verifier.fullCheck(output) { _ in }
        print("FULL", full, "seconds:", Date().timeIntervalSince(start))
        if case .damaged = full { XCTFail("damaged: \(full)") }
    }
}

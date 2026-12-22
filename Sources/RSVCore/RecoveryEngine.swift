import Foundation

public struct RecoveryProgress: Equatable, Sendable {
    public enum Phase: Sendable { case scanning, saving }
    public var phase: Phase
    public var fraction: Double

    public init(phase: Phase, fraction: Double) {
        self.phase = phase
        self.fraction = fraction
    }
}

/// Turns the engine's text output into progress and remembers the last real messages.
struct OutputParser {
    private(set) var progress = RecoveryProgress(phase: .scanning, fraction: 0)
    private(set) var messages: [String] = []
    private var pending = ""

    mutating func feed(_ text: String) {
        pending += text
        while let index = pending.firstIndex(where: { $0.isNewline }) {
            handle(String(pending[..<index]))
            pending = String(pending[pending.index(after: index)...])
        }
    }

    mutating func finish() {
        handle(pending)
        pending = ""
    }

    private mutating func handle(_ rawLine: String) {
        let line = rawLine.trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty else { return }
        if line.hasSuffix("%"), let percent = Double(line.dropLast()) {
            progress.fraction = min(max(percent / 100, 0), 1)
            return
        }
        if line.contains("Info: saving") { progress = RecoveryProgress(phase: .saving, fraction: 0) }
        messages = Array((messages + [line]).suffix(20))
    }
}

/// Runs the bundled `untrunc` tool. The RSV is only read; the result appears under its
/// final name only after the tool has finished successfully.
public final class RecoveryEngine: @unchecked Sendable {
    private let tool: URL
    private let lock = NSLock()
    private var process: Process?
    private var isCancelled = false

    public init(tool: URL) { self.tool = tool }

    public func cancel() {
        lock.withLock {
            isCancelled = true
            process?.terminate()
        }
    }

    public func recover(
        rsv: RSVFile, reference: URL, to output: URL,
        onProgress: @escaping @Sendable (RecoveryProgress) -> Void
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result {
                    try self.run(rsv: rsv, reference: reference, output: output, onProgress: onProgress)
                })
            }
        }
    }

    private func run(
        rsv: RSVFile, reference: URL, output: URL, onProgress: (RecoveryProgress) -> Void
    ) throws {
        guard FileManager.default.isExecutableFile(atPath: tool.path) else { throw RSVError.engineMissing }
        let partial = output.deletingLastPathComponent()
            .appendingPathComponent(".\(UUID().uuidString).yarimciq.mp4")
        defer { try? FileManager.default.removeItem(at: partial) }

        let pipe = Pipe()
        let task = Process()
        task.executableURL = tool
        task.arguments = ["-n", "-rsv-ben", "-dst", partial.path, reference.path, rsv.url.path]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = pipe
        task.standardError = pipe
        try lock.withLock {
            if isCancelled { throw RSVError.cancelled }
            try task.run()
            process = task
        }

        var parser = OutputParser()
        while true {
            let data = pipe.fileHandleForReading.availableData
            if data.isEmpty { break }
            parser.feed(String(decoding: data, as: UTF8.self))
            onProgress(parser.progress)
        }
        parser.finish()
        task.waitUntilExit()

        if lock.withLock({ process = nil; return isCancelled }) { throw RSVError.cancelled }
        let size = (try? partial.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard task.terminationStatus == 0, size > 0 else {
            throw RSVError.engineFailed(parser.messages.last ?? "Səbəb məlum deyil.")
        }
        try FileManager.default.moveItem(at: partial, to: output)
    }
}

import AppKit
import RSVCore
import SwiftUI
import UniformTypeIdentifiers

enum JobState {
    case searchingReference
    case needsReference
    case ready
    case recovering(RecoveryProgress)
    case checking(Double)
    case done(QuickReport, FullCheckResult?, URL)
    case failed(String)

    var isRunning: Bool {
        switch self {
        case .recovering, .checking: return true
        default: return false
        }
    }
}

struct Job: Identifiable {
    let rsv: RSVFile
    var reference: ReferenceMatch?
    var state: JobState = .searchingReference
    var id: URL { rsv.url }
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var jobs: [Job] = []
    @Published private(set) var isScanning = false
    @Published var message: String?
    @Published private(set) var outputFolder: URL

    private static let folderKey = "outputFolder"
    private var engine: RecoveryEngine?
    private var checkTask: Task<FullCheckResult, Error>?
    private var mountObservers: [NSObjectProtocol] = []

    var isBusy: Bool { jobs.contains { $0.state.isRunning } }

    init() {
        let saved = UserDefaults.standard.string(forKey: Self.folderKey).map { URL(fileURLWithPath: $0) }
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0]
        outputFolder = saved ?? movies.appendingPathComponent("RSV-berpa")
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            mountObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.scan() }
            })
        }
        scan()
    }

    // MARK: Finding files

    func scan() {
        guard !isScanning else { return }
        isScanning = true
        Task {
            let urls = await Task.detached { CardScanner.scanVolumes() }.value
            isScanning = false
            jobs = jobs.filter { job in
                if case .done = job.state { return true }
                return job.state.isRunning || FileManager.default.fileExists(atPath: job.rsv.url.path)
            }
            add(urls)
        }
    }

    func add(_ urls: [URL]) {
        for url in urls where !jobs.contains(where: { $0.id == url }) {
            do {
                let rsv = try RSVFile(url: url)
                jobs.append(Job(rsv: rsv))
                findReference(for: rsv)
            } catch {
                message = "\(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
    }

    private func findReference(for rsv: RSVFile) {
        Task {
            let match = await Task.detached { await ReferenceFinder.best(for: rsv) }.value
            update(rsv.url) {
                $0.reference = match
                $0.state = match == nil ? .needsReference : .ready
            }
        }
    }

    func chooseRSV() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.message = "Zədəli .RSV faylını seçin"
        panel.allowedContentTypes = [UTType(filenameExtension: "rsv") ?? .data]
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func chooseReference(for job: Job) {
        let panel = NSOpenPanel()
        panel.message = "Eyni kamera və eyni ayarlarla çəkilmiş sağlam MP4 seçin"
        panel.allowedContentTypes = [.mpeg4Movie]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            let confirmed = await ReferenceFinder.matches(url, rsv: job.rsv)
            update(job.id) {
                $0.reference = ReferenceMatch(url: url, isConfirmed: confirmed)
                $0.state = .ready
            }
        }
    }

    func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Seç"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        outputFolder = url
        UserDefaults.standard.set(url.path, forKey: Self.folderKey)
    }

    // MARK: Recovery

    func start(_ job: Job) {
        guard !isBusy, let reference = job.reference else { return }
        let engine = RecoveryEngine(tool: Self.toolURL)
        self.engine = engine
        update(job.id) { $0.state = .recovering(RecoveryProgress(phase: .scanning, fraction: 0)) }
        let folder = outputFolder
        Task {
            let activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleSystemSleepDisabled], reason: "RSV bərpası")
            defer {
                ProcessInfo.processInfo.endActivity(activity)
                self.engine = nil
            }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Destination.checkSpace(for: job.rsv.size, in: folder)
                let output = Destination.freeURL(for: job.rsv.url, in: folder)
                try await engine.recover(rsv: job.rsv, reference: reference.url, to: output) { progress in
                    Task { @MainActor in self.show(progress, for: job.id) }
                }
                try await verify(output, for: job.id)
            } catch RSVError.cancelled {
                update(job.id) { $0.state = .ready }
            } catch {
                update(job.id) { $0.state = .failed(error.localizedDescription) }
            }
        }
    }

    private func verify(_ output: URL, for id: URL) async throws {
        update(id) { $0.state = .checking(0) }
        let report = try await Verifier.quickCheck(output)
        let task = Task.detached {
            try await Verifier.fullCheck(output) { fraction in
                Task { @MainActor in self.showCheck(fraction, for: id) }
            }
        }
        checkTask = task
        // A skipped check still leaves a finished video, so the result is kept.
        let full: FullCheckResult?
        do { full = try await task.value } catch RSVError.cancelled { full = nil }
        checkTask = nil
        update(id) { $0.state = .done(report, full, output) }
    }

    func cancel() {
        engine?.cancel()
        checkTask?.cancel()
    }

    func stopForQuit() {
        guard isBusy else { return }
        cancel()
        Thread.sleep(forTimeInterval: 0.5) // lets the engine thread remove its partial file
    }

    // Late progress messages must not overwrite a newer state.
    private func show(_ progress: RecoveryProgress, for id: URL) {
        update(id) { if case .recovering = $0.state { $0.state = .recovering(progress) } }
    }

    private func showCheck(_ fraction: Double, for id: URL) {
        update(id) { if case .checking = $0.state { $0.state = .checking(fraction) } }
    }

    private func update(_ id: URL, _ change: (inout Job) -> Void) {
        jobs = jobs.map { job in
            guard job.id == id else { return job }
            var copy = job
            change(&copy)
            return copy
        }
    }

    private static var toolURL: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/untrunc")
    }
}

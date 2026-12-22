import Foundation

public enum CardScanner {
    static let clipFolder = "PRIVATE/M4ROOT/CLIP"

    /// Unfinished recordings on every mounted Sony card. The low-quality copies in SUB are ignored.
    public static func scanVolumes() -> [URL] {
        let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        return volumes.flatMap(unfinishedClips(onCard:))
    }

    public static func unfinishedClips(onCard root: URL) -> [URL] {
        files(in: root.appendingPathComponent(clipFolder), withExtension: "rsv")
    }

    static func files(in folder: URL, withExtension ext: String) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        return items
            .filter { $0.pathExtension.lowercased() == ext && !$0.lastPathComponent.hasPrefix("._") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}

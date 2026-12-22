import Foundation

public enum Destination {
    /// The result is slightly larger than the RSV because an index is added.
    static let overhead = 1.03

    /// First free name, so an existing file is never overwritten.
    public static func freeURL(for rsv: URL, in folder: URL) -> URL {
        let base = rsv.deletingPathExtension().lastPathComponent + "_berpa"
        var candidate = folder.appendingPathComponent(base + ".mp4")
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(base)-\(number).mp4")
            number += 1
        }
        return candidate
    }

    public static func checkSpace(for size: Int64, in folder: URL) throws {
        let values = try folder.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey, .volumeMaximumFileSizeKey,
        ])
        let important = values.volumeAvailableCapacityForImportantUsage ?? 0
        let free = important > 0 ? important : Int64(values.volumeAvailableCapacity ?? 0)
        try check(needed: Int64(Double(size) * overhead), free: free,
                  maximumFileSize: values.volumeMaximumFileSize.map(Int64.init))
    }

    static func check(needed: Int64, free: Int64, maximumFileSize: Int64?) throws {
        if let maximumFileSize, maximumFileSize > 0, needed > maximumFileSize { throw RSVError.fileTooBigForDisk }
        if needed > free { throw RSVError.noSpace(needed: needed, free: free) }
    }
}

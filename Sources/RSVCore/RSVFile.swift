import Foundation

public enum RSVError: LocalizedError, Equatable {
    case empty
    case notRSV
    case unreadable
    case noSpace(needed: Int64, free: Int64)
    case fileTooBigForDisk
    case engineMissing
    case engineFailed(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .empty: return "Fayl boşdur, içində bərpa ediləcək görüntü yoxdur."
        case .notRSV: return "Bu fayl Sony RSV quruluşunda deyil, ona görə bərpa edilə bilmir."
        case .unreadable: return "Fayl oxunmur. Kartın taxılı olduğunu yoxlayın."
        case let .noSpace(needed, free):
            return "Diskdə yer çatmır: \(formatBytes(needed)) lazımdır, \(formatBytes(free)) boşdur."
        case .fileTooBigForDisk:
            return "Seçilmiş disk bu qədər böyük faylı qəbul etmir (çox güman FAT32 formatındadır). Başqa qovluq seçin."
        case .engineMissing: return "Bərpa mühərriki tapılmadı. Proqramı yenidən yığın."
        case let .engineFailed(detail): return "Bərpa alınmadı. \(detail)"
        case .cancelled: return "Dayandırıldı."
        }
    }
}

public func formatBytes(_ bytes: Int64) -> String {
    let gigabytes = Double(bytes) / 1_000_000_000
    if gigabytes >= 1 { return String(format: "%.1f GB", gigabytes) }
    return String(format: "%.0f MB", Double(bytes) / 1_000_000)
}

public struct RSVFile: Identifiable, Hashable, Sendable {
    public let url: URL
    public let size: Int64
    public var id: URL { url }
    public var name: String { url.lastPathComponent }

    static let minimumSize: Int64 = 1_000_000

    /// Opens the file read-only and confirms it starts with a Sony metadata packet.
    public init(url: URL) throws {
        guard let handle = try? FileHandle(forReadingFrom: url) else { throw RSVError.unreadable }
        defer { try? handle.close() }
        guard let end = try? handle.seekToEnd() else { throw RSVError.unreadable }
        guard end > 0 else { throw RSVError.empty }
        try? handle.seek(toOffset: 0)
        guard Int64(end) >= Self.minimumSize,
              let head = try? handle.read(upToCount: 12),
              Self.isMetadataHeader(head) else { throw RSVError.notRSV }
        self.url = url
        self.size = Int64(end)
    }

    static func isMetadataHeader(_ data: Data) -> Bool {
        let bytes = [UInt8](data)
        guard bytes.count >= 12 else { return false }
        return Array(bytes[0..<4]) == [0x00, 0x1c, 0x01, 0x00]
            && Array(bytes[8..<12]) == [0xf0, 0x01, 0x00, 0x10]
    }
}

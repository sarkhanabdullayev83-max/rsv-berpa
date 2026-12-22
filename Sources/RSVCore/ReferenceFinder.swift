import AVFoundation
import Foundation

public struct ReferenceMatch: Equatable, Sendable {
    public let url: URL
    /// True when the clip's video settings were found inside the RSV itself.
    public let isConfirmed: Bool

    public init(url: URL, isConfirmed: Bool) {
        self.url = url
        self.isConfirmed = isConfirmed
    }
}

/// Picks the healthy clip whose recording settings are the same as the damaged one's.
public enum ReferenceFinder {
    static let headerBytes = 8 * 1024 * 1024

    public static func best(for rsv: RSVFile) async -> ReferenceMatch? {
        let folder = rsv.url.deletingLastPathComponent()
        let clips = CardScanner.files(in: folder, withExtension: "mp4")
        let ordered = sortedByDistance(clips, from: rsv.url)
        for clip in ordered where await matches(clip, rsv: rsv) {
            return ReferenceMatch(url: clip, isConfirmed: true)
        }
        return nil
    }

    /// The camera repeats its video settings (SPS) inside the recording, so equal bytes mean an equal format.
    public static func matches(_ clip: URL, rsv: RSVFile) async -> Bool {
        guard let settings = await videoSettings(of: clip), let head = header(of: rsv.url) else { return false }
        return head.range(of: settings) != nil
    }

    static func header(of url: URL) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        return try? handle.read(upToCount: headerBytes)
    }

    static func videoSettings(of clip: URL) async -> Data? {
        let asset = AVURLAsset(url: clip)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let format = try? await track.load(.formatDescriptions).first else { return nil }
        var pointer: UnsafePointer<UInt8>?
        var size = 0
        let isHEVC = CMFormatDescriptionGetMediaSubType(format) == kCMVideoCodecType_HEVC
        let status = isHEVC
            ? CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(
                format, parameterSetIndex: 1, parameterSetPointerOut: &pointer,
                parameterSetSizeOut: &size, parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil)
            : CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
                format, parameterSetIndex: 0, parameterSetPointerOut: &pointer,
                parameterSetSizeOut: &size, parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil)
        guard status == noErr, let pointer, size > 0 else { return nil }
        return Data(bytes: pointer, count: size)
    }

    static func sortedByDistance(_ clips: [URL], from rsv: URL) -> [URL] {
        guard let origin = clipNumber(rsv) else { return clips }
        func distance(_ url: URL) -> Int { clipNumber(url).map { abs($0 - origin) } ?? Int.max }
        return clips.sorted { distance($0) < distance($1) }
    }

    static func clipNumber(_ url: URL) -> Int? {
        let digits = url.deletingPathExtension().lastPathComponent.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }
}

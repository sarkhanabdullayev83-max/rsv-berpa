import AVFoundation
import Foundation

public struct QuickReport: Sendable {
    public let duration: Double
    public let width: Int
    public let height: Int
    public let framesPerSecond: Double
    public let hasAudio: Bool
    public let audioLengthDifference: Double
    public let thumbnails: [CGImage]

    public var looksHealthy: Bool { thumbnails.count == Verifier.samplePoints.count && audioLengthDifference < 1 }
}

public enum FullCheckResult: Equatable, Sendable {
    case clean
    /// The recording was cut mid-frame, so damage in the last moments is expected.
    case cleanExceptEnd
    case damaged(at: Double)
}

public enum Verifier {
    static let samplePoints = [0.01, 0.2, 0.4, 0.6, 0.8, 0.98]
    static let endTolerance = 1.0

    public static func quickCheck(_ url: URL) async throws -> QuickReport {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard let video = try await asset.loadTracks(withMediaType: .video).first else {
            throw RSVError.engineFailed("Nəticədə görüntü yoxdur.")
        }
        let (size, rate, videoRange) = try await video.load(.naturalSize, .nominalFrameRate, .timeRange)
        let audioRange = try await asset.loadTracks(withMediaType: .audio).first?.load(.timeRange)

        let generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 480, height: 480)
        var images: [CGImage] = []
        for point in samplePoints {
            let time = CMTime(seconds: duration * point, preferredTimescale: 600)
            if let image = try? await generator.image(at: time).image { images.append(image) }
        }
        return QuickReport(
            duration: duration, width: Int(size.width), height: Int(size.height),
            framesPerSecond: Double(rate), hasAudio: audioRange != nil,
            audioLengthDifference: audioRange.map { abs($0.duration.seconds - videoRange.duration.seconds) } ?? 0,
            thumbnails: images)
    }

    /// Decodes every frame from start to end.
    public static func fullCheck(
        _ url: URL, onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> FullCheckResult {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw RSVError.engineFailed("Nəticədə görüntü yoxdur.")
        }
        let duration = try await track.load(.timeRange).duration.seconds
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? RSVError.unreadable }

        var position = 0.0
        var count = 0
        while let sample = output.copyNextSampleBuffer() {
            if Task.isCancelled { reader.cancelReading(); throw RSVError.cancelled }
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            if time.isFinite { position = max(position, time) }
            count += 1
            if count % 250 == 0 { onProgress(min(position / duration, 1)) }
        }
        return classify(failed: reader.status == .failed, position: position, duration: duration)
    }

    static func classify(failed: Bool, position: Double, duration: Double) -> FullCheckResult {
        if position < duration - endTolerance { return .damaged(at: position) }
        return failed ? .cleanExceptEnd : .clean
    }
}

import Foundation
import AVFoundation
import CoreGraphics

/// 共有された音の種類（#393）。
enum ShareCardMediaKind: String, Sendable, Codable {
    case video
    case audio
}

/// カードを出すために読み込んだ音の情報（#393）。
struct ShareCardMediaInfo: Sendable {
    let sourceURL: URL
    let audioURL: URL
    let duration: Double
    let samples: [Float]
    let endCardStart: Double?
    let temporaryAudioURL: URL?
}

/// 共有された動画・音声から、カードに必要なものだけを作る（#393）。
///
/// 動画そのものは保持しない。音声を一時ファイルに取り出し、
/// 波形は固定本数のピークに落とす。サムネイルは #391 の共有ストアに置く。
@MainActor
enum ShareCardMediaLoader {
    nonisolated static let waveformBarCount = 240

    static func load(url: URL, kind: ShareCardMediaKind) async throws -> ShareCardMediaInfo {
        let temporaryAudioURL: URL?
        let audioURL: URL
        if kind == .video {
            let extracted = try await VideoAudioExtractor.shared.extractAudio(from: url)
            temporaryAudioURL = extracted
            audioURL = extracted
        } else {
            temporaryAudioURL = nil
            audioURL = url
        }

        let analysis = try await Task.detached(priority: .userInitiated) {
            try analyze(url: audioURL)
        }.value

        let endCardStart = kind == .video
            ? await SoundThumbnailStore.shared.endCardStart(for: url)
            : nil

        return ShareCardMediaInfo(
            sourceURL: url,
            audioURL: audioURL,
            duration: analysis.duration,
            samples: analysis.samples,
            endCardStart: endCardStart,
            temporaryAudioURL: temporaryAudioURL
        )
    }

    /// 選んだ範囲のサムネイルを作り、共有の Thumbnails に保存する（#391 / #393）。
    static func makeThumbnail(
        info: ShareCardMediaInfo,
        kind: ShareCardMediaKind,
        range: ClosedRange<Double>
    ) async -> String? {
        switch kind {
        case .video:
            let images = await SoundThumbnailStore.shared.candidateFrames(
                from: info.sourceURL,
                start: range.lowerBound,
                end: range.upperBound,
                duration: info.duration,
                endCardStart: info.endCardStart,
                count: 1
            )
            if let image = images.first {
                return SoundThumbnailStore.shared.save(image)
            }
            if let image = await SoundThumbnailStore.shared.bestVideoFrame(from: info.sourceURL) {
                return SoundThumbnailStore.shared.save(image)
            }
            return nil
        case .audio:
            guard let artwork = await SoundThumbnailStore.shared.artwork(from: info.sourceURL) else {
                return nil
            }
            return SoundThumbnailStore.shared.save(artwork)
        }
    }

    // MARK: - Waveform

    nonisolated private static func analyze(url: URL) throws -> (duration: Double, samples: [Float]) {
        let file = try AVAudioFile(
            forReading: url,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        let format = file.processingFormat
        let sampleRate = format.sampleRate
        guard sampleRate > 0, file.length > 0 else {
            return (0, [])
        }

        let totalFrames = Int(file.length)
        let bucketCount = waveformBarCount
        var peaks = [Float](repeating: 0, count: bucketCount)
        let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: 8192
        )!
        var absoluteFrame = 0

        while file.framePosition < file.length {
            try file.read(into: buffer)
            let frames = Int(buffer.frameLength)
            guard frames > 0, let channels = buffer.floatChannelData else { break }
            let channelCount = Int(format.channelCount)
            for index in 0..<frames {
                var peak: Float = 0
                for channel in 0..<channelCount {
                    peak = max(peak, abs(channels[channel][index]))
                }
                let bucket = min(
                    bucketCount - 1,
                    (absoluteFrame + index) * bucketCount / totalFrames
                )
                peaks[bucket] = max(peaks[bucket], peak)
            }
            absoluteFrame += frames
        }

        let maximum = peaks.max() ?? 0
        let normalized: [Float]
        if maximum > 0 {
            normalized = peaks.map { min(1, $0 / maximum) }
        } else {
            normalized = peaks
        }
        return (Double(totalFrames) / sampleRate, normalized)
    }
}

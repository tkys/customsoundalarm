#if DEBUG
import AVFoundation
import Foundation

/// 試作: AlarmKit を「無音の音」で鳴らしたときに、端末がどう震えるかを実機で確かめる（#349）。
///
/// ストアには出さない。ライブラリの「開発者向け」からだけ使う。
/// 音は取り込みで作る CAF と同じ形式（PCM16・モノラル・44.1kHz）で、
/// `Library/Sounds/debug-silent.caf` に一度だけ作る。
enum SilentVibrationPrototype {

    /// 作る無音ファイルの名前（Library/Sounds の中）。
    static let soundFileName = "debug-silent.caf"

    /// 「無音で鳴らす（5秒後）」の待ち時間。
    static let defaultDelay: TimeInterval = 5

    /// 「無音で鳴らす（30秒後）」の待ち時間。画面をロックして待つ用。
    static let longDelay: TimeInterval = 30

    /// 無音の長さ（秒）。
    static let durationSeconds: TimeInterval = 30

    /// 取り込みで作る CAF と同じサンプルレート。
    static let sampleRate: Double = 44_100

    enum PrototypeError: Error {
        case bufferCreationFailed
    }

    /// 取り込みと同じ場所（Library/Sounds）。`AudioConverter` は MainActor なので、
    /// ここでは同じ場所をそのまま組み立てる。
    static var defaultDirectory: URL {
        let library = FileManager.default.urls(
            for: .libraryDirectory,
            in: .userDomainMask
        ).first!
        return library.appendingPathComponent("Sounds", isDirectory: true)
    }

    /// 全部 0 のサンプル（PCM16・モノラル）。純粋な部分。
    static func silentSamples(
        seconds: TimeInterval,
        sampleRate: Double = sampleRate
    ) -> [Int16] {
        let count = Int((seconds * sampleRate).rounded())
        return [Int16](repeating: 0, count: max(0, count))
    }

    /// `Library/Sounds/debug-silent.caf` を作る（あればそのまま使う）。
    /// - Returns: AlarmKit に渡すファイル名。
    @discardableResult
    static func ensureSilentFile(
        directory: URL = SilentVibrationPrototype.defaultDirectory
    ) throws -> String {
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let url = directory.appendingPathComponent(soundFileName)
        if FileManager.default.fileExists(atPath: url.path) {
            return soundFileName
        }

        // 取り込みで作る CAF と同じ形式（PCM16・モノラル・44.1kHz）。
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let file = try AVAudioFile(
            forWriting: url,
            settings: settings,
            commonFormat: .pcmFormatInt16,
            interleaved: true
        )
        let samples = silentSamples(seconds: durationSeconds)
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: AVAudioFrameCount(samples.count)
        ), let data = buffer.int16ChannelData else {
            throw PrototypeError.bufferCreationFailed
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            data[0].update(from: base, count: samples.count)
        }
        try file.write(from: buffer)
        return soundFileName
    }
}
#endif

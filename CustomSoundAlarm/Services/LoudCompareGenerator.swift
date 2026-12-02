#if DEBUG
import Foundation
@preconcurrency import AVFoundation

/// 聞き比べる5つの音（#295）。リリースには入らない。
struct LoudCompareTrack: Identifiable, Equatable, Sendable {
    enum Kind: String, CaseIterable, Identifiable, Sendable {
        case current
        case currentBackup
        case standard
        case loud
        case superLoud

        var id: String { rawValue }

        var title: String {
            switch self {
            case .current: "今のふだん"
            case .currentBackup: "今の寝過ごし防止"
            case .standard: "標準（案）"
            case .loud: "爆音（案）"
            case .superLoud: "超爆音（案）"
            }
        }
    }

    let kind: Kind
    let fileName: String
    let url: URL

    var id: Kind { kind }
    let lufs: Double?
    let peakDb: Double?
    let gainDb: Double?
    /// リミッタのときだけ値が入る（ハードクリップは nil）。
    let averageReductionDb: Double?
}

/// 爆音・超爆音の割れ方（#295）
enum LoudCompareClipMode: String, CaseIterable, Identifiable, Sendable {
    case limiter
    case hardClip

    var id: String { rawValue }

    var title: String {
        switch self {
        case .limiter: "リミッタ"
        case .hardClip: "そのまま割る"
        }
    }
}

struct LoudCompareSet: Sendable {
    let tracks: [LoudCompareTrack]
    let standardLufs: Double?
    /// レベルメーターに重ねる「標準（案）」の RMS（dBFS）
    let standardRmsDb: Double
}

enum LoudCompareError: String, Error {
    case sourceMissing = "元の音が見つかりません"
    case unreadable = "音を読み込めません"
    case writeFailed = "音を書き出せません"
}

/// 比べる5つの音を作る（#295）。すべて `proto295-` で始まる試作ファイルに書き、
/// 画面を閉じたときに消す。本番の音は書き換えない。
enum LoudCompareGenerator {
    static let prefix = "proto295-"
    static let targetLufs: Double = -16
    static let loudGainDb: Double = 10
    static let superLoudGainDb: Double = 16
    static let maxSeconds: TimeInterval = 60

    static var soundsDirectory: URL {
        let library = FileManager.default.urls(
            for: .libraryDirectory,
            in: .userDomainMask
        ).first!
        let sounds = library.appendingPathComponent("Sounds", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: sounds,
            withIntermediateDirectories: true
        )
        return sounds
    }

    /// 試作ファイルをすべて消す。
    static func cleanUp() {
        let directory = soundsDirectory
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.lastPathComponent.hasPrefix(prefix) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// 音を1つ選んで、5つを作る。重いのでバックグラウンドから呼ぶ。
    static func make(
        sound: AlarmSound,
        mode: LoudCompareClipMode
    ) throws -> LoudCompareSet {
        cleanUp()

        guard let source = sourceURL(for: sound) else {
            throw LoudCompareError.sourceMissing
        }
        guard let buffer = AudioSampleLoader.loadMono44k(
            fileURL: source,
            maxSeconds: maxSeconds
        ), let channel = buffer.floatChannelData?[0] else {
            throw LoudCompareError.unreadable
        }
        let sourceSamples = Array(UnsafeBufferPointer(
            start: channel,
            count: Int(buffer.frameLength)
        ))
        let sourceMeasurement = LoudnessMeter.measure(samples: sourceSamples)

        var tracks: [LoudCompareTrack] = [
            LoudCompareTrack(
                kind: .current,
                fileName: sound.fileName,
                url: source,
                lufs: sourceMeasurement?.lufs,
                peakDb: sourceMeasurement?.peakDb,
                gainDb: nil,
                averageReductionDb: nil
            )
        ]

        // 今の寝過ごし防止。無ければ本番と同じ生成器で作る。
        let existingLoud = soundsDirectory.appendingPathComponent(
            LoudVariantGenerator.outputFileName(for: sound.fileName)
        )
        let backupURL: URL
        if FileManager.default.fileExists(atPath: existingLoud.path) {
            backupURL = existingLoud
        } else {
            backupURL = try writeBackup(
                source: source,
                sound: sound
            )
        }
        let backupMeasurement = LoudnessMeter.measure(fileURL: backupURL)
        tracks.append(LoudCompareTrack(
            kind: .currentBackup,
            fileName: backupURL.lastPathComponent,
            url: backupURL,
            lufs: backupMeasurement?.lufs,
            peakDb: backupMeasurement?.peakDb,
            gainDb: nil,
            averageReductionDb: nil
        ))

        // 標準（案）: -16 LUFS へそろえる（上げるときはピーク -1 dBFS まで）
        let standardGain = LoudCompareMath.standardGain(measurement: sourceMeasurement)
        let standardSamples = applyGain(sourceSamples, db: standardGain)
        let standardURL = soundsDirectory.appendingPathComponent(
            prefix + "standard.caf"
        )
        try writeCAF(standardSamples, to: standardURL)
        let standardMeasurement = LoudnessMeter.measure(samples: standardSamples)
        let standardLufs = standardMeasurement?.lufs
        tracks.append(LoudCompareTrack(
            kind: .standard,
            fileName: standardURL.lastPathComponent,
            url: standardURL,
            lufs: standardLufs,
            peakDb: standardMeasurement?.peakDb,
            gainDb: standardGain,
            averageReductionDb: nil
        ))

        // 爆音・超爆音
        tracks.append(contentsOf: try loudTracks(
            standardSamples: standardSamples,
            mode: mode
        ))

        return LoudCompareSet(
            tracks: tracks,
            standardLufs: standardLufs,
            standardRmsDb: LoudCompareMath.rmsDb(samples: standardSamples)
        )
    }

    /// 割れ方だけを切り替えるときは、標準（案）のファイルから爆音・超爆音だけを作り直す。
    static func regenerateLoud(
        standardURL: URL,
        mode: LoudCompareClipMode
    ) throws -> [LoudCompareTrack] {
        guard let buffer = AudioSampleLoader.loadMono44k(
            fileURL: standardURL,
            maxSeconds: maxSeconds
        ), let channel = buffer.floatChannelData?[0] else {
            throw LoudCompareError.unreadable
        }
        let samples = Array(UnsafeBufferPointer(
            start: channel,
            count: Int(buffer.frameLength)
        ))
        return try loudTracks(standardSamples: samples, mode: mode)
    }

    private static func loudTracks(
        standardSamples: [Float],
        mode: LoudCompareClipMode
    ) throws -> [LoudCompareTrack] {
        var tracks: [LoudCompareTrack] = []
        for (kind, gainDb, name) in [
            (LoudCompareTrack.Kind.loud, loudGainDb, "loud"),
            (LoudCompareTrack.Kind.superLoud, superLoudGainDb, "super")
        ] {
            let samples: [Float]
            let reduction: Double?
            switch mode {
            case .limiter:
                let result = LookaheadLimiter.process(
                    samples: standardSamples,
                    gainDb: gainDb
                )
                samples = result.samples
                reduction = result.averageReductionDb
            case .hardClip:
                samples = LoudCompareMath.hardClip(
                    samples: standardSamples,
                    gainDb: gainDb
                )
                reduction = nil
            }
            let url = soundsDirectory.appendingPathComponent(prefix + name + ".caf")
            try writeCAF(samples, to: url)
            let measurement = LoudnessMeter.measure(samples: samples)
            tracks.append(LoudCompareTrack(
                kind: kind,
                fileName: url.lastPathComponent,
                url: url,
                lufs: measurement?.lufs,
                peakDb: measurement?.peakDb,
                gainDb: gainDb,
                averageReductionDb: reduction
            ))
        }
        return tracks
    }

    // MARK: - Helpers

    private static func sourceURL(for sound: AlarmSound) -> URL? {
        let base = sound.fileName.replacingOccurrences(of: ".caf", with: "")
        if let bundleURL = Bundle.main.url(forResource: base, withExtension: "caf") {
            return bundleURL
        }
        let url = soundsDirectory.appendingPathComponent(sound.fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private static func writeBackup(
        source: URL,
        sound: AlarmSound
    ) throws -> URL {
        let url = soundsDirectory.appendingPathComponent(
            prefix + "current-backup.caf"
        )
        _ = try LoudVariantGenerator.generate(
            sourceURL: source,
            outputURL: url,
            sourceFileName: sound.fileName,
            source: sound.isPreset ? .preset : .imported
        )
        return url
    }

    private static func applyGain(_ samples: [Float], db: Double) -> [Float] {
        guard abs(db) > 0.001 else { return samples }
        let gain = Float(pow(10.0, db / 20.0))
        return samples.map { $0 * gain }
    }

    private static func writeCAF(_ samples: [Float], to url: URL) throws {
        try? FileManager.default.removeItem(at: url)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: AudioSampleLoader.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        guard let file = try? AVAudioFile(
            forWriting: url,
            settings: settings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        ), let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: AVAudioFrameCount(samples.count)
        ) else {
            throw LoudCompareError.writeFailed
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for index in samples.indices {
            buffer.floatChannelData![0][index] = samples[index]
        }
        do {
            try file.write(from: buffer)
        } catch {
            throw LoudCompareError.writeFailed
        }
    }
}
#endif

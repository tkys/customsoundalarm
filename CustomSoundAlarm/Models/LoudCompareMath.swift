#if DEBUG
import Foundation

/// 爆音の聞き比べ用の試作ロジック（#295）。リリースには入らない。
enum LoudCompareMath {
    /// 標準（案）の目標ラウドネス
    static let standardTargetLufs: Double = -16
    /// ピークの上限
    static let peakCeilingDb: Double = -1
    /// 上げる場合の上限
    static let maxGainDb: Double = 20

    /// 標準（案）のゲイン。今の `AudioConverter.normalizationGain` と同じ考え方で、
    /// 目標だけ -16 LUFS にする。
    /// - 下げるときはそのまま下げる
    /// - 上げるときはピーク -1 dBFS を超えない範囲まで
    static func standardGain(measurement: LoudnessMeter.Measurement?) -> Double {
        guard let measurement else { return 0 }
        let desired = standardTargetLufs - measurement.lufs
        if desired < 0 { return desired }
        let headroom = peakCeilingDb - measurement.peakDb
        guard headroom > 0 else { return 0 }
        return min(desired, headroom, maxGainDb)
    }

    /// ゲインをかけて ±1.0 で切る（ハードクリップ・#295）。
    static func hardClip(samples: [Float], gainDb: Double) -> [Float] {
        let gain = Float(pow(10.0, gainDb / 20.0))
        return samples.map { min(max($0 * gain, -1), 1) }
    }

    /// メーターの長さ（0...1）。-60...0 dBFS を目盛りにする。
    static func meterFraction(db: Double) -> Double {
        min(max((db + 60) / 60, 0), 1)
    }

    /// 短い区間の RMS（dBFS）。
    static func rmsDb(samples: [Float]) -> Double {
        guard !samples.isEmpty else { return -120 }
        var sum = 0.0
        for sample in samples {
            sum += Double(sample) * Double(sample)
        }
        let rms = sqrt(sum / Double(samples.count))
        guard rms > 0 else { return -120 }
        return 20 * log10(rms)
    }
}
#endif

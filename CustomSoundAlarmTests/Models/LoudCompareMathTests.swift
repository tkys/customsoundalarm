#if DEBUG
import Testing
import Foundation
@testable import CustomSoundAlarm

/// 爆音の聞き比べの試作ロジック（#295）。
struct LoudCompareMathTests {

    private func approx(_ a: Double, _ b: Double, tolerance: Double = 0.0001) -> Bool {
        abs(a - b) < tolerance
    }

    // MARK: - 標準（案）のゲイン

    @Test
    func standardGain_lowersWhenTheSourceIsLouder() {
        let measurement = LoudnessMeter.Measurement(lufs: -14, peakDb: -1)
        #expect(LoudCompareMath.standardGain(measurement: measurement) == -2)
    }

    @Test
    func standardGain_raisesUpToTheTarget() {
        let measurement = LoudnessMeter.Measurement(lufs: -20, peakDb: -12)
        #expect(LoudCompareMath.standardGain(measurement: measurement) == 4)
    }

    @Test
    func standardGain_stopsAtThePeakCeiling() {
        // +4 dB 欲しいが、ピーク -1 dBFS まで 0.5 dB しかない
        let measurement = LoudnessMeter.Measurement(lufs: -20, peakDb: -1.5)
        #expect(LoudCompareMath.standardGain(measurement: measurement) == 0.5)
    }

    @Test
    func standardGain_capsAtTwentyDb() {
        let measurement = LoudnessMeter.Measurement(lufs: -60, peakDb: -50)
        #expect(LoudCompareMath.standardGain(measurement: measurement) == 20)
    }

    @Test
    func standardGain_doesNotRaiseWhenThePeakIsAlreadyAtTheCeiling() {
        let measurement = LoudnessMeter.Measurement(lufs: -20, peakDb: 0)
        #expect(LoudCompareMath.standardGain(measurement: measurement) == 0)
    }

    @Test
    func standardGain_isZeroWithoutAMeasurement() {
        #expect(LoudCompareMath.standardGain(measurement: nil) == 0)
        #expect(LoudCompareMath.standardTargetLufs == -16)
    }

    // MARK: - ハードクリップ

    @Test
    func hardClip_keepsSmallSamples() {
        let samples: [Float] = [0.2, -0.2, 0]
        let result = LoudCompareMath.hardClip(samples: samples, gainDb: 0)
        #expect(result == samples)
    }

    @Test
    func hardClip_neverExceedsFullScale() {
        // +10 dB は約3.16倍。0.5 は 1.58 になるので切る
        let result = LoudCompareMath.hardClip(samples: [0.5, -0.5], gainDb: 10)
        #expect(result == [1, -1])
    }

    @Test
    func hardClip_clipsOnlyThePartOverFullScale() {
        let result = LoudCompareMath.hardClip(samples: [0.1, 0.5], gainDb: 10)
        #expect(approx(Double(result[0]), 0.3162, tolerance: 0.001))
        #expect(result[1] == 1)
        #expect(result.allSatisfy { abs($0) <= 1 })
    }

    @Test
    func hardClip_handlesSilence() {
        let result = LoudCompareMath.hardClip(samples: [0, 0], gainDb: 16)
        #expect(result == [0, 0])
    }

    // MARK: - メーター

    @Test
    func meterFraction_mapsMinusSixtyToZeroAndZeroToOne() {
        #expect(LoudCompareMath.meterFraction(db: -60) == 0)
        #expect(LoudCompareMath.meterFraction(db: 0) == 1)
        #expect(LoudCompareMath.meterFraction(db: -30) == 0.5)
        #expect(LoudCompareMath.meterFraction(db: -100) == 0)
        #expect(LoudCompareMath.meterFraction(db: 10) == 1)
    }

    @Test
    func rmsDb_isMinusSixForAHalfScaleSine() {
        let samples: [Float] = [0.5, -0.5]
        #expect(approx(LoudCompareMath.rmsDb(samples: samples), 20 * log10(0.5), tolerance: 0.001))
        #expect(LoudCompareMath.rmsDb(samples: []) == -120)
        #expect(LoudCompareMath.rmsDb(samples: [0, 0]) == -120)
    }
}
#endif

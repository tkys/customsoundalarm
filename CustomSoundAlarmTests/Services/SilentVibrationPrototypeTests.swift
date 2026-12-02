import AVFoundation
import Foundation
import Testing
@testable import CustomSoundAlarm

/// 試作: 無音の CAF と、待ち時間の既定（#349）。
struct SilentVibrationPrototypeTests {

    /// 30秒・44.1kHz・モノラルの全部0。
    @Test
    func silentSamples_areThirtySecondsOfZeros() {
        let samples = SilentVibrationPrototype.silentSamples(seconds: 30)
        #expect(samples.count == 1_323_000)
        #expect(samples.allSatisfy { $0 == 0 })
    }

    /// 取り込みと同じ形式（PCM16・モノラル・44.1kHz）で、長さ30秒・全部0のファイルを作る。
    @Test
    func ensureSilentFile_writesSilentPCM16Mono44k() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "silent-vibration-\(UUID().uuidString)",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileName = try SilentVibrationPrototype.ensureSilentFile(
            directory: directory
        )
        #expect(fileName == "debug-silent.caf")

        let url = directory.appendingPathComponent(fileName)
        let file = try AVAudioFile(
            forReading: url,
            commonFormat: .pcmFormatInt16,
            interleaved: true
        )
        #expect(file.length == 1_323_000)
        #expect(file.processingFormat.sampleRate == 44_100)
        #expect(file.processingFormat.channelCount == 1)

        let buffer = try #require(AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: 4096
        ))
        let data = try #require(buffer.int16ChannelData)
        var readFrames: AVAudioFramePosition = 0
        var allZero = true
        while file.framePosition < file.length {
            try file.read(into: buffer)
            let count = Int(buffer.frameLength)
            if count == 0 { break }
            readFrames += AVAudioFramePosition(count)
            for index in 0..<count where data[0][index] != 0 {
                allZero = false
                break
            }
        }
        #expect(readFrames == 1_323_000)
        #expect(allZero)
    }

    /// 試作のボタンの待ち時間の既定は5秒（30秒のボタンは30秒）。
    @Test
    func defaultDelay_isFiveSeconds() {
        #expect(SilentVibrationPrototype.defaultDelay == 5)
        #expect(SilentVibrationPrototype.longDelay == 30)
    }
}

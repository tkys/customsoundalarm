import Testing
import Foundation
@testable import CustomSoundAlarm

/// 動画の末尾の締めの画面の判定（#392）。
struct VideoEndCardLogicTests {

    private func frame(
        _ time: Double,
        mean: Double = 0.5,
        variance: Double = 0.05
    ) -> VideoFrameLuminance {
        VideoFrameLuminance(time: time, mean: mean, variance: variance)
    }

    private func dark(_ time: Double) -> VideoFrameLuminance {
        frame(time, mean: 0.02, variance: 0.001)
    }

    @Test
    func findsTheDarkSolidTail() {
        let frames = [
            frame(0), frame(5), frame(10),
            dark(21), dark(21.5), dark(22), dark(22.5)
        ]
        #expect(
            VideoEndCardLogic.endCardStart(frames: frames, duration: 23)
                == 21
        )
    }

    @Test
    func noEndCardWithoutADarkTail() {
        let frames = [
            frame(0), frame(10),
            frame(21), frame(21.5), frame(22), frame(22.5)
        ]
        #expect(VideoEndCardLogic.endCardStart(frames: frames, duration: 23) == nil)
    }

    @Test
    func aSingleDarkFrameIsNotEnough() {
        let frames = [frame(0), frame(10), frame(22.5)]
        #expect(VideoEndCardLogic.endCardStart(frames: frames, duration: 23) == nil)
    }

    @Test
    func aDarkFrameBeforeABrightOneIsNotAnEndCard() {
        let frames = [
            frame(0), frame(10),
            dark(21), dark(21.5), frame(22), frame(22.5)
        ]
        #expect(VideoEndCardLogic.endCardStart(frames: frames, duration: 23) == nil)
    }

    @Test
    func aDarkVideoIsNotTrimmed() {
        let frames = (0...8).map { dark(Double($0) * 0.5) }
        #expect(VideoEndCardLogic.endCardStart(frames: frames, duration: 4.5) == nil)
    }
}

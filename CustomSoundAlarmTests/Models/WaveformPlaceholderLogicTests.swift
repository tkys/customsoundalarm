import Testing
import Foundation
@testable import CustomSoundAlarm

/// 取り込み中の波形プレースホルダ（#399）。
struct WaveformPlaceholderLogicTests {

    @Test
    func fastLoadingNeverShowsThePlaceholder() {
        #expect(!WaveformPlaceholderLogic.shouldShowPlaceholder(elapsed: 0))
        #expect(!WaveformPlaceholderLogic.shouldShowPlaceholder(elapsed: 0.299))
    }

    @Test
    func slowLoadingShowsThePlaceholderAtTheBoundary() {
        #expect(WaveformPlaceholderLogic.shouldShowPlaceholder(elapsed: 0.3))
        #expect(WaveformPlaceholderLogic.shouldShowPlaceholder(elapsed: 2.5))
    }

    @Test
    func theBrightnessWaveStaysBetweenTheAgreedOpacities() {
        for index in 0...100 {
            let opacity = WaveformPlaceholderLogic.opacity(
                normalizedX: Double(index) / 100,
                phase: 0.37
            )
            #expect(opacity >= 0.25)
            #expect(opacity <= 0.5)
        }
    }

    @Test
    func theBrightnessWaveMovesToTheRight() {
        let atStart = WaveformPlaceholderLogic.opacity(normalizedX: 0, phase: 0)
        let atMiddle = WaveformPlaceholderLogic.opacity(normalizedX: 0.5, phase: 0)
        #expect(atStart > atMiddle)
    }

    @Test
    func reduceMotionUsesOneStaticOpacity() {
        for index in 0...10 {
            let opacity = WaveformPlaceholderLogic.opacity(
                normalizedX: Double(index) / 10,
                phase: 0.4,
                reduceMotion: true
            )
            #expect(opacity == WaveformPlaceholderLogic.staticOpacity)
        }
    }

    @Test
    func theDefaultBarsAreAllTheSameHeight() {
        let heights = WaveformPlaceholderLogic.defaultHeights(count: 40)
        #expect(heights.count == 40)
        #expect(heights.allSatisfy { $0 == WaveformPlaceholderLogic.defaultBarHeight })
        #expect(WaveformPlaceholderLogic.defaultBarHeight == 0.3)
    }

    @Test
    func theDefaultShapeIsEmptyWhenThereAreNoBars() {
        #expect(WaveformPlaceholderLogic.defaultHeights(count: 0).isEmpty)
    }
}

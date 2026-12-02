import Testing
@testable import CustomSoundAlarm

/// ライブラリを前面にいる間に1回だけ送る判定（#339）。
struct LibraryOpenLogicTests {

    @Test
    func firstOpenInForegroundSendsOnce() {
        var logic = LibraryOpenLogic()
        #expect(logic.markOpened() == true)
        // タブを行き来しても、同じ前面では増やさない
        #expect(logic.markOpened() == false)
        #expect(logic.markOpened() == false)
    }

    @Test
    func backgroundResetsSoTheNextForegroundSendsAgain() {
        var logic = LibraryOpenLogic()
        #expect(logic.markOpened() == true)
        #expect(logic.markOpened() == false)

        logic.resetForBackground()
        #expect(logic.markOpened() == true)
        #expect(logic.markOpened() == false)
    }
}

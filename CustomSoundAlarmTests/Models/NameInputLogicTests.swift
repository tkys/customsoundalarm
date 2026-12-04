import Testing
import Foundation
@testable import CustomSoundAlarm

/// 空白だけの名前を保存しない判定（#386）。
struct NameInputLogicTests {

    @Test
    func trimsSpacesAndNewlines() {
        #expect(NameInputLogic.trimmed("  朝の音  ") == "朝の音")
        #expect(NameInputLogic.trimmed("\n 朝の音 \n") == "朝の音")
    }

    @Test
    func spacesOnlyCannotBeUsed() {
        #expect(!NameInputLogic.canUse(""))
        #expect(!NameInputLogic.canUse(" "))
        #expect(!NameInputLogic.canUse("   "))
        #expect(!NameInputLogic.canUse("\n\t "))
        #expect(!NameInputLogic.canUse("\u{3000}")) // 全角スペース
    }

    @Test
    func aNameWithSpacesCanBeUsed() {
        #expect(NameInputLogic.canUse("朝の音"))
        #expect(NameInputLogic.canUse("  朝の音  "))
    }
}

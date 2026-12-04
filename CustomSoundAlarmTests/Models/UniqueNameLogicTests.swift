import Testing
import Foundation
@testable import CustomSoundAlarm

/// 同じ名前の番号付け（#372）。
struct UniqueNameLogicTests {

    private let base = "マイプレイリスト"

    @Test
    func usesTheSmallestFreeNumber() {
        #expect(UniqueNameLogic.availableName(
            base: base, existingNames: []
        ) == base)
        #expect(UniqueNameLogic.availableName(
            base: base, existingNames: [base]
        ) == "\(base) 2")
        #expect(UniqueNameLogic.availableName(
            base: base, existingNames: [base, "\(base) 2"]
        ) == "\(base) 3")
        #expect(UniqueNameLogic.availableName(
            base: base, existingNames: ["\(base) 2"]
        ) == base)
    }

    /// 前後の空白は除いて比べ、付ける名前も trim する。
    @Test
    func ignoresSurroundingSpaces() {
        #expect(UniqueNameLogic.availableName(
            base: "  朝  ",
            existingNames: ["朝 "]
        ) == "朝 2")
        #expect(UniqueNameLogic.availableName(
            base: " 朝 ",
            existingNames: ["  朝 2 "]
        ) == "朝")
    }

    /// 大文字小文字は区別しない（ファイルアプリと同じ）。
    @Test
    func ignoresLetterCase() {
        #expect(UniqueNameLogic.availableName(
            base: "Morning",
            existingNames: ["morning"]
        ) == "Morning 2")
        #expect(UniqueNameLogic.availableName(
            base: "morning",
            existingNames: ["MORNING", "Morning 2"]
        ) == "morning 3")
    }

    @Test
    func emptyListKeepsTheBase() {
        #expect(UniqueNameLogic.availableName(
            base: "  Sound  ",
            existingNames: []
        ) == "Sound")
    }
}

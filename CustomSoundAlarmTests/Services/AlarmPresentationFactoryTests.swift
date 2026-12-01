import Testing
import SwiftUI
import UIKit
import AlarmKit
@testable import CustomSoundAlarm

/// 鳴っている間のバーの色とスヌーズの記号（#358）。
struct AlarmPresentationFactoryTests {

    @Test
    func attributesUseTheAlarmTint() {
        for hasSnooze in [true, false] {
            let attributes = AlarmPresentationFactory.attributes(
                label: "Morning",
                hasSnooze: hasSnooze,
                metadata: CustomAlarmMetadata()
            )
            #expect(
                attributes.tintColor == AlarmTint.color,
                "hasSnooze=\(hasSnooze) の色が AlarmTint と違う"
            )
        }
    }

    @Test
    func testRingUsesTheAlarmTint() {
        let attributes = AlarmPresentationFactory.testRingAttributes(
            metadata: CustomAlarmMetadata()
        )
        #expect(attributes.tintColor == AlarmTint.color)
    }

    @Test
    func snoozeButtonUsesZZZInsteadOfAClock() throws {
        let alert = AlarmPresentationFactory.alert(label: "Morning", hasSnooze: true)
        let button = try #require(alert.secondaryButton)
        #expect(button.systemImageName == "zzz")
        #expect(AlarmPresentationFactory.snoozeSymbol == "zzz")
        // ボタンの文字色もバーの色にそろえる（実機では tintColor に塗り替えられる）
        #expect(button.textColor == AlarmTint.color)
    }

    @Test
    func zzzIsAValidSFSymbol() {
        #expect(UIImage(systemName: AlarmPresentationFactory.snoozeSymbol) != nil)
    }

    @Test
    func noSnoozeStillHasNoSecondaryButton() {
        let alert = AlarmPresentationFactory.alert(label: "Morning", hasSnooze: false)
        #expect(alert.secondaryButton == nil)
    }
}

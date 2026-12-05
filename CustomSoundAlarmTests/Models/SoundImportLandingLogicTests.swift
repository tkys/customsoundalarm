import Testing
import Foundation
@testable import CustomSoundAlarm

/// 取り込みの保存後の着地（#392）。
struct SoundImportLandingLogicTests {

    @Test
    func withOrWithoutAlarmsTheAddScreenOpens() {
        for count in [0, 1, 5] {
            let decision = SoundImportLandingLogic.decide(
                alarmCount: count,
                isInsideEditor: false,
                hasQueuedShare: false
            )
            #expect(decision.action == .addAlarm)
            #expect(decision.destination == .addAlarm)
        }
    }

    @Test
    func importingInsideTheEditorReturnsToTheEditor() {
        let decision = SoundImportLandingLogic.decide(
            alarmCount: 3,
            isInsideEditor: true,
            hasQueuedShare: false
        )
        #expect(decision.action == .editor)
        #expect(decision.destination == .addAlarm)
    }

    @Test
    func queuedSharesGoToTheNextOneFirst() {
        let decision = SoundImportLandingLogic.decide(
            alarmCount: 0,
            isInsideEditor: false,
            hasQueuedShare: true
        )
        #expect(decision.action == .nextShare)
        #expect(decision.destination == .addAlarm)
    }

    @Test
    func thePathIsRecordedWithTheSameDestination() {
        for source in [
            SoundImportSource.share,
            .video,
            .audio,
            .musicLibrary
        ] {
            let event = AnalyticsEvent.soundImportLanded(
                source: source,
                destination: .addAlarm
            )
            #expect(event.name == "sound_import_landed")
            #expect(event.properties["source"] as? String == source.rawValue)
            #expect(event.properties["destination"] as? String == "add_alarm")
        }
    }
}

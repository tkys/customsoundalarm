import Testing
import Foundation
@testable import CustomSoundAlarm

/// 取り込みの保存後の着地（#392）。
struct SoundImportLandingLogicTests {

    @Test
    func theAddScreenOpens() {
        let decision = SoundImportLandingLogic.decide(
            isInsideEditor: false,
            hasQueuedShare: false
        )
        #expect(decision.action == .addAlarm)
        #expect(decision.destination == .addAlarm)
    }

    @Test
    func importingInsideTheEditorReturnsToTheEditor() {
        let decision = SoundImportLandingLogic.decide(
            isInsideEditor: true,
            hasQueuedShare: false
        )
        #expect(decision.action == .editor)
        #expect(decision.destination == .addAlarm)
    }

    @Test
    func queuedSharesGoToTheNextOneFirst() {
        let decision = SoundImportLandingLogic.decide(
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

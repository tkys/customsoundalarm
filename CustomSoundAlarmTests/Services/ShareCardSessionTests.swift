import Testing
import Foundation
@testable import CustomSoundAlarm

/// 共有カードの登録判断（#410）。
@MainActor
@Suite(.serialized)
struct ShareCardSessionTests {

    @Test
    func aFailedScheduleFallsBackToTheApp() async throws {
        let source = try #require(
            Bundle.main.url(forResource: "PresetMarimba", withExtension: "caf")
        )
        var attempted = false
        let session = ShareCardSession(
            sourceURL: source,
            displayName: "Fallback test",
            kind: .audio,
            authorizationOverride: .notDetermined,
            scheduleAction: { _, _, _ in
                attempted = true
                return ShareCardScheduleOutcome(alarmID: nil, errorCode: "1")
            }
        )
        await session.load()
        #expect(session.phase == .ready)
        #expect(session.authorization == .notDetermined)

        let result = await session.create()
        #expect(attempted)
        #expect(result == .needsApp)
        #expect(AppGroup.pendingShareAlarm != nil)

        if let fileName = AppGroup.pendingShareAlarm?.sound.fileName {
            try? AudioConverter.shared.deleteSound(fileName: fileName)
        }
        AppGroup.pendingShareAlarm = nil
        _ = AlarmEventBuffer.dequeueAll()
    }

    @Test
    func authStatesHaveStableRawValues() {
        #expect(ShareCardAlarmAuthorization.authorized.rawValue == "authorized")
        #expect(ShareCardAlarmAuthorization.denied.rawValue == "denied")
        #expect(ShareCardAlarmAuthorization.notDetermined.rawValue == "not_determined")
        #expect(ShareCardAlarmAuthorization.unknown.rawValue == "unknown")
    }

    @Test
    func shareCardAnalyticsCarryAuthStateAndScheduleError() {
        let shown = ShareCardAnalytics.shownEvent(
            media: "audio",
            durationBucket: "under_30s",
            authorization: .notDetermined
        )
        #expect(shown.properties["auth_state"] == "not_determined")

        let dismissed = ShareCardAnalytics.dismissedEvent(
            secondsFromOpen: 4,
            via: "permission",
            scheduleError: "1"
        )
        #expect(dismissed.properties["reason"] == "permission")
        #expect(dismissed.properties["schedule_error"] == "1")
    }
}

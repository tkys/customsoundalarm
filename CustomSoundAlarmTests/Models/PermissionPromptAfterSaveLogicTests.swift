import Testing
import Foundation
@testable import CustomSoundAlarm

/// 保存後に許可を確かめる判定（#383）。
struct PermissionPromptAfterSaveLogicTests {

    // MARK: - 何をするか

    @Test
    func deniedWithoutRecordShowsSettingsSheet() {
        let decision = PermissionPromptAfterSaveLogic.decide(
            status: .denied,
            hasPrompted: false
        )
        #expect(decision.action == .settingsSheet)
        #expect(decision.clearsRecord == false)
    }

    @Test
    func deniedAfterRecordDoesNothing() {
        let decision = PermissionPromptAfterSaveLogic.decide(
            status: .denied,
            hasPrompted: true
        )
        #expect(decision.action == .none)
        #expect(decision.clearsRecord == false)
    }

    @Test
    func notDeterminedRequestsAuthorization() {
        let decision = PermissionPromptAfterSaveLogic.decide(
            status: .notDetermined,
            hasPrompted: false
        )
        #expect(decision.action == .requestAuthorization)
        #expect(decision.clearsRecord == false)
    }

    @Test
    func authorizedDoesNothingAndClearsRecord() {
        let decision = PermissionPromptAfterSaveLogic.decide(
            status: .authorized,
            hasPrompted: true
        )
        #expect(decision.action == .none)
        #expect(decision.clearsRecord == true)
    }

    @Test
    func unknownStatusDoesNothing() {
        #expect(
            PermissionPromptAfterSaveLogic.decide(
                status: .unknown,
                hasPrompted: false
            ).action == .none
        )
        #expect(
            PermissionPromptAfterSaveLogic.decide(
                status: .requestFailed,
                hasPrompted: false
            ).action == .none
        )
    }

    // MARK: - 保存後の1文（#289）

    @Test
    func untilRingIsOnlyShownWhenAuthorized() {
        #expect(
            PermissionPromptAfterSaveLogic.showsUntilRing(status: .authorized)
        )
        #expect(
            !PermissionPromptAfterSaveLogic.showsUntilRing(status: .denied)
        )
        #expect(
            !PermissionPromptAfterSaveLogic.showsUntilRing(status: .notDetermined)
        )
        #expect(
            !PermissionPromptAfterSaveLogic.showsUntilRing(status: .unknown)
        )
    }

    // MARK: - 許可ダイアログの結果

    @Test
    func onlyDenialIsRecordedAfterTheDialog() {
        #expect(
            PermissionPromptAfterSaveLogic.recordsAfterAuthorizationRequest(
                granted: false
            )
        )
        #expect(
            !PermissionPromptAfterSaveLogic.recordsAfterAuthorizationRequest(
                granted: true
            )
        )
    }
}

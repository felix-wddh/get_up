import AppIntents
import AlarmKit
import ActivityKit

/// App Intent triggered by the custom alarm action.
/// This opens the app and initiates NFC scanning without stopping the alarm.
/// Must conform to LiveActivityIntent for AlarmKit integration
struct ScanTagIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Scan GetUp Tag"
    static var description = IntentDescription("Open GetUp and scan your NFC tag")
    
    /// This is crucial - opens the app when the intent runs
    static var openAppWhenRun: Bool = true
    
    /// The alarm ID to stop
    @Parameter(title: "Alarm ID")
    var alarmId: String

    @Parameter(title: "Verification Alarm ID")
    var verificationAlarmId: String
    
    init() {
        self.alarmId = ""
        self.verificationAlarmId = ""
    }
    
    init(alarmId: String) {
        self.alarmId = alarmId
        self.verificationAlarmId = alarmId
    }

    init(alarmId: String, verificationAlarmId: String) {
        self.alarmId = alarmId
        self.verificationAlarmId = verificationAlarmId
    }
    
    @MainActor
    func perform() async throws -> some IntentResult {
        print("🔔 ScanTagIntent triggered for alarm: \(alarmId)")
        
        // Trigger NFC scan in the app. Do not stop the system alarm here;
        // NFCScanView stops it only after the registered tag verifies.
        AppState.shared.triggerNFCScan(
            alarmId: alarmId,
            verificationAlarmId: verificationAlarmId.isEmpty ? alarmId : verificationAlarmId
        )
        
        return .result()
    }
}

struct StopRequiresNFCIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Scan NFC Required"
    static var description = IntentDescription("Open GetUp because this alarm requires an NFC scan")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Alarm ID")
    var alarmId: String

    @Parameter(title: "Verification Alarm ID")
    var verificationAlarmId: String

    init() {
        self.alarmId = ""
        self.verificationAlarmId = ""
    }

    init(alarmId: String) {
        self.alarmId = alarmId
        self.verificationAlarmId = alarmId
    }

    init(alarmId: String, verificationAlarmId: String) {
        self.alarmId = alarmId
        self.verificationAlarmId = verificationAlarmId
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let verificationId = verificationAlarmId.isEmpty ? alarmId : verificationAlarmId

        if AppState.shared.isNFCVerified(alarmId: alarmId) {
            print("✅ Stop allowed after NFC verification for alarm: \(alarmId)")
            return .result()
        }

        print("🔒 Stop converted into NFC scan + re-arm for alarm: \(alarmId)")
        AppState.shared.triggerNFCScan(alarmId: alarmId, verificationAlarmId: verificationId)

        guard let originalAlarmId = UUID(uuidString: verificationId) else {
            throw StopRequiresNFCError()
        }

        do {
            let rearmedAlarmId = try await AlarmService.shared.rearmStoppedAlarmForNFC(
                verificationAlarmId: originalAlarmId
            )
            AppState.shared.retargetPendingNFCScan(
                alarmId: rearmedAlarmId.uuidString,
                verificationAlarmId: verificationId
            )
        } catch {
            print("❌ Failed to re-arm NFC-required alarm after stop swipe: \(error)")
            throw StopRequiresNFCError()
        }

        return .result()
    }
}

struct StopRequiresNFCError: LocalizedError {
    var errorDescription: String? {
        "Scan your GetUp NFC tag to stop this alarm."
    }
}

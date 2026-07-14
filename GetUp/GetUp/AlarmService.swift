import Foundation
import AlarmKit
import ActivityKit
import AppIntents
import SwiftUI

// MARK: - Alarm Metadata

/// Custom metadata for GetUp alarms
struct GetUpAlarmMetadata: AlarmMetadata {
    var alarmEntityId: String  // Link back to SwiftData entity
    var label: String
    var requiresNFC: Bool
    var tagHash: String?
    
    init(alarmEntityId: String, label: String = "GetUp Alarm", requiresNFC: Bool = true, tagHash: String? = nil) {
        self.alarmEntityId = alarmEntityId
        self.label = label
        self.requiresNFC = requiresNFC
        self.tagHash = tagHash
    }
}

// MARK: - Errors

/// Raised when an alarm can't be scheduled because AlarmKit isn't authorized.
/// Distinct from a generic AlarmKit failure so call sites can show the
/// "enable alarms in Settings" path instead of failing silently.
enum AlarmAuthError: LocalizedError {
    case notAuthorized

    var errorDescription: String? {
        "Alarms are turned off. Enable them in Settings so GetUp can wake you."
    }
}

// MARK: - Alarm Service

/// Service for managing alarms via AlarmKit (iOS 26)
@MainActor
final class AlarmService: ObservableObject {
    static let shared = AlarmService()
    
    @Published var authorizationState: AlarmManager.AuthorizationState = .notDetermined
    @Published var scheduledCount: Int = 0
    
    private let manager = AlarmManager.shared
    
    private init() {
        // Sync authorization state
        authorizationState = manager.authorizationState
        
        Task {
            await refreshCount()
        }
    }
    
    // MARK: - Authorization
    
    /// Request AlarmKit authorization
    func requestAuthorization() async throws -> AlarmManager.AuthorizationState {
        let state = try await manager.requestAuthorization()
        authorizationState = state
        return state
    }
    
    /// Check current authorization
    func checkAuthorization() {
        authorizationState = manager.authorizationState
    }

    /// Single choke-point that every scheduling path funnels through. Requests
    /// authorization once if it's still undetermined, then throws
    /// `AlarmAuthError.notAuthorized` if the user hasn't granted it. This makes
    /// a missing permission fail *loudly* instead of an alarm silently never
    /// being scheduled.
    @discardableResult
    func ensureAuthorized() async throws -> AlarmManager.AuthorizationState {
        var state = manager.authorizationState
        if state == .notDetermined {
            state = try await manager.requestAuthorization()
        }
        authorizationState = state
        guard state == .authorized else {
            throw AlarmAuthError.notAuthorized
        }
        return state
    }
    
    // MARK: - Schedule Alarm
    
    /// Schedule a system alarm for an AlarmEntity
    func scheduleAlarm(for entity: AlarmEntity) async throws -> UUID {
        // Never schedule without authorization — otherwise the alarm silently
        // never rings. Throws AlarmAuthError.notAuthorized if not granted.
        try await ensureAuthorized()

        let alarmId = UUID()
        
        // Calculate time for the alarm
        let time = AlarmKit.Alarm.Schedule.Relative.Time(
            hour: entity.hour,
            minute: entity.minute
        )
        
        // Build recurrence from repeat days
        let recurrence: AlarmKit.Alarm.Schedule.Relative.Recurrence
        if entity.repeatDays.isRepeating {
            let weekdays = entity.repeatDays.weekdays.compactMap { dayNumber -> Locale.Weekday? in
                switch dayNumber {
                case 1: return .sunday
                case 2: return .monday
                case 3: return .tuesday
                case 4: return .wednesday
                case 5: return .thursday
                case 6: return .friday
                case 7: return .saturday
                default: return nil
                }
            }
            recurrence = .weekly(weekdays)
        } else {
            recurrence = .never
        }
        
        // Create schedule
        let schedule = AlarmKit.Alarm.Schedule.relative(.init(time: time, repeats: recurrence))
        
        // Create presentation — the system-level alarm popup users see when
        // the alarm fires. Falls back to the spec'd attention-grabbing copy
        // when no custom label is set on the alarm.
        let alertTitle = entity.label.isEmpty ? "Get the fuck up!" : entity.label
        let scanButton = AlarmButton(
            text: "Scan NFC to stop alarm",
            textColor: .white,
            systemImageName: "sensor.tag.radiowaves.forward"
        )
        let alertPresentation = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: alertTitle),
            secondaryButton: scanButton,
            secondaryButtonBehavior: .custom
        )
        
        let presentation = AlarmPresentation(
            alert: alertPresentation
        )
        
        // Create attributes with metadata
        let metadata = GetUpAlarmMetadata(
            alarmEntityId: entity.id.uuidString,
            label: entity.label,
            requiresNFC: entity.requiresNFC,
            tagHash: entity.tagIdentifierHash
        )
        
        let attributes = AlarmAttributes<GetUpAlarmMetadata>(
            presentation: presentation,
            metadata: metadata,
            tintColor: .cyan
        )
        
        // Custom action that opens GetUp into NFC scanning. It is deliberately
        // not the stop intent: the alarm is stopped only after NFC verifies.
        let scanIntent = ScanTagIntent(
            alarmId: alarmId.uuidString,
            verificationAlarmId: alarmId.uuidString
        )
        let guardedStopIntent = StopRequiresNFCIntent(
            alarmId: alarmId.uuidString,
            verificationAlarmId: alarmId.uuidString
        )
        
        // Create configuration
        let configuration = AlarmManager.AlarmConfiguration<GetUpAlarmMetadata>.alarm(
            schedule: schedule,
            attributes: attributes,
            stopIntent: guardedStopIntent,
            secondaryIntent: scanIntent
        )
        
        // Schedule the alarm
        let alarm = try await manager.schedule(id: alarmId, configuration: configuration)

        print("⏰ Scheduled alarm \(alarm.id) for \(entity.hour):\(String(format: "%02d", entity.minute))")

        // Pre-register the backup chain with the system. This takes the app
        // out of the critical path: even if the user stop-swipes the main
        // alarm and force-kills GetUp, the next chain link fires because it
        // already lives in alarmd. Only NFC verification cancels the chain.
        if entity.requiresNFC {
            entity.backupAlarmIds = await scheduleBackupChain(for: entity, mainAlarmId: alarmId)
        }

        await refreshCount()
        return alarmId
    }

    // MARK: - Backup Chain

    /// How many system-owned backup alarms follow the main one, and how far
    /// apart they fire. Together they cover the window in which a stop-swipe
    /// plus app-kill could otherwise silence the alarm for good.
    static let backupChainLength = 5
    static let backupChainInterval: TimeInterval = 45

    /// Schedule the backup chain for the entity's next fire date. Each link
    /// is a fixed-date AlarmKit alarm carrying the same NFC-guarded intents
    /// as the main alarm; `verificationAlarmId` points at the main system
    /// alarm so the bound tag hash resolves correctly.
    private func scheduleBackupChain(for entity: AlarmEntity, mainAlarmId: UUID) async -> [UUID] {
        guard let fireDate = entity.nextFireDate else {
            print("⚠️ No next fire date — skipping backup chain for \(mainAlarmId)")
            return []
        }

        var ids: [UUID] = []
        for link in 1...Self.backupChainLength {
            let linkDate = fireDate.addingTimeInterval(TimeInterval(link) * Self.backupChainInterval)
            let linkId = UUID()
            let configuration = nfcGuardedConfiguration(
                alarmId: linkId,
                verificationAlarmId: mainAlarmId,
                schedule: .fixed(linkDate),
                title: entity.label.isEmpty ? "Get the fuck up!" : entity.label
            )
            do {
                let alarm = try await manager.schedule(id: linkId, configuration: configuration)
                ids.append(alarm.id)
            } catch {
                print("❌ Failed to schedule backup link \(link) for \(mainAlarmId): \(error)")
            }
        }

        registerBackupIds(ids)
        print("⛓️ Scheduled \(ids.count)-link backup chain for alarm \(mainAlarmId)")
        return ids
    }

    /// Cancel every remaining link of an entity's backup chain. Called after
    /// NFC verification and whenever the alarm is disabled, edited or deleted.
    func cancelBackupChain(for entity: AlarmEntity) {
        let ids = entity.backupAlarmIds
        guard !ids.isEmpty else { return }

        for id in ids {
            try? manager.cancel(id: id)
        }
        unregisterBackupIds(ids)
        entity.backupAlarmIds = []
        print("⛓️ Cancelled \(ids.count) backup alarms")

        Task {
            await refreshCount()
        }
    }

    /// Full post-verification teardown: stop the ringing alarm, dissolve the
    /// backup chain, and — for repeating alarms — immediately pre-register a
    /// fresh chain for the next occurrence.
    func completeVerifiedStop(for entity: AlarmEntity?, ringingAlarmId: UUID) async {
        do {
            try stopAlarm(id: ringingAlarmId)
        } catch {
            print("❌ Failed to stop ringing alarm \(ringingAlarmId): \(error)")
        }

        guard let entity else { return }
        cancelBackupChain(for: entity)

        if entity.repeatDays.isRepeating, entity.isEnabled, let mainId = entity.systemAlarmId {
            entity.backupAlarmIds = await scheduleBackupChain(for: entity, mainAlarmId: mainId)
        }
    }

    /// Track which system alarm IDs are chain links so the published
    /// `scheduledCount` ("N active" in the UI) only counts user-visible
    /// alarms. Persisted in UserDefaults to survive relaunches.
    private static let backupRegistryKey = "backupAlarmIdRegistry"

    private var backupIdRegistry: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.backupRegistryKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: Self.backupRegistryKey) }
    }

    private func registerBackupIds(_ ids: [UUID]) {
        backupIdRegistry.formUnion(ids.map(\.uuidString))
    }

    private func unregisterBackupIds(_ ids: [UUID]) {
        backupIdRegistry.subtract(ids.map(\.uuidString))
    }

    /// Shared NFC-guarded alarm configuration: system popup with the "Scan
    /// NFC" secondary button, guarded stop intent, scan intent. Used by the
    /// backup chain and the post-stop re-arm.
    private func nfcGuardedConfiguration(
        alarmId: UUID,
        verificationAlarmId: UUID,
        schedule: AlarmKit.Alarm.Schedule,
        title: String = "Scan NFC to stop alarm"
    ) -> AlarmManager.AlarmConfiguration<GetUpAlarmMetadata> {
        let scanButton = AlarmButton(
            text: "Scan NFC to stop alarm",
            textColor: .white,
            systemImageName: "sensor.tag.radiowaves.forward"
        )
        let alertPresentation = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: title),
            secondaryButton: scanButton,
            secondaryButtonBehavior: .custom
        )
        let presentation = AlarmPresentation(alert: alertPresentation)

        let metadata = GetUpAlarmMetadata(
            alarmEntityId: verificationAlarmId.uuidString,
            label: "GetUp",
            requiresNFC: true,
            tagHash: nil
        )

        let attributes = AlarmAttributes<GetUpAlarmMetadata>(
            presentation: presentation,
            metadata: metadata,
            tintColor: .cyan
        )

        let scanIntent = ScanTagIntent(
            alarmId: alarmId.uuidString,
            verificationAlarmId: verificationAlarmId.uuidString
        )
        let guardedStopIntent = StopRequiresNFCIntent(
            alarmId: alarmId.uuidString,
            verificationAlarmId: verificationAlarmId.uuidString
        )

        return AlarmManager.AlarmConfiguration<GetUpAlarmMetadata>.alarm(
            schedule: schedule,
            attributes: attributes,
            stopIntent: guardedStopIntent,
            secondaryIntent: scanIntent
        )
    }
    
    /// Cancel a system alarm
    func cancelAlarm(id: UUID) throws {
        try manager.cancel(id: id)
        unregisterBackupIds([id])
        print("🗑️ Cancelled alarm \(id)")

        Task {
            await refreshCount()
        }
    }

    /// Stop a currently ringing system alarm after NFC verification.
    func stopAlarm(id: UUID) throws {
        do {
            try manager.stop(id: id)
            print("🛑 Stopped alarm \(id) after NFC verification")
        } catch {
            print("⚠️ Stop failed for alarm \(id), cancelling instead: \(error)")
            try manager.cancel(id: id)
            print("🗑️ Cancelled alarm \(id) after NFC verification")
        }
        unregisterBackupIds([id])

        Task {
            await refreshCount()
        }
    }

    /// Re-arm an alarm immediately after a system stop swipe. This keeps the
    /// swipe non-final while iOS still owns the unavoidable stop control.
    /// The pre-scheduled backup chain covers the case where this re-arm never
    /// runs (e.g. the app process is killed before the intent executes) —
    /// this call just closes the gap down to ~1 second.
    func rearmStoppedAlarmForNFC(verificationAlarmId: UUID) async throws -> UUID {
        let alarmId = UUID()
        let configuration = nfcGuardedConfiguration(
            alarmId: alarmId,
            verificationAlarmId: verificationAlarmId,
            schedule: .fixed(Date().addingTimeInterval(1))
        )

        let alarm = try await manager.schedule(id: alarmId, configuration: configuration)
        // Transient — keep it out of the user-visible "N active" count.
        registerBackupIds([alarm.id])
        print("🔁 Re-armed NFC-required alarm \(alarm.id) for verification alarm \(verificationAlarmId)")

        await refreshCount()
        return alarm.id
    }
    
    /// Cancel alarm by entity, including its backup chain
    func cancelAlarm(for entity: AlarmEntity) throws {
        cancelBackupChain(for: entity)
        guard let systemId = entity.systemAlarmId else {
            print("⚠️ No system alarm ID for entity \(entity.id)")
            return
        }
        try cancelAlarm(id: systemId)
    }

    /// Cancel all system alarms
    func cancelAll() async {
        do {
            let alarms = try manager.alarms
            for alarm in alarms {
                try manager.cancel(id: alarm.id)
            }
            print("🗑️ Cancelled \(alarms.count) alarms")
        } catch {
            print("❌ Failed to cancel alarms: \(error)")
        }
        backupIdRegistry = []
        await refreshCount()
    }
    
    // MARK: - Sync with SwiftData
    
    /// Sync all enabled alarms from SwiftData to AlarmKit
    func syncAlarms(entities: [AlarmEntity]) async {
        // First cancel all existing alarms
        await cancelAll()
        
        // Schedule enabled alarms
        for entity in entities where entity.isEnabled {
            do {
                let systemId = try await scheduleAlarm(for: entity)
                entity.systemAlarmId = systemId
            } catch {
                print("❌ Failed to schedule alarm for \(entity.id): \(error)")
            }
        }
        
        print("✅ Synced \(entities.filter { $0.isEnabled }.count) alarms to AlarmKit")
    }
    
    // MARK: - Query
    
    /// Get all scheduled system alarms
    func getScheduledAlarms() throws -> [AlarmKit.Alarm] {
        return try manager.alarms
    }
    
    /// Refresh scheduled count. Backup-chain links and transient re-arms are
    /// excluded so the UI's "N active" reflects user-visible alarms only.
    private func refreshCount() async {
        do {
            let alarms = try manager.alarms
            let backups = backupIdRegistry
            scheduledCount = alarms.filter { !backups.contains($0.id.uuidString) }.count
        } catch {
            print("❌ Failed to fetch alarms: \(error)")
            scheduledCount = 0
        }
    }
}

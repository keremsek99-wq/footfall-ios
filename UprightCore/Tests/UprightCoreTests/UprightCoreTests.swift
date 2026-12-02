import XCTest
@testable import UprightCore

final class AlarmIdentityTests: XCTestCase {
    func testUUIDVersion5MatchesRFC4122Vector() {
        let dns = UUID(uuidString: "6BA7B810-9DAD-11D1-80B4-00C04FD430C8")!
        let derived = AlarmIdentity.uuidV5(namespace: dns, name: "www.example.com")
        XCTAssertEqual(derived.uuidString.lowercased(), "2ed6657d-e927-568b-95e1-2665a8aea6a2")
    }

    func testBackupIdentityIsStableAndChangesWithTheMinute() {
        let alarm = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let first = AlarmIdentity.backup(alarmID: alarm, dayKey: "2026-12-02", hour: 6, minute: 30, index: 1)
        let again = AlarmIdentity.backup(alarmID: alarm, dayKey: "2026-12-02", hour: 6, minute: 30, index: 1)
        let moved = AlarmIdentity.backup(alarmID: alarm, dayKey: "2026-12-02", hour: 6, minute: 31, index: 1)
        XCTAssertEqual(first, again)
        XCTAssertNotEqual(first, moved)
    }
}

final class BackupPlannerTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ text: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)!
    }

    func testTomorrowStillGetsABackupChainWhenTodayHasAlreadyFired() {
        let now = date("2026-12-01T22:00:00Z")
        let slots = BackupPlanner.occurrences(
            hour: 6,
            minute: 30,
            weekdays: [1, 2, 3, 4, 5, 6, 7],
            now: now,
            calendar: calendar,
            horizonDays: 7
        )
        let dayKeys = slots.map(\.dayKey)
        XCTAssertFalse(dayKeys.contains("2026-12-01"))
        XCTAssertEqual(dayKeys.first, "2026-12-02")
        XCTAssertEqual(dayKeys, [
            "2026-12-02", "2026-12-03", "2026-12-04", "2026-12-05", "2026-12-06", "2026-12-07"
        ])

        let plan = ArmingPlan.make(
            alarmID: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            hour: 6,
            minute: 30,
            weekdays: [1, 2, 3, 4, 5, 6, 7],
            now: now,
            calendar: calendar,
            lead: 0
        )
        let tuesdayBackups = plan.filter { $0.kind == .backup && $0.dayKey == "2026-12-02" }
        XCTAssertEqual(tuesdayBackups.count, 5)
        XCTAssertEqual(
            tuesdayBackups.compactMap(\.fireDate),
            [
                date("2026-12-02T06:32:00Z"),
                date("2026-12-02T06:34:00Z"),
                date("2026-12-02T06:36:00Z"),
                date("2026-12-02T06:38:00Z"),
                date("2026-12-02T06:40:00Z")
            ]
        )
    }

    func testOneShotDoesNotFanOutAcrossTheHorizon() {
        let now = date("2026-12-01T05:00:00Z")
        let slots = BackupPlanner.occurrences(
            hour: 6,
            minute: 30,
            weekdays: [],
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(slots.map(\.dayKey), ["2026-12-01"])
    }

    func testPastBackupsKeepTheirIndexWhenLaterOnesRemain() {
        let occurrence = date("2026-12-02T06:30:00Z")
        let now = date("2026-12-02T06:33:00Z")
        let remaining = BackupPlanner.backupDates(after: occurrence, now: now, lead: 0)
        XCTAssertEqual(remaining.map(\.index), [2, 3, 4, 5])
        XCTAssertEqual(remaining.first?.fire, date("2026-12-02T06:34:00Z"))
    }

    func testWeekdaysSkipDaysThatAreNotSelected() {
        let now = date("2026-12-04T12:00:00Z") // Friday
        let slots = BackupPlanner.occurrences(
            hour: 7,
            minute: 0,
            weekdays: [2, 3, 4, 5, 6],
            now: now,
            calendar: calendar,
            horizonDays: 7
        )
        XCTAssertEqual(slots.map(\.dayKey), ["2026-12-07", "2026-12-08", "2026-12-09", "2026-12-10"])
    }

    func testCompletedMorningDropsThatDaysBackupsOnly() {
        let now = date("2026-12-02T06:41:00Z")
        let plan = ArmingPlan.make(
            alarmID: UUID(),
            hour: 6,
            minute: 30,
            weekdays: [1, 2, 3, 4, 5, 6, 7],
            now: now,
            calendar: calendar,
            excludeBackupDayKeys: ["2026-12-02"],
            lead: 0
        )
        XCTAssertFalse(plan.contains { $0.kind == .backup && $0.dayKey == "2026-12-02" })
        XCTAssertTrue(plan.contains { $0.kind == .backup && $0.dayKey == "2026-12-03" })
        XCTAssertEqual(plan.filter { $0.kind == .main }.count, 1)
    }

    func testCapKeepsTheSoonestFixedAlarmsAndEveryMain() {
        let now = date("2026-12-01T00:00:00Z")
        let first = UUID()
        let second = UUID()
        let combined = ArmingPlan.make(alarmID: first, hour: 6, minute: 0, weekdays: [1, 2, 3, 4, 5, 6, 7], now: now, calendar: calendar, lead: 0)
            + ArmingPlan.make(alarmID: second, hour: 7, minute: 0, weekdays: [1, 2, 3, 4, 5, 6, 7], now: now, calendar: calendar, lead: 0)
        let capped = ArmingPlan.capFixed(combined, limit: 3)
        XCTAssertEqual(capped.kept.filter { $0.kind == .main }.count, 2)
        XCTAssertEqual(capped.kept.filter { $0.kind != .main }.count, 3)
        XCTAssertGreaterThan(capped.dropped, 0)
        XCTAssertEqual(capped.kept.filter { $0.kind == .backup }.first?.fireDate, date("2026-12-01T06:02:00Z"))
    }
}

final class AlarmReconcilerTests: XCTestCase {
    func testAlertingAlarmIsNotCancelledDuringMaintenance() {
        let ringing = UUID()
        let stale = UUID()
        let desired = DesiredAlarm(id: UUID(), fingerprint: "main|6:30|")
        let actions = AlarmReconciler.plan(
            desired: [desired],
            live: [
                LiveAlarm(id: ringing, fingerprint: "backup|old", isAlerting: true),
                LiveAlarm(id: stale, fingerprint: "backup|old", isAlerting: false)
            ]
        )
        XCTAssertEqual(actions.first { $0.id == ringing }?.kind, .leave)
        XCTAssertEqual(actions.first { $0.id == stale }?.kind, .cancel)
        XCTAssertEqual(actions.first { $0.id == desired.id }?.kind, .schedule)
    }

    func testUnchangedFingerprintIsLeftAlone() {
        let id = UUID()
        let actions = AlarmReconciler.plan(
            desired: [DesiredAlarm(id: id, fingerprint: "main|6:30|2")],
            live: [LiveAlarm(id: id, fingerprint: "main|6:30|2", isAlerting: false)]
        )
        XCTAssertEqual(actions, [ReconcileAction(id: id, kind: .leave)])
    }

    func testChangedFingerprintReschedulesTheSameID() {
        let id = UUID()
        let actions = AlarmReconciler.plan(
            desired: [DesiredAlarm(id: id, fingerprint: "main|7:00|2")],
            live: [LiveAlarm(id: id, fingerprint: "main|6:30|2", isAlerting: false)]
        )
        XCTAssertEqual(actions, [ReconcileAction(id: id, kind: .schedule)])
    }

    func testDismissStopsAlertingAlarmsAndCancelsTheRest() {
        let ringing = UUID()
        let waiting = UUID()
        let actions = AlarmReconciler.dismiss([ringing, waiting], alerting: [ringing])
        XCTAssertEqual(actions, [
            ReconcileAction(id: ringing, kind: .stop),
            ReconcileAction(id: waiting, kind: .cancel)
        ])
    }
}

final class BackupArmingTests: XCTestCase {
    func testFailedScheduleKeepsThePreviousChain() {
        let previous = UUID()
        let wanted = UUID()
        let until = Date(timeIntervalSince1970: 500)
        let merged = BackupArmingPlan.merge(
            previous: [previous],
            previousUntil: until,
            desired: [BackupAttempt(id: wanted, fire: Date(timeIntervalSince1970: 800), alerting: false, scheduled: false)],
            alerting: []
        )
        XCTAssertEqual(merged.ids, [previous])
        XCTAssertEqual(merged.cancel, [])
        XCTAssertEqual(merged.until, until)
    }

    func testASuccessfulBackupCancelsOnlyTheOldIds() {
        let old = UUID()
        let kept = UUID()
        let failed = UUID()
        let fire = Date(timeIntervalSince1970: 900)
        let merged = BackupArmingPlan.merge(
            previous: [old, kept],
            previousUntil: Date(timeIntervalSince1970: 100),
            desired: [
                BackupAttempt(id: kept, fire: fire, alerting: false, scheduled: true),
                BackupAttempt(id: failed, fire: Date(timeIntervalSince1970: 1_000), alerting: false, scheduled: false)
            ],
            alerting: []
        )
        XCTAssertEqual(merged.ids, [kept, old])
        XCTAssertEqual(merged.cancel, [])
        XCTAssertEqual(merged.until, Date(timeIntervalSince1970: 100))
    }

    func testOldChainIsCancelledOnlyAfterEveryReplacementSucceeds() {
        let old = UUID()
        let first = UUID()
        let second = UUID()
        let firstFire = Date(timeIntervalSince1970: 900)
        let secondFire = Date(timeIntervalSince1970: 1_020)
        let merged = BackupArmingPlan.merge(
            previous: [old],
            previousUntil: Date(timeIntervalSince1970: 100),
            desired: [
                BackupAttempt(id: first, fire: firstFire, alerting: false, scheduled: true),
                BackupAttempt(id: second, fire: secondFire, alerting: false, scheduled: true)
            ],
            alerting: []
        )
        XCTAssertEqual(merged.ids, [first, second])
        XCTAssertEqual(merged.cancel, [old])
        XCTAssertEqual(merged.until, secondFire)
    }

    func testOpenKeepsAStoredChainWhenTheReplacementScheduleFails() {
        let oldBackup = UUID()
        let newBackup = UUID()
        let main = UUID()
        let desired = [
            DesiredAlarm(id: main, fingerprint: "main|8:0|2"),
            DesiredAlarm(id: newBackup, fingerprint: "backup|2026-12-02|8:0|1")
        ]
        let live = [
            LiveAlarm(id: main, fingerprint: "main|8:0|2", isAlerting: false),
            LiveAlarm(id: oldBackup, fingerprint: ScheduleMatch.unmatched, isAlerting: false)
        ]
        let actions = AlarmReconciler.plan(desired: desired, live: live)
        let proposed = actions.filter { $0.kind == .cancel }.map(\.id)
        XCTAssertEqual(proposed, [oldBackup])
        XCTAssertEqual(actions.first { $0.id == newBackup }?.kind, .schedule)
        let held = BackupChainGuard.cancellable(
            proposed: proposed,
            protected: [oldBackup],
            needed: [newBackup],
            scheduled: []
        )
        XCTAssertEqual(held, [])
        let released = BackupChainGuard.cancellable(
            proposed: proposed,
            protected: [oldBackup],
            needed: [newBackup],
            scheduled: [newBackup]
        )
        XCTAssertEqual(released, [oldBackup])
    }

    func testAnEmptyPlanCancelsQuietBackupsAndLeavesARingingOne() {
        let quiet = UUID()
        let ringing = UUID()
        let merged = BackupArmingPlan.merge(
            previous: [quiet, ringing],
            previousUntil: Date(timeIntervalSince1970: 100),
            desired: [],
            alerting: [ringing]
        )
        XCTAssertEqual(merged.ids, [ringing])
        XCTAssertEqual(merged.cancel, [quiet])
        XCTAssertNil(merged.until)
    }

    func testCoverageRequiresABackupAfterTheNextMainFire() {
        let next = Date(timeIntervalSince1970: 1_000)
        XCTAssertFalse(BackupCoverage.coversNextMorning(backupUntil: nil, nextFire: next))
        XCTAssertFalse(BackupCoverage.coversNextMorning(backupUntil: next, nextFire: next))
        XCTAssertFalse(BackupCoverage.coversNextMorning(backupUntil: next.addingTimeInterval(-1), nextFire: next))
        XCTAssertTrue(BackupCoverage.coversNextMorning(backupUntil: next.addingTimeInterval(120), nextFire: next))
    }
}

final class WakeCheckRetentionTests: XCTestCase {
    private let alarmID = UUID(uuidString: "CCCCCCCC-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!

    private func held(fire: TimeInterval) -> HeldWakeCheck {
        HeldWakeCheck(alarmID: alarmID, fireDate: Date(timeIntervalSince1970: fire))
    }

    func testRevokeKeepsAFutureWakeCheckAndCancelsTheQuietAlarm() {
        let pending = held(fire: 1_800_000_300)
        let now = pending.fireDate.addingTimeInterval(-120)
        let decision = WakeCheckRetention.revoke(held: pending, now: now, ringing: false)
        XCTAssertEqual(decision.kept, pending)
        XCTAssertTrue(decision.cancelQuietAlarm)
    }

    func testReturnReschedulesTheSameFutureWakeCheck() {
        let pending = held(fire: 1_800_000_300)
        let now = pending.fireDate.addingTimeInterval(-30)
        let decision = WakeCheckRetention.restore(held: pending, now: now, ringing: false)
        XCTAssertEqual(decision, .reschedule(pending))
    }

    func testBriefLossOfProKeepsThePendingWakeCheckThenReschedulesIt() {
        let pending = held(fire: 1_800_000_300)
        let during = pending.fireDate.addingTimeInterval(-90)
        let revoked = WakeCheckRetention.revoke(held: pending, now: during, ringing: false)
        XCTAssertEqual(revoked.kept, pending)
        XCTAssertTrue(revoked.cancelQuietAlarm)
        let returned = WakeCheckRetention.restore(held: revoked.kept, now: during.addingTimeInterval(1), ringing: false)
        XCTAssertEqual(returned, .reschedule(pending))
    }

    func testRingingWakeCheckIsLeftAlone() {
        let pending = held(fire: 1_800_000_300)
        let revoked = WakeCheckRetention.revoke(held: pending, now: pending.fireDate, ringing: true)
        XCTAssertEqual(revoked.kept, pending)
        XCTAssertFalse(revoked.cancelQuietAlarm)
        XCTAssertEqual(
            WakeCheckRetention.restore(held: revoked.kept, now: pending.fireDate, ringing: true),
            .leaveRinging(pending)
        )
    }

    func testExpiredQuietWakeCheckIsDropped() {
        let pending = held(fire: 1_800_000_300)
        let later = pending.fireDate.addingTimeInterval(1)
        let revoked = WakeCheckRetention.revoke(held: pending, now: later, ringing: false)
        XCTAssertNil(revoked.kept)
        XCTAssertTrue(revoked.cancelQuietAlarm)
        XCTAssertEqual(WakeCheckRetention.restore(held: pending, now: later, ringing: false), .clear)
        let atFire = WakeCheckRetention.restore(held: pending, now: pending.fireDate, ringing: false)
        XCTAssertEqual(atFire, .clear)
    }

    func testMissingWakeCheckIsLeftMissing() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let revoked = WakeCheckRetention.revoke(held: nil, now: now, ringing: false)
        XCTAssertNil(revoked.kept)
        XCTAssertFalse(revoked.cancelQuietAlarm)
        XCTAssertEqual(WakeCheckRetention.restore(held: nil, now: now, ringing: false), .clear)
    }

    func testParentAlarmIsTheOneThatDerivedTheWakeID() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let parent = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let other = UUID(uuidString: "BBBBBBBB-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let scheduledAt = Date(timeIntervalSince1970: 1_800_000_000)
        let wakeID = AlarmIdentity.wake(alarmID: parent, dayKey: DayKey.make(scheduledAt, calendar: calendar))
        XCTAssertEqual(
            WakeCheckLink.parentID(wakeID: wakeID, alarmIDs: [other, parent], scheduledAt: scheduledAt, calendar: calendar),
            parent
        )
        XCTAssertNil(
            WakeCheckLink.parentID(wakeID: wakeID, alarmIDs: [other], scheduledAt: scheduledAt, calendar: calendar)
        )
    }
}

final class ScheduleMatchTests: XCTestCase {
    private func main(hour: Int, minute: Int, weekdays: Set<Int>) -> PlannedAlarm {
        let days = weekdays.sorted().map(String.init).joined(separator: ",")
        return PlannedAlarm(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            ownerID: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            kind: .main,
            fingerprint: "main|\(hour):\(minute)|\(days)",
            fireDate: nil,
            dayKey: nil
        )
    }

    func testAMatchingMainScheduleIsLeftAlone() {
        let plan = main(hour: 7, minute: 0, weekdays: [2, 3, 4, 5, 6])
        let shape = AlarmScheduleShape.relative(hour: 7, minute: 0, weekdays: [2, 3, 4, 5, 6])
        let fingerprint = ScheduleMatch.fingerprint(id: plan.id, shape: shape, desired: [plan])
        let actions = AlarmReconciler.plan(
            desired: [DesiredAlarm(id: plan.id, fingerprint: plan.fingerprint)],
            live: [LiveAlarm(id: plan.id, fingerprint: fingerprint, isAlerting: false)]
        )
        XCTAssertEqual(actions, [ReconcileAction(id: plan.id, kind: .leave)])
    }

    func testADriftedMainScheduleIsScheduledAgain() {
        let plan = main(hour: 7, minute: 30, weekdays: [2])
        let shape = AlarmScheduleShape.relative(hour: 6, minute: 30, weekdays: [2])
        let fingerprint = ScheduleMatch.fingerprint(id: plan.id, shape: shape, desired: [plan])
        XCTAssertEqual(fingerprint, ScheduleMatch.unmatched)
        let actions = AlarmReconciler.plan(
            desired: [DesiredAlarm(id: plan.id, fingerprint: plan.fingerprint)],
            live: [LiveAlarm(id: plan.id, fingerprint: fingerprint, isAlerting: false)]
        )
        XCTAssertEqual(actions, [ReconcileAction(id: plan.id, kind: .schedule)])
    }

    func testAMissingDesiredAlarmIsScheduledAndAQuietOrphanIsCancelled() {
        let wanted = UUID()
        let orphan = UUID()
        let actions = AlarmReconciler.plan(
            desired: [DesiredAlarm(id: wanted, fingerprint: "backup|2026-12-02|7:0|1")],
            live: [LiveAlarm(id: orphan, fingerprint: ScheduleMatch.unmatched, isAlerting: false)]
        )
        XCTAssertEqual(actions.first { $0.id == wanted }?.kind, .schedule)
        XCTAssertEqual(actions.first { $0.id == orphan }?.kind, .cancel)
    }

    func testARingingOrphanIsLeftAlone() {
        let orphan = UUID()
        let actions = AlarmReconciler.plan(
            desired: [],
            live: [LiveAlarm(id: orphan, fingerprint: ScheduleMatch.unmatched, isAlerting: true)]
        )
        XCTAssertEqual(actions, [ReconcileAction(id: orphan, kind: .leave)])
    }

    func testAFixedBackupMatchesOnlyItsOwnFireDate() {
        let id = UUID()
        let fire = Date(timeIntervalSince1970: 1_700_000_000)
        let plan = PlannedAlarm(id: id, ownerID: id, kind: .backup, fingerprint: "backup|2026-12-02|7:0|1", fireDate: fire, dayKey: "2026-12-02")
        XCTAssertTrue(ScheduleMatch.matches(.fixed(fire.addingTimeInterval(0.2)), plan: plan))
        XCTAssertFalse(ScheduleMatch.matches(.fixed(fire.addingTimeInterval(30)), plan: plan))
        let fingerprint = ScheduleMatch.fingerprint(id: id, shape: .fixed(fire), desired: [plan])
        XCTAssertEqual(fingerprint, plan.fingerprint)
    }
}

final class WakeCheckTests: XCTestCase {
    func testConfirmationOpensOnlyInTheLastTwoMinutes() {
        let completed = Date(timeIntervalSince1970: 1_800_000_000)
        let check = WakeCheck(missionCompletedAt: completed)
        XCTAssertEqual(check.fireDate, completed.addingTimeInterval(300))
        let opens = check.confirmationOpensAt
        XCTAssertEqual(check.decision(at: opens.addingTimeInterval(-1)), .tooEarly(opensAt: opens))
        XCTAssertEqual(check.decision(at: opens), .allowed)
        XCTAssertEqual(check.decision(at: check.fireDate.addingTimeInterval(30)), .allowed)
    }
}

final class MissionEngineTests: XCTestCase {
    func testThreeCorrectAnswersFinishAndAWrongAnswerDoesNotAdvance() {
        var mission = MathMission(seed: 42)
        XCTAssertEqual(mission.problems.count, 3)
        let again = MathMission(seed: 42)
        XCTAssertEqual(mission.problems, again.problems)
        guard let first = mission.current else {
            return XCTFail("Missing first problem")
        }
        XCTAssertFalse(mission.submit(first.answer + 1))
        XCTAssertEqual(mission.index, 0)
        XCTAssertTrue(mission.submit(first.answer))
        XCTAssertTrue(mission.submit(mission.current!.answer))
        XCTAssertFalse(mission.isComplete)
        XCTAssertTrue(mission.submit(mission.current!.answer))
        XCTAssertTrue(mission.isComplete)
        XCTAssertNil(mission.current)
    }

    func testBarcodeMatchIgnoresSpaceAndCase() {
        XCTAssertEqual(BarcodeMatch.compare(scanned: " 012345678905 ", registered: "012345678905"), .match)
        XCTAssertEqual(BarcodeMatch.compare(scanned: "abc", registered: "ABC"), .match)
        XCTAssertEqual(BarcodeMatch.compare(scanned: "111", registered: "222"), .mismatch)
        XCTAssertEqual(BarcodeMatch.compare(scanned: "   ", registered: "111"), .empty)
    }
}

final class StreakBookTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func day(_ text: String) -> Date {
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: text)!
    }

    func testStreakCountsTodayWhenItIsMarkedAndStopsAtAGap() {
        var book = StreakBook()
        book.mark(day("2026-12-01T06:40:00Z"), calendar: calendar)
        book.mark(day("2026-12-02T06:40:00Z"), calendar: calendar)
        XCTAssertEqual(book.currentStreak(asOf: day("2026-12-02T07:00:00Z"), calendar: calendar), 2)
        XCTAssertEqual(book.currentStreak(asOf: day("2026-12-03T07:00:00Z"), calendar: calendar), 2)
        XCTAssertEqual(book.currentStreak(asOf: day("2026-12-04T07:00:00Z"), calendar: calendar), 0)
    }
}

final class ProAlarmGateTests: XCTestCase {
    func testAlarmsStayUntilOnboardingAndDropWhenThePlanIsGone() {
        XCTAssertFalse(ProAlarmGate.shouldDisarm(onboarded: false, isPro: false))
        XCTAssertFalse(ProAlarmGate.shouldDisarm(onboarded: true, isPro: true))
        XCTAssertTrue(ProAlarmGate.shouldDisarm(onboarded: true, isPro: false))
    }

    func testColdLaunchObservesTheInitialScenePhase() throws {
        let source = URL(fileURLWithPath: #filePath)
        let app = source
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Upright/UprightApp.swift")
        let text = try String(contentsOf: app, encoding: .utf8)
        XCTAssertTrue(text.contains("onChange(of: scenePhase, initial: true)"))
    }
}

final class StoreCatalogTests: XCTestCase {
    func testYearlySortsAheadOfMonthly() {
        XCTAssertEqual(
            StoreCatalog.ordered([StoreCatalog.monthly, StoreCatalog.yearly]),
            [StoreCatalog.yearly, StoreCatalog.monthly]
        )
    }

    func testStoreKitConfigurationUsesTheSameProductIDs() throws {
        let source = URL(fileURLWithPath: #filePath)
        let root = source
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let file = root.appendingPathComponent("Upright.storekit")
        let data = try Data(contentsOf: file)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let groups = json?["subscriptionGroups"] as? [[String: Any]]
        let subscriptions = groups?.flatMap { $0["subscriptions"] as? [[String: Any]] ?? [] } ?? []
        let ids = Set(subscriptions.compactMap { $0["productID"] as? String })
        XCTAssertEqual(ids, Set(StoreCatalog.all))
    }
}

final class SnoozeMathTests: XCTestCase {
    func testPlanScreenArithmeticUsesOnlyTheAnswer() {
        XCTAssertEqual(SnoozeMath.hoursPerYear(snoozesPerMorning: 0), 0)
        XCTAssertEqual(SnoozeMath.hoursPerYear(snoozesPerMorning: 4), 219)
        XCTAssertEqual(SnoozeMath.hoursPerYear(snoozesPerMorning: 2), 109)
    }
}

final class WakeMissionTests: XCTestCase {
    func testStepsCompleteOnlyAtTheDifficultyTarget() {
        XCTAssertEqual(StepMission.target(for: .light), 20)
        XCTAssertEqual(StepMission.target(for: .steady), 40)
        XCTAssertEqual(StepMission.target(for: .hard), 80)
        var mission = StepMission(difficulty: .light)
        mission.record(total: 19)
        XCTAssertFalse(mission.isComplete)
        mission.record(total: 12)
        XCTAssertEqual(mission.count, 19)
        mission.record(total: 20)
        XCTAssertTrue(mission.isComplete)
    }

    func testSteadyHoldResetsWhenThePhoneTilts() {
        XCTAssertTrue(SteadyHold.isUpright(x: 0.1, y: -0.92, z: 0.1))
        XCTAssertFalse(SteadyHold.isUpright(x: 0, y: -0.2, z: -0.9))
        var hold = SteadyHold(difficulty: .light)
        XCTAssertEqual(hold.required, 8)
        hold.apply(upright: true, dt: 5)
        hold.apply(upright: false, dt: 0.2)
        XCTAssertEqual(hold.held, 0)
        hold.apply(upright: true, dt: 8)
        XCTAssertTrue(hold.isComplete)
    }

    func testMemoryRoundRestartsOnAWrongPad() {
        var round = MemoryRound(sequence: [0, 2, 1])
        XCTAssertTrue(round.tap(0))
        XCTAssertFalse(round.tap(1))
        XCTAssertEqual(round.progress, 0)
        XCTAssertFalse(round.isComplete)
        XCTAssertTrue(round.tap(0))
        XCTAssertTrue(round.tap(2))
        XCTAssertTrue(round.tap(1))
        XCTAssertTrue(round.isComplete)
        let made = MemoryRound.make(difficulty: .light, seed: 7)
        XCTAssertEqual(made.sequence.count, 3)
        XCTAssertEqual(made.sequence, MemoryRound.make(difficulty: .light, seed: 7).sequence)
        XCTAssertEqual(MemoryRound.length(for: .hard), 6)
    }

    func testCommitmentIgnoresCaseAndExtraSpace() {
        XCTAssertFalse(CommitmentMatch.isUsable("get up"))
        XCTAssertTrue(CommitmentMatch.isUsable("I will get up"))
        XCTAssertTrue(CommitmentMatch.matches(typed: "  i   WILL get up ", expected: "I will get up"))
        XCTAssertFalse(CommitmentMatch.matches(typed: "I will get up now", expected: "I will get up"))
        XCTAssertFalse(CommitmentMatch.matches(typed: "get up", expected: "get up"))
    }

    func testPhotoMatchGetsStricterWithDifficulty() {
        XCTAssertTrue(PhotoMatch.accepts(distance: 0.28, difficulty: .hard))
        XCTAssertFalse(PhotoMatch.accepts(distance: 0.29, difficulty: .hard))
        XCTAssertTrue(PhotoMatch.accepts(distance: 0.50, difficulty: .light))
        XCTAssertFalse(PhotoMatch.accepts(distance: 0.50, difficulty: .steady))
        XCTAssertFalse(PhotoMatch.accepts(distance: -0.1, difficulty: .light))
    }

    func testChainReplacesAnUnreadySensorWithMathAndDropsADuplicate() {
        let recipe = MissionRecipe(primary: .steps, chained: .memory, difficulty: .steady)
        let chain = MissionChain(recipe: recipe, ready: { $0 != .steps })
        XCTAssertEqual(chain.steps, [.math, .memory])
        var both = MissionChain(
            recipe: MissionRecipe(primary: .steady, chained: .photo, difficulty: .hard),
            ready: { _ in false }
        )
        XCTAssertEqual(both.steps, [.math])
        both.sensorUnavailable()
        XCTAssertEqual(both.steps, [.math])
        both.finishCurrent()
        XCTAssertTrue(both.isComplete)

        var live = MissionChain(
            recipe: MissionRecipe(primary: .anchor, chained: .steps, difficulty: .light),
            ready: { _ in true }
        )
        live.sensorUnavailable()
        XCTAssertEqual(live.current, .math)
        live.finishCurrent()
        XCTAssertEqual(live.current, .steps)
        XCTAssertTrue(MissionRecipe(primary: .anchor, chained: .anchor, difficulty: .steady).lineup == [.anchor])
        XCTAssertTrue(MissionRecipe(primary: .anchor, chained: nil, difficulty: .steady).blocksSave(hasAnchor: false))
        XCTAssertFalse(MissionRecipe(primary: .memory, chained: nil, difficulty: .light).blocksSave(hasAnchor: false))
    }

    func testFloorClockReadsTodayAndTheUsualTime() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let formatter = ISO8601DateFormatter()
        let first = formatter.date(from: "2026-12-01T06:40:00Z")!
        let second = formatter.date(from: "2026-12-02T07:00:00Z")!
        let marks = [first, second]
        XCTAssertEqual(FloorClock.today(marks, now: second, calendar: calendar), second)
        XCTAssertNil(FloorClock.today([first], now: second, calendar: calendar))
        XCTAssertNil(FloorClock.usualMinutes(from: [second], calendar: calendar))
        XCTAssertEqual(FloorClock.usualMinutes(from: marks, calendar: calendar), (6 * 60 + 40 + 7 * 60) / 2)
    }
}

final class ClockTextTests: XCTestCase {
    func testTwelveHourFormatting() {
        XCTAssertEqual(ClockText.spoken(hour: 0, minute: 5), "12:05 AM")
        XCTAssertEqual(ClockText.spoken(hour: 6, minute: 30), "6:30 AM")
        XCTAssertEqual(ClockText.spoken(hour: 12, minute: 0), "12:00 PM")
        XCTAssertEqual(ClockText.spoken(hour: 15, minute: 7), "3:07 PM")
    }
}

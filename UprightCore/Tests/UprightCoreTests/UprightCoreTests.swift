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
            horizonDays: 7,
            maxOccurrences: 7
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
        XCTAssertEqual(tuesdayBackups.count, 10)
        XCTAssertEqual(
            Array(tuesdayBackups.compactMap(\.fireDate).prefix(3)),
            [
                date("2026-12-02T06:33:00Z"),
                date("2026-12-02T06:36:00Z"),
                date("2026-12-02T06:39:00Z")
            ]
        )
        XCTAssertEqual(tuesdayBackups.compactMap(\.fireDate).last, date("2026-12-02T07:00:00Z"))
    }

    func testBackupsAreArmedForTheNextTwoMorningsOnly() {
        let now = date("2026-12-01T22:00:00Z")
        let plan = ArmingPlan.make(
            alarmID: UUID(),
            hour: 6,
            minute: 30,
            weekdays: [1, 2, 3, 4, 5, 6, 7],
            now: now,
            calendar: calendar,
            lead: 0
        )
        let days = Set(plan.filter { $0.kind == .backup }.compactMap(\.dayKey))
        XCTAssertEqual(days, ["2026-12-02", "2026-12-03"])
        XCTAssertEqual(plan.filter { $0.kind == .backup }.count, 20)
    }

    func testAWeekendDoesNotLeaveMondayWithoutBackups() {
        let now = date("2026-12-04T07:40:00Z") // Friday, after the 07:00 mission
        let plan = ArmingPlan.make(
            alarmID: UUID(),
            hour: 7,
            minute: 0,
            weekdays: [2, 3, 4, 5, 6],
            now: now,
            calendar: calendar,
            lead: 0
        )
        let days = Set(plan.filter { $0.kind == .backup }.compactMap(\.dayKey))
        XCTAssertEqual(days, ["2026-12-07", "2026-12-08"])
    }

    func testAOnceAWeekAlarmFindsNextWeekAfterTodayHasFired() {
        let now = date("2026-12-04T12:00:00Z") // Friday
        let slots = BackupPlanner.occurrences(hour: 7, minute: 0, weekdays: [6], now: now, calendar: calendar)
        XCTAssertEqual(slots.map(\.dayKey), ["2026-12-11"])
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
        XCTAssertEqual(remaining.map(\.index), Array(2...10))
        XCTAssertEqual(remaining.first?.fire, date("2026-12-02T06:36:00Z"))
    }

    func testWeekdaysSkipDaysThatAreNotSelected() {
        let now = date("2026-12-04T12:00:00Z") // Friday
        let slots = BackupPlanner.occurrences(
            hour: 7,
            minute: 0,
            weekdays: [2, 3, 4, 5, 6],
            now: now,
            calendar: calendar,
            horizonDays: 7,
            maxOccurrences: 7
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
        XCTAssertEqual(capped.kept.filter { $0.kind == .backup }.first?.fireDate, date("2026-12-01T06:03:00Z"))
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

final class FreeTierTests: XCTestCase {
    private let a = UUID()
    private let b = UUID()
    private let c = UUID()

    func testProArmsEveryAlarm() {
        let alarms = [FreeTier.Slot(id: a, enabled: true), FreeTier.Slot(id: b, enabled: true)]
        XCTAssertTrue(FreeTier.mayArm(a, isPro: true, alarms: alarms))
        XCTAssertTrue(FreeTier.mayArm(b, isPro: true, alarms: alarms))
        XCTAssertEqual(FreeTier.paused(alarms, isPro: true), [])
        XCTAssertTrue(FreeTier.mayEnable(c, isPro: true, alarms: alarms))
        XCTAssertTrue(FreeTier.mayAdd(existing: 5, isPro: true))
    }

    func testWithoutProTheFirstAlarmThatIsOnRings() {
        let alarms = [FreeTier.Slot(id: a, enabled: false), FreeTier.Slot(id: b, enabled: true),
                      FreeTier.Slot(id: c, enabled: true)]
        XCTAssertEqual(FreeTier.freeAlarm(alarms), b)
        XCTAssertFalse(FreeTier.mayArm(a, isPro: false, alarms: alarms))
        XCTAssertTrue(FreeTier.mayArm(b, isPro: false, alarms: alarms))
        XCTAssertFalse(FreeTier.mayArm(c, isPro: false, alarms: alarms))
        XCTAssertEqual(FreeTier.paused(alarms, isPro: false), [c])
    }

    func testOneAlarmOnAtATimeWithoutPro() {
        let alarms = [FreeTier.Slot(id: a, enabled: true), FreeTier.Slot(id: b, enabled: false)]
        XCTAssertFalse(FreeTier.mayEnable(b, isPro: false, alarms: alarms))
        XCTAssertTrue(FreeTier.mayEnable(a, isPro: false, alarms: alarms))
        let none = [FreeTier.Slot(id: a, enabled: false), FreeTier.Slot(id: b, enabled: false)]
        XCTAssertTrue(FreeTier.mayEnable(b, isPro: false, alarms: none))
    }

    func testAddingStopsAtOneWithoutPro() {
        XCTAssertTrue(FreeTier.mayAdd(existing: 0, isPro: false))
        XCTAssertFalse(FreeTier.mayAdd(existing: 1, isPro: false))
    }

    func testTheFirstRunPaywallShowsOnceAfterOnboarding() {
        XCTAssertFalse(FreeTier.showsFirstRunPaywall(onboarded: false, isPro: false, choseFree: false))
        XCTAssertTrue(FreeTier.showsFirstRunPaywall(onboarded: true, isPro: false, choseFree: false))
        XCTAssertFalse(FreeTier.showsFirstRunPaywall(onboarded: true, isPro: false, choseFree: true))
        XCTAssertFalse(FreeTier.showsFirstRunPaywall(onboarded: true, isPro: true, choseFree: false))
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
        let oneTime = json?["products"] as? [[String: Any]] ?? []
        let ids = Set((subscriptions + oneTime).compactMap { $0["productID"] as? String })
        XCTAssertEqual(ids, Set(StoreCatalog.all))
        // Lifetime is a one-time purchase, not a subscription.
        XCTAssertEqual(oneTime.compactMap { $0["productID"] as? String }, [StoreCatalog.lifetime])
    }

    func testLifetimeSortsLast() {
        XCTAssertEqual(
            StoreCatalog.ordered([StoreCatalog.lifetime, StoreCatalog.monthly, StoreCatalog.yearly]),
            [StoreCatalog.yearly, StoreCatalog.monthly, StoreCatalog.lifetime]
        )
    }
}

final class SnoozeMathTests: XCTestCase {
    func testPlanScreenArithmeticUsesOnlyTheAnswer() {
        XCTAssertEqual(SnoozeMath.hoursPerYear(snoozesPerMorning: 0), 0)
        XCTAssertEqual(SnoozeMath.hoursPerYear(snoozesPerMorning: 4), 219)
        XCTAssertEqual(SnoozeMath.hoursPerYear(snoozesPerMorning: 2), 109)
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

final class MissionHoldTests: XCTestCase {
    func testAnUnfinishedMissionSurvivesARelaunchAndThenExpires() {
        let opened = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(MissionHold.isLive(startedAt: opened, now: opened.addingTimeInterval(60)))
        XCTAssertTrue(MissionHold.isLive(startedAt: opened, now: opened.addingTimeInterval(MissionHold.window - 1)))
        XCTAssertFalse(MissionHold.isLive(startedAt: opened, now: opened.addingTimeInterval(MissionHold.window)))
        XCTAssertFalse(MissionHold.isLive(startedAt: nil, now: opened))
        XCTAssertFalse(MissionHold.isLive(startedAt: opened, now: opened.addingTimeInterval(-60)))
    }
}

final class MorningStreakTests: XCTestCase {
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

    private let weekdays: Set<Int> = [2, 3, 4, 5, 6]

    func testTheFirstMorningIsDayOne() {
        XCTAssertEqual(MorningStreak.next(current: 0, lastSuccess: nil, now: date("2026-12-07T07:05:00Z"), scheduledWeekdays: weekdays, calendar: calendar), 1)
    }

    func testAWeekendWithNoAlarmKeepsTheStreak() {
        let friday = date("2026-12-04T07:05:00Z")
        let monday = date("2026-12-07T07:05:00Z")
        XCTAssertEqual(MorningStreak.next(current: 5, lastSuccess: friday, now: monday, scheduledWeekdays: weekdays, calendar: calendar), 6)
    }

    func testAMissedScheduledMorningStartsOver() {
        let monday = date("2026-12-07T07:05:00Z")
        let wednesday = date("2026-12-09T07:05:00Z")
        XCTAssertEqual(MorningStreak.next(current: 6, lastSuccess: monday, now: wednesday, scheduledWeekdays: weekdays, calendar: calendar), 1)
    }

    func testTheNextDayAddsOneAndTheSameDayAddsNothing() {
        let monday = date("2026-12-07T07:05:00Z")
        XCTAssertEqual(MorningStreak.next(current: 2, lastSuccess: monday, now: date("2026-12-08T07:05:00Z"), scheduledWeekdays: weekdays, calendar: calendar), 3)
        XCTAssertEqual(MorningStreak.next(current: 2, lastSuccess: monday, now: date("2026-12-07T09:00:00Z"), scheduledWeekdays: weekdays, calendar: calendar), 2)
    }

    func testOneOffAlarmsNeedConsecutiveDays() {
        let monday = date("2026-12-07T07:05:00Z")
        XCTAssertEqual(MorningStreak.next(current: 2, lastSuccess: monday, now: date("2026-12-08T07:05:00Z"), scheduledWeekdays: [], calendar: calendar), 3)
        XCTAssertEqual(MorningStreak.next(current: 2, lastSuccess: monday, now: date("2026-12-09T07:05:00Z"), scheduledWeekdays: [], calendar: calendar), 1)
    }

    func testAVeryLongGapStartsOver() {
        let monday = date("2026-12-07T07:05:00Z")
        XCTAssertEqual(MorningStreak.next(current: 9, lastSuccess: monday, now: date("2026-12-21T07:05:00Z"), scheduledWeekdays: [2], calendar: calendar), 1)
    }
}

final class TopUpTests: XCTestCase {
    func testTopUpOnlyWhenThePlanReachesPastTheLastArmedBackup() {
        let armed = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertFalse(BackupCoverage.needsTopUp(backupUntil: armed, wanted: nil))
        XCTAssertTrue(BackupCoverage.needsTopUp(backupUntil: nil, wanted: armed))
        XCTAssertFalse(BackupCoverage.needsTopUp(backupUntil: armed, wanted: armed))
        XCTAssertTrue(BackupCoverage.needsTopUp(backupUntil: armed, wanted: armed.addingTimeInterval(1)))
    }
}

final class SensorMissionTests: XCTestCase {
    func testStepsCountUpToTheTargetAndNeverDown() {
        var mission = StepMission(target: 40)
        mission.record(total: 12)
        mission.record(total: 9)
        XCTAssertEqual(mission.count, 12)
        XCTAssertEqual(mission.remaining, 28)
        XCTAssertFalse(mission.isComplete)
        mission.record(total: 41)
        XCTAssertTrue(mission.isComplete)
        XCTAssertEqual(mission.remaining, 0)
        XCTAssertLessThan(StepMission.wakeCheckTarget, StepMission.morningTarget)
    }

    func testAPhotoMatchesAtOrUnderTheLimit() {
        XCTAssertTrue(PhotoMatch.accepts(distance: 0.2))
        XCTAssertTrue(PhotoMatch.accepts(distance: PhotoMatch.maximumDistance))
        XCTAssertFalse(PhotoMatch.accepts(distance: PhotoMatch.maximumDistance + 0.01))
        XCTAssertFalse(PhotoMatch.accepts(distance: -1))
    }
}

final class MorningDebtTests: XCTestCase {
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

    private let chain: TimeInterval = 30 * 60

    func testLastFireIsTodayOnceTheTimeHasPassed() {
        let weekdays: Set<Int> = [2, 3, 4, 5, 6]
        XCTAssertEqual(
            MorningDebt.lastFire(hour: 7, minute: 0, weekdays: weekdays, now: date("2026-12-07T07:05:00Z"), calendar: calendar),
            date("2026-12-07T07:00:00Z")
        )
        // Sunday morning on a weekday alarm: nothing was due today or yesterday.
        XCTAssertNil(MorningDebt.lastFire(hour: 7, minute: 0, weekdays: weekdays, now: date("2026-12-06T07:05:00Z"), calendar: calendar))
    }

    func testAnAlarmJustBeforeMidnightIsFoundAfterMidnight() {
        XCTAssertEqual(
            MorningDebt.lastFire(hour: 23, minute: 55, weekdays: [], now: date("2026-12-08T00:04:00Z"), calendar: calendar),
            date("2026-12-07T23:55:00Z")
        )
    }

    func testTheMissionIsOwedWhileBackupsFromThatMorningAreWaiting() {
        let fire = date("2026-12-07T07:00:00Z")
        let now = date("2026-12-07T07:05:00Z")
        let waiting = [date("2026-12-07T07:06:00Z"), date("2026-12-07T07:09:00Z")]
        XCTAssertTrue(MorningDebt.isOwed(lastFire: fire, pendingBackups: waiting, now: now, chain: chain))
    }

    func testNothingIsOwedAfterTheMissionOrBeforeTheAlarm() {
        let fire = date("2026-12-07T07:00:00Z")
        let now = date("2026-12-07T07:05:00Z")
        // Finished: only tomorrow's backups are left.
        let tomorrow = [date("2026-12-08T07:03:00Z")]
        XCTAssertFalse(MorningDebt.isOwed(lastFire: fire, pendingBackups: tomorrow, now: now, chain: chain))
        XCTAssertFalse(MorningDebt.isOwed(lastFire: fire, pendingBackups: [], now: now, chain: chain))
        XCTAssertFalse(MorningDebt.isOwed(lastFire: nil, pendingBackups: tomorrow, now: now, chain: chain))
        // Chain over: the last backup has already rung.
        XCTAssertFalse(MorningDebt.isOwed(lastFire: fire, pendingBackups: [date("2026-12-07T07:30:00Z")], now: date("2026-12-07T07:31:00Z"), chain: chain))
    }
}

final class FloorTimeTests: XCTestCase {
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

    func testTheClockStartsWhenTheAlarmWasDue() {
        let fire = date("2026-12-07T07:00:00Z")
        let opened = date("2026-12-07T07:01:30Z")
        let now = date("2026-12-07T07:02:10Z")
        XCTAssertEqual(FloorTimes.start(firedAt: fire, openedAt: opened, now: now), fire)
        XCTAssertEqual(FloorTimes.seconds(from: fire, to: now), 130)
    }

    func testAnOldOrMissingFireTimeFallsBackToWhenTheMissionOpened() {
        let opened = date("2026-12-07T07:01:30Z")
        let now = date("2026-12-07T07:02:10Z")
        XCTAssertEqual(FloorTimes.start(firedAt: nil, openedAt: opened, now: now), opened)
        XCTAssertEqual(FloorTimes.start(firedAt: date("2026-12-06T23:00:00Z"), openedAt: opened, now: now), opened)
        XCTAssertEqual(FloorTimes.start(firedAt: nil, openedAt: nil, now: now), now)
    }

    func testOnlyTheFirstMissionOfADayCounts() {
        let first = FloorTime(firedAt: date("2026-12-07T07:00:00Z"), seconds: 130)
        let again = FloorTime(firedAt: date("2026-12-07T07:00:00Z"), seconds: 540)
        let next = FloorTime(firedAt: date("2026-12-08T07:00:00Z"), seconds: 95)
        var list = FloorTimes.appending(first, to: [], calendar: calendar)
        list = FloorTimes.appending(again, to: list, calendar: calendar)
        list = FloorTimes.appending(next, to: list, calendar: calendar)
        XCTAssertEqual(list, [first, next])
    }

    func testUsualIsTheMeanOfEarlierMorningsAndBestIsTheShortest() {
        let list = [
            FloorTime(firedAt: date("2026-12-05T07:00:00Z"), seconds: 200),
            FloorTime(firedAt: date("2026-12-06T07:00:00Z"), seconds: 100),
            FloorTime(firedAt: date("2026-12-07T07:00:00Z"), seconds: 60)
        ]
        let now = date("2026-12-07T07:05:00Z")
        XCTAssertEqual(FloorTimes.today(list, now: now, calendar: calendar)?.seconds, 60)
        XCTAssertEqual(FloorTimes.usual(list, now: now, calendar: calendar), 150)
        XCTAssertEqual(FloorTimes.best(list), 60)
        XCTAssertNil(FloorTimes.usual([list[2]], now: now, calendar: calendar))
    }

    func testTheListIsCapped() {
        var list: [FloorTime] = []
        let start = date("2026-01-01T07:00:00Z")
        for day in 0..<80 {
            let entry = FloorTime(firedAt: start.addingTimeInterval(Double(day) * 86_400), seconds: day)
            list = FloorTimes.appending(entry, to: list, calendar: calendar)
        }
        XCTAssertEqual(list.count, FloorTimes.kept)
        XCTAssertEqual(list.last?.seconds, 79)
    }

    func testClockAndSpokenText() {
        XCTAssertEqual(FloorTimes.clock(45), "0:45")
        XCTAssertEqual(FloorTimes.clock(130), "2:10")
        XCTAssertEqual(FloorTimes.clock(3723), "1:02:03")
        XCTAssertEqual(FloorTimes.spoken(45), "45 seconds")
        XCTAssertEqual(FloorTimes.spoken(60), "1 minute")
        XCTAssertEqual(FloorTimes.spoken(130), "2 minutes 10 seconds")
        XCTAssertEqual(FloorTimes.spoken(61), "1 minute 1 second")
    }
}

final class MorningMathTests: XCTestCase {
    func testYearlyEstimatesUseOnlyTheAnswer() {
        XCTAssertEqual(MorningMath.hoursPerYear(minutesPerMorning: 10), 60)
        XCTAssertEqual(MorningMath.daysPerYear(minutesPerMorning: 10), 2)
        XCTAssertEqual(MorningMath.daysPerYear(minutesPerMorning: 3), 0)
        XCTAssertEqual(MorningMath.hoursBack(currentMinutes: 10, targetSeconds: 120), 48)
        XCTAssertEqual(MorningMath.hoursBack(currentMinutes: 1, targetSeconds: 120), 0)
    }

    func testTargetsAreShorterThanTheAnswerAndTheRecommendationHalvesIt() {
        XCTAssertEqual(MorningMath.targets(forMinutes: 3), [60, 120])
        XCTAssertEqual(MorningMath.recommendedTarget(forMinutes: 3), 60)
        XCTAssertEqual(MorningMath.targets(forMinutes: 10), [60, 120, 300])
        XCTAssertEqual(MorningMath.recommendedTarget(forMinutes: 10), 300)
        XCTAssertEqual(MorningMath.targets(forMinutes: 40), [120, 300, 600])
        XCTAssertEqual(MorningMath.recommendedTarget(forMinutes: 40), 600)
        XCTAssertEqual(MorningMath.targets(forMinutes: 0), [60])
    }

    func testTheLabelIsTheAnswerThatWasPicked() {
        XCTAssertEqual(MorningMath.label(forMinutes: 10), "5–15 minutes")
        XCTAssertNil(MorningMath.label(forMinutes: 7))
        XCTAssertEqual(MorningMath.label(forMinutes: 3), "under 5 minutes")
    }

    func testVerdictAgainstTargetAndUsual() {
        XCTAssertEqual(
            FloorVerdict.lines(today: 100, usual: 150, target: 120),
            ["Under your 2:00 target.", "50 seconds faster than your usual 2:30."]
        )
        XCTAssertEqual(
            FloorVerdict.lines(today: 190, usual: nil, target: 120),
            ["1 minute 10 seconds over your 2:00 target.", "Your first timed morning. Tomorrow you race it."]
        )
        XCTAssertEqual(FloorVerdict.lines(today: 120, usual: 122, target: nil), ["Right on your usual 2:02."])
    }

    func testTrialReminderIsADayBeforeTheEndAndNeverInThePast() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let ends = start.addingTimeInterval(3 * 86_400)
        XCTAssertEqual(TrialMath.reminderDate(trialEnds: ends, now: start), start.addingTimeInterval(2 * 86_400))
        XCTAssertNil(TrialMath.reminderDate(trialEnds: start.addingTimeInterval(3600), now: start))
    }
}

final class ToneFilesTests: XCTestCase {
    func testEveryToneFileIsInTheApp() {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for name in ToneFiles.names {
            let file = root.appendingPathComponent("Upright/Sounds").appendingPathComponent(ToneFiles.file(name))
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), file.lastPathComponent)
        }
    }
}

final class RoutineTests: XCTestCase {
    func testBlankStepsFallBackToTheDefaults() {
        XCTAssertEqual(Routine.steps(nil), Routine.defaults)
        XCTAssertEqual(Routine.steps(["Coffee", "  ", ""]), ["Coffee", Routine.defaults[1], Routine.defaults[2]])
    }

    func testTicksArePerDayAndToggle() {
        var days = Routine.toggled([], dayKey: "2026-12-07", index: 0)
        days = Routine.toggled(days, dayKey: "2026-12-07", index: 2)
        XCTAssertEqual(Routine.done(days, dayKey: "2026-12-07"), [0, 2])
        days = Routine.toggled(days, dayKey: "2026-12-07", index: 0)
        XCTAssertEqual(Routine.done(days, dayKey: "2026-12-07"), [2])
        XCTAssertEqual(Routine.done(days, dayKey: "2026-12-08"), [])
        days = Routine.toggled(days, dayKey: "2026-12-07", index: 0)
        days = Routine.toggled(days, dayKey: "2026-12-07", index: 1)
        XCTAssertEqual(Routine.completeDays(days, steps: 3), 1)
    }

    func testWeekSummaryCountsTheLastSevenDays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let formatter = ISO8601DateFormatter()
        let list = [
            FloorTime(firedAt: formatter.date(from: "2026-11-30T07:00:00Z")!, seconds: 500),
            FloorTime(firedAt: formatter.date(from: "2026-12-05T07:00:00Z")!, seconds: 100),
            FloorTime(firedAt: formatter.date(from: "2026-12-07T07:00:00Z")!, seconds: 200)
        ]
        let now = formatter.date(from: "2026-12-07T09:00:00Z")!
        let week = WeekSummary.make(list, target: 120, now: now, calendar: calendar)
        XCTAssertEqual(week, WeekSummary(mornings: 2, mean: 150, underTarget: 1))
        XCTAssertEqual(week?.text, "Last 7 days: 2 mornings, 1 under target, average 2:30.")
        XCTAssertNil(WeekSummary.make([], target: nil, now: now, calendar: calendar))
    }
}

final class NightTestTests: XCTestCase {
    func testTheNextConditionFollowsThePlanAndSkipsAnsweredNights() {
        XCTAssertEqual(NightTest.nextCondition([]), .locked)
        let records = [
            NightRecord(dayKey: "2026-12-08", condition: .locked, rang: .onTime),
            NightRecord(dayKey: "2026-12-09", condition: .silent)
        ]
        XCTAssertEqual(NightTest.nextCondition(records), .silent)
    }

    func testLateAndMissingAlarmsAndASilentBackupChainAreMisses() {
        XCTAssertFalse(NightRecord(dayKey: "a", condition: .locked, rang: .onTime).isMiss)
        XCTAssertTrue(NightRecord(dayKey: "a", condition: .locked, rang: .late).isMiss)
        XCTAssertTrue(NightRecord(dayKey: "a", condition: .locked, rang: .didNotRing).isMiss)
        XCTAssertTrue(NightRecord(dayKey: "a", condition: .ignoreMission, rang: .onTime, backupsRang: 0).isMiss)
        XCTAssertFalse(NightRecord(dayKey: "a", condition: .ignoreMission, rang: .onTime, backupsRang: 3).isMiss)
        XCTAssertFalse(NightRecord(dayKey: "a", condition: .ignoreMission, rang: .onTime).isAnswered)
    }

    func testTheGatePassesAfterSevenCleanNights() {
        let clean = NightCondition.allCases.enumerated().map { index, condition in
            NightRecord(dayKey: "2026-12-\(10 + index)", condition: condition, rang: .onTime,
                        backupsRang: condition == .ignoreMission ? 10 : nil)
        }
        XCTAssertTrue(NightTest.status(clean).passed)
        var oneMiss = clean
        oneMiss[2].rang = .late
        XCTAssertFalse(NightTest.status(oneMiss).passed)
        XCTAssertEqual(NightTest.status(oneMiss).misses, 1)
    }

    func testUpsertReplacesTheSameDayAndTheReportListsMisses() {
        var records = NightTest.upsert(NightRecord(dayKey: "2026-12-08", condition: .locked), into: [])
        records = NightTest.upsert(NightRecord(dayKey: "2026-12-08", condition: .locked, rang: .didNotRing), into: records)
        XCTAssertEqual(records.count, 1)
        let report = NightTest.report(records, device: "iPhone", system: "26.2", build: "0.3.0 (9)")
        XCTAssertTrue(report.contains("MISS"))
        XCTAssertTrue(report.contains("1 miss in 1 night."))
    }

    func testResponseIsTheTimeFromScheduledToOpened() {
        let scheduled = Date(timeIntervalSince1970: 1_800_000_000)
        let record = NightRecord(dayKey: "a", condition: .locked, scheduled: scheduled, opened: scheduled.addingTimeInterval(42))
        XCTAssertEqual(NightTest.response(record), 42)
    }
}

final class StepDetectorTests: XCTestCase {
    /// Runs a signal through the detector at 50 Hz.
    private func steps(seconds: Double, _ signal: (Double) -> Double) -> Int {
        var detector = StepDetector()
        let rate = 50.0
        for index in 0..<Int(seconds * rate) {
            let time = Double(index) / rate
            detector.add(upward: signal(time), at: time)
        }
        return detector.steps
    }

    /// Repeatable noise in -1...1.
    private func noise(_ time: Double) -> Double {
        let index = Int(time * 50)
        return Double((index &* 1_103_515_245 &+ 12_345) % 2_147_483_648) / 1_073_741_824 - 1
    }

    func testAWalkCountsOneStepPerFootfall() {
        XCTAssertTrue((19...21).contains(steps(seconds: 10) { 0.25 * sin(2 * .pi * 2 * $0) }))
    }

    func testASlowSleepyWalkStillCounts() {
        XCTAssertTrue((11...13).contains(steps(seconds: 10) { 0.12 * sin(2 * .pi * 1.2 * $0) }))
    }

    func testAWalkWithNoiseCountsTheSame() {
        XCTAssertTrue((19...21).contains(steps(seconds: 10) { 0.25 * sin(2 * .pi * 2 * $0) + 0.05 * self.noise($0) }))
    }

    func testAPhoneLyingStillCountsNothing() {
        XCTAssertEqual(steps(seconds: 10) { 0.03 * self.noise($0) }, 0)
    }

    func testAHardShakeIsNotWalking() {
        XCTAssertLessThanOrEqual(steps(seconds: 5) { 2.5 * sin(2 * .pi * 5 * $0) }, 1)
    }

    func testStepsCannotComeFasterThanTheMinimumGap() {
        let counted = steps(seconds: 5) { 0.5 * sin(2 * .pi * 8 * $0) }
        XCTAssertLessThanOrEqual(counted, Int(5 / StepDetector.minimumGap) + 1)
    }

    func testAVeryGentleWalkWithThePhoneHeldStillCounts() {
        // Peaks near 0.08 g: under the old fixed bar of 0.10 g this counted nothing.
        XCTAssertTrue((13...15).contains(steps(seconds: 10) { 0.08 * sin(2 * .pi * 1.4 * $0) }))
    }

    func testSittingUpInBedIsNotAWalk() {
        let bumps = steps(seconds: 10) { time in
            0.4 * exp(-pow((time - 3) / 0.12, 2)) + 0.3 * exp(-pow((time - 3.6) / 0.12, 2))
        }
        XCTAssertEqual(bumps, 0)
    }

    func testRollingOverNowAndThenIsNotAWalk() {
        let turns = [2.0, 6.5, 11.0, 15.5]
        let counted = steps(seconds: 18) { time in
            turns.reduce(0.0) { $0 + 0.3 * exp(-pow((time - $1) / 0.15, 2)) }
        }
        XCTAssertEqual(counted, 0)
    }

    func testAShakeAtFourTimesASecondIsNotWalking() {
        XCTAssertEqual(steps(seconds: 5) { 0.8 * sin(2 * .pi * 4 * $0) }, 0)
    }

    func testAPauseThenWalkingAgainCountsBothParts() {
        let counted = steps(seconds: 16.5) { time in
            (time < 6.25 || time >= 10.25) ? 0.12 * sin(2 * .pi * 1.6 * time) : 0
        }
        XCTAssertTrue((18...21).contains(counted))
    }

    func testUpwardIsTheOppositeOfGravity() {
        let gravity = (x: 0.0, y: -1.0, z: 0.0)
        XCTAssertEqual(StepDetector.upward(acceleration: (x: 0, y: 0.3, z: 0), gravity: gravity), 0.3, accuracy: 0.0001)
        XCTAssertEqual(StepDetector.upward(acceleration: (x: 0.3, y: 0, z: 0), gravity: gravity), 0, accuracy: 0.0001)
        XCTAssertEqual(StepDetector.upward(acceleration: (x: 0, y: 0.3, z: 0), gravity: (x: 0, y: 0, z: 0)), 0)
    }

    func testTwoSourcesKeepTheHigherCount() {
        var mission = StepMission(target: 40)
        mission.record(total: 12)
        mission.record(total: 5)
        XCTAssertEqual(mission.count, 12)
    }
}

final class LightCheckTests: XCTestCase {
    /// Feeds each (brightness, seconds) segment at 10 readings a second.
    /// Returns the check and the time it completed, if it did.
    private func run(_ segments: [(Double, Double)]) -> (LightCheck, TimeInterval?) {
        var check = LightCheck()
        var time: TimeInterval = 0
        var completedAt: TimeInterval?
        for (brightness, seconds) in segments {
            for _ in 0..<Int(seconds * 10) {
                if check.add(brightness: brightness, at: time) && completedAt == nil { completedAt = time }
                time += 0.1
            }
        }
        return (check, completedAt)
    }

    func testTurningOnTheLightPassesAfterTheHold() {
        let (check, at) = run([(-3, 2), (2, 3)])
        XCTAssertTrue(check.isComplete)
        XCTAssertNotNil(at)
        XCTAssertGreaterThanOrEqual(at ?? 0, 2 + LightCheck.hold)
        XCTAssertLessThan(at ?? 0, 5)
    }

    func testADarkRoomNeverPasses() {
        let (check, _) = run([(-3, 6)])
        XCTAssertFalse(check.isComplete)
        XCTAssertEqual(check.progress, 0, accuracy: 0.0001)
    }

    func testAShortFlashDoesNotPass() {
        let (check, _) = run([(-3, 2), (2, 1), (-3, 2)])
        XCTAssertFalse(check.isComplete)
    }

    func testARoomAlreadyLitNeedsTheLampOrTheWindow() {
        let (steady, _) = run([(3, 4)])
        XCTAssertFalse(steady.isComplete)
        XCTAssertEqual(steady.target, LightCheck.daylight, accuracy: 0.0001)
        let (window, _) = run([(3, 2), (6, 3)])
        XCTAssertTrue(window.isComplete)
    }

    func testADimLampIsNotEnoughButShowsProgress() {
        let (check, _) = run([(-3, 2), (-1.5, 3)])
        XCTAssertFalse(check.isComplete)
        XCTAssertGreaterThan(check.progress, 0.3)
        XCTAssertLessThan(check.progress, 0.6)
    }

    func testARoomThatStartedLitIsToldToFindTheLamp() {
        let (lit, _) = run([(3.5, 2)])
        XCTAssertTrue(lit.startedLit)
        let (dark, _) = run([(-3, 2)])
        XCTAssertFalse(dark.startedLit)
    }

    func testBrightnessFromExposureMatchesTheApexScale() {
        // A dark bedroom: f/1.6, 1/30 s, ISO 1000. A lit room: f/1.6, 1/120 s, ISO 50.
        XCTAssertEqual(LightCheck.brightness(aperture: 1.6, exposure: 1.0 / 30, iso: 1000) ?? 0, -2.06, accuracy: 0.01)
        XCTAssertEqual(LightCheck.brightness(aperture: 1.6, exposure: 1.0 / 120, iso: 50) ?? 0, 4.26, accuracy: 0.01)
        XCTAssertNil(LightCheck.brightness(aperture: 1.6, exposure: 0, iso: 50))
    }

    func testNonFiniteReadingsAreIgnored() {
        var check = LightCheck()
        check.add(brightness: .nan, at: 0)
        XCTAssertNil(check.level)
    }
}

final class AnchorCodeTests: XCTestCase {
    func testATagIsStoredAsPrefixedHex() {
        XCTAssertEqual(AnchorCode.tag(identifier: [0x04, 0xA1, 0x0B]), "NFC:04A10B")
        XCTAssertNil(AnchorCode.tag(identifier: []))
    }

    func testTagsAndBarcodesAreToldApart() {
        XCTAssertTrue(AnchorCode.isTag("NFC:04A10B"))
        XCTAssertTrue(AnchorCode.isTag("nfc:04a10b"))
        XCTAssertFalse(AnchorCode.isTag("5012345678900"))
    }

    func testTheSameTagMatches() {
        XCTAssertEqual(BarcodeMatch.compare(scanned: "NFC:04A10B", registered: "nfc:04a10b"), .match)
        XCTAssertEqual(BarcodeMatch.compare(scanned: "NFC:04A10C", registered: "NFC:04A10B"), .mismatch)
    }
}

final class RoutineStorageTests: XCTestCase {
    func testStoredSuggestionsBecomeEmptySoTheyFollowTheLanguage() {
        XCTAssertEqual(Routine.stored(["Drink a glass of water", "Stretch", " Move for one minute "]), ["", "Stretch", ""])
        XCTAssertEqual(Routine.steps(["", "Stretch", ""]), [Routine.defaults[0], "Stretch", Routine.defaults[2]])
    }
}

final class WakeRegularityTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return c
    }

    /// A morning on 2026-12-<day> with the alarm at hour:minute.
    private func morning(_ day: Int, _ hour: Int, _ minute: Int, seconds: Int = 0) -> FloorTime {
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
        return FloorTime(firedAt: date, seconds: seconds)
    }

    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 12))! }

    func testTooFewMorningsGiveNothing() {
        XCTAssertNil(WakeRegularity.make([morning(10, 7, 0), morning(11, 7, 0)], now: now, calendar: calendar))
    }

    func testTheSameTimeEveryDayIsSteady() {
        // 7-11 December 2026 is Monday to Friday.
        let list = (7...11).map { morning($0, 7, 0, seconds: 120) }
        let r = WakeRegularity.make(list, now: now, calendar: calendar)
        XCTAssertEqual(r?.mornings, 5)
        XCTAssertEqual(r?.averageMinute, 7 * 60 + 2)
        XCTAssertEqual(r?.spreadMinutes, 0)
        XCTAssertEqual(r?.level, .steady)
        XCTAssertNil(r?.weekendShiftMinutes)
    }

    func testLateWeekendsShowAsAShift() {
        // 5-6 December are Saturday and Sunday.
        let list = [morning(5, 9, 0), morning(6, 9, 0), morning(7, 7, 0), morning(8, 7, 0), morning(9, 7, 0)]
        let r = WakeRegularity.make(list, now: now, calendar: calendar)
        XCTAssertEqual(r?.weekendShiftMinutes, 120)
        // Average 7:48; distances 72, 72, 48, 48, 48 -> 57.6.
        XCTAssertEqual(r?.spreadMinutes, 58)
        XCTAssertEqual(r?.level, .irregular)
    }

    func testOldMorningsAreLeftOut() {
        let list = [morning(1, 5, 0), morning(9, 7, 0), morning(10, 7, 0), morning(11, 7, 0)]
        XCTAssertEqual(WakeRegularity.make(list, now: now, calendar: calendar, days: 7)?.mornings, 3)
    }

    func testClockTimeWraps() {
        XCTAssertEqual(WakeRegularity.clockTime(7 * 60 + 5), "07:05")
        XCTAssertEqual(WakeRegularity.clockTime(1440 + 30), "00:30")
    }

    func testUnderTargetCountsTheLastThirtyDays() {
        let list = [morning(9, 7, 0, seconds: 90), morning(10, 7, 0, seconds: 200), morning(11, 7, 0, seconds: 120)]
        let r = FloorTimes.underTarget(list, target: 120, now: now, calendar: calendar)
        XCTAssertEqual(r?.under, 2)
        XCTAssertEqual(r?.total, 3)
        XCTAssertNil(FloorTimes.underTarget(list, target: nil, now: now, calendar: calendar))
    }
}

final class AlarmBoardTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return c
    }

    /// 2026-12-<day> at hour:minute. 7 December 2026 is a Monday.
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func weekdays(backupUntil: Date?) -> AlarmBoard.Alarm {
        AlarmBoard.Alarm(hour: 7, minute: 0, weekdays: [2, 3, 4, 5, 6], backupUntil: backupUntil)
    }

    func testNoAlarmSaysSo() {
        XCTAssertEqual(AlarmBoard().status(at: at(9, 12), calendar: calendar), .noAlarm)
        XCTAssertEqual(AlarmBoard().changes(after: at(9, 12), calendar: calendar), [])
    }

    func testReadyWhenBackupsCoverTheNextRing() {
        let board = AlarmBoard(alarms: [weekdays(backupUntil: at(11, 8))])
        XCTAssertEqual(board.status(at: at(9, 12), calendar: calendar), .ready(at(10, 7)))
    }

    func testUnarmedWhenBackupsEndBeforeTheNextRing() {
        let board = AlarmBoard(alarms: [weekdays(backupUntil: at(9, 7, 12))])
        XCTAssertEqual(board.status(at: at(9, 12), calendar: calendar), .unarmed(at(10, 7)))
        XCTAssertEqual(AlarmBoard(alarms: [weekdays(backupUntil: nil)]).status(at: at(9, 12), calendar: calendar),
                       .unarmed(at(10, 7)))
    }

    func testBlockedKeepsTheTimeAndWinsOverReady() {
        let board = AlarmBoard(alarms: [weekdays(backupUntil: at(20, 8))], blocked: true)
        XCTAssertEqual(board.status(at: at(9, 12), calendar: calendar), .blocked(at(10, 7)))
        XCTAssertEqual(AlarmBoard(blocked: true).status(at: at(9, 12), calendar: calendar), .blocked(nil))
    }

    func testTheEarliestAlarmWins() {
        let weekend = AlarmBoard.Alarm(hour: 9, minute: 30, weekdays: [1, 7], backupUntil: nil)
        let board = AlarmBoard(alarms: [weekend, weekdays(backupUntil: at(20, 8))])
        // Friday noon: Saturday 09:30 comes before Monday 07:00.
        XCTAssertEqual(board.status(at: at(11, 12), calendar: calendar), .unarmed(at(12, 9, 30)))
    }

    func testAtTheRingTheNextOneTakesOver() {
        let board = AlarmBoard(alarms: [weekdays(backupUntil: at(20, 8))])
        XCTAssertEqual(board.status(at: at(10, 7), calendar: calendar).fire, at(11, 7))
    }

    func testOneOffAlarmRingsAtTheNextMatchingTime() {
        let once = AlarmBoard.Alarm(hour: 6, minute: 15, weekdays: [], backupUntil: nil)
        XCTAssertEqual(AlarmBoard(alarms: [once]).status(at: at(9, 12), calendar: calendar).fire, at(10, 6, 15))
    }

    func testChangesHaveEveryMidnightBeforeTheRing() {
        let board = AlarmBoard(alarms: [weekdays(backupUntil: nil)])
        // Friday noon: the weekend's midnights, then Monday's ring.
        XCTAssertEqual(board.changes(after: at(11, 12), calendar: calendar, limit: 4),
                       [at(12, 0), at(13, 0), at(14, 0), at(14, 7)])
    }

    func testChangesAreSortedUniqueAndLimited() {
        let board = AlarmBoard(alarms: [weekdays(backupUntil: nil), weekdays(backupUntil: nil)])
        let changes = board.changes(after: at(9, 12), calendar: calendar, limit: 12)
        XCTAssertEqual(changes.count, 12)
        XCTAssertEqual(changes, changes.sorted())
        XCTAssertEqual(Set(changes).count, changes.count)
        XCTAssertTrue(changes.allSatisfy { $0 > at(9, 12) })
        XCTAssertEqual(board.changes(after: at(9, 12), calendar: calendar, limit: 0), [])
    }

    func testDayWords() {
        XCTAssertEqual(AlarmBoard.day(of: at(9, 23), at: at(9, 12), calendar: calendar), .today)
        XCTAssertEqual(AlarmBoard.day(of: at(10, 7), at: at(9, 23, 59), calendar: calendar), .tomorrow)
        XCTAssertEqual(AlarmBoard.day(of: at(11, 7), at: at(9, 12), calendar: calendar), .later)
    }

    func testRoundTripsThroughJSON() throws {
        let board = AlarmBoard(alarms: [weekdays(backupUntil: at(11, 8))], blocked: true)
        let data = try JSONEncoder().encode(board)
        XCTAssertEqual(try JSONDecoder().decode(AlarmBoard.self, from: data), board)
    }
}

final class HapticScoreTests: XCTestCase {
    private func assertValid(_ score: HapticScore, file: StaticString = #filePath, line: UInt = #line) {
        for tap in score.taps {
            XCTAssertTrue((0...1).contains(tap.intensity) && (0...1).contains(tap.sharpness), file: file, line: line)
            XCTAssertGreaterThanOrEqual(tap.at, 0, file: file, line: line)
        }
        if let swell = score.swell {
            XCTAssertTrue((0...1).contains(swell.intensity) && (0...1).contains(swell.sharpness), file: file, line: line)
            XCTAssertEqual(swell.envelope.map(\.time), swell.envelope.map(\.time).sorted(), file: file, line: line)
            XCTAssertTrue(swell.envelope.allSatisfy { (0...swell.duration).contains($0.time) && (0...1).contains($0.level) },
                          file: file, line: line)
        }
    }

    func testFootfallLandsHeelFirstThenSwellsWithTheChord() {
        let score = HapticScore.footfall
        assertValid(score)
        XCTAssertEqual(score.taps.first?.at, 0)
        XCTAssertEqual(score.taps.map(\.intensity).max(), score.taps.first?.intensity)
        XCTAssertEqual(score.swell?.at, HapticScore.chordSettles)
        // The chord file is 1.6 s; the haptic ends before it does.
        XCTAssertLessThanOrEqual(score.length, 1.6)
        XCTAssertEqual(score.swell?.envelope.last?.level, 0)
    }

    func testHoldGrowsForTheWholeHold() {
        let score = HapticScore.hold(duration: 1.2)
        assertValid(score)
        XCTAssertEqual(score.length, 1.2, accuracy: 0.0001)
        let levels = score.swell?.envelope.map(\.level) ?? []
        XCTAssertEqual(levels, levels.sorted())
        XCTAssertEqual(levels.last, 1)
        XCTAssertEqual(HapticScore.hold(duration: 0).length, 0.1, accuracy: 0.0001)
    }
}

final class SleepLinkTests: XCTestCase {
    private let alarm = Date(timeIntervalSince1970: 1_800_000_000)

    private func span(_ fromHoursBefore: Double, _ toHoursBefore: Double) -> DateInterval {
        DateInterval(start: alarm.addingTimeInterval(-fromHoursBefore * 3600),
                     end: alarm.addingTimeInterval(-toHoursBefore * 3600))
    }

    func testOverlappingSourcesCountOnce() {
        // A watch and a sleep app both write 23:00 to 06:30 for a 07:00 alarm.
        let asleep = SleepNight.asleepSeconds([span(8, 0.5), span(8, 0.5), span(7, 1)], before: alarm)
        XCTAssertEqual(asleep, 7.5 * 3600)
    }

    func testGapsAreNotSleep() {
        let asleep = SleepNight.asleepSeconds([span(8, 5), span(4.5, 0.5)], before: alarm)
        XCTAssertEqual(asleep, 7 * 3600)
    }

    func testOnlyTheNightBeforeCounts() {
        // An afternoon nap 20 hours before is outside the window; the night is clipped at 15 hours.
        let asleep = SleepNight.asleepSeconds([span(21, 19), span(16, 1)], before: alarm)
        XCTAssertEqual(asleep, 14 * 3600)
    }

    func testAShortTrackedNightIsNoData() {
        XCTAssertNil(SleepNight.asleepSeconds([span(1.5, 0.5)], before: alarm))
        XCTAssertNil(SleepNight.asleepSeconds([], before: alarm))
    }

    func testShortNightsThatSlowYouDownAreNamed() {
        let pairs = [
            SleepLink.Pair(sleep: 7.5 * 3600, seconds: 100),
            SleepLink.Pair(sleep: 8 * 3600, seconds: 120),
            SleepLink.Pair(sleep: 5.5 * 3600, seconds: 200),
            SleepLink.Pair(sleep: 6 * 3600, seconds: 180)
        ]
        let link = SleepLink.make(pairs)
        XCTAssertEqual(link?.nights, 4)
        XCTAssertEqual(link?.afterLong, 110)
        XCTAssertEqual(link?.afterShort, 190)
        XCTAssertEqual(link?.verdict, .slowerAfterShort(80))
        XCTAssertEqual(link?.averageSleep ?? 0, 6.75 * 3600, accuracy: 0.001)
    }

    func testSmallGapsAreNoClearDifference() {
        let pairs = [
            SleepLink.Pair(sleep: 7.5 * 3600, seconds: 300),
            SleepLink.Pair(sleep: 8 * 3600, seconds: 300),
            SleepLink.Pair(sleep: 5.5 * 3600, seconds: 330),
            SleepLink.Pair(sleep: 6 * 3600, seconds: 330)
        ]
        // 30 seconds, but only 10 %.
        XCTAssertEqual(SleepLink.make(pairs)?.verdict, .noClearDifference)
    }

    func testOneSideTooThinNeedsMore() {
        let pairs = [
            SleepLink.Pair(sleep: 7.5 * 3600, seconds: 100),
            SleepLink.Pair(sleep: 8 * 3600, seconds: 120),
            SleepLink.Pair(sleep: 5.5 * 3600, seconds: 400)
        ]
        let link = SleepLink.make(pairs)
        XCTAssertNil(link?.afterShort)
        XCTAssertEqual(link?.verdict, .needsMore)
        XCTAssertNil(SleepLink.make([]))
    }

    func testSevenHoursCountsAsLong() {
        let pairs = [SleepLink.Pair(sleep: 7 * 3600, seconds: 100), SleepLink.Pair(sleep: 7 * 3600, seconds: 100)]
        XCTAssertEqual(SleepLink.make(pairs)?.afterLong, 100)
        XCTAssertNil(SleepLink.make(pairs)?.afterShort)
    }
}

final class WeekendPlanTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        c.locale = Locale(identifier: "tr_TR")
        return c
    }

    private let weekdays = WeekendPlan.Alarm(minute: 7 * 60, weekdays: [2, 3, 4, 5, 6])

    func testWeekendIsSaturdayAndSunday() {
        XCTAssertEqual(WeekendPlan.weekendDays(calendar: calendar), [1, 7])
    }

    func testALateWeekendAlarmIsNamed() {
        let weekend = WeekendPlan.Alarm(minute: 9 * 60 + 30, weekdays: [1, 7])
        XCTAssertEqual(WeekendPlan.gap(editing: weekend, others: [weekdays], calendar: calendar), .thisIsLater(150))
        XCTAssertEqual(WeekendPlan.gap(editing: weekdays, others: [weekend], calendar: calendar), .weekendIsLater(150))
    }

    func testUnderAnHourIsFine() {
        let weekend = WeekendPlan.Alarm(minute: 7 * 60 + 59, weekdays: [7])
        XCTAssertNil(WeekendPlan.gap(editing: weekend, others: [weekdays], calendar: calendar))
        let hour = WeekendPlan.Alarm(minute: 8 * 60, weekdays: [7])
        XCTAssertEqual(WeekendPlan.gap(editing: hour, others: [weekdays], calendar: calendar), .thisIsLater(60))
    }

    func testEveryDayOrOneOffAlarmsAreNotCompared() {
        let everyDay = WeekendPlan.Alarm(minute: 10 * 60, weekdays: Set(1...7))
        let once = WeekendPlan.Alarm(minute: 10 * 60, weekdays: [])
        XCTAssertNil(WeekendPlan.gap(editing: everyDay, others: [weekdays], calendar: calendar))
        XCTAssertNil(WeekendPlan.gap(editing: once, others: [weekdays], calendar: calendar))
    }

    func testTheEarliestWeekdayAlarmIsTheReference() {
        let early = WeekendPlan.Alarm(minute: 6 * 60, weekdays: [2, 4])
        let weekend = WeekendPlan.Alarm(minute: 8 * 60, weekdays: [1])
        XCTAssertEqual(WeekendPlan.gap(editing: weekend, others: [weekdays, early], calendar: calendar), .thisIsLater(120))
    }

    func testDurationText() {
        XCTAssertEqual(WeekendPlan.durationText(minutes: 150), "2 h 30 min")
        XCTAssertEqual(WeekendPlan.durationText(minutes: 120), "2 h")
        XCTAssertEqual(WeekendPlan.durationText(minutes: 45), "45 min")
    }
}

final class SnoozeRuleTests: XCTestCase {
    func testClampedReadsMissingAndOutOfRangeValues() {
        XCTAssertEqual(SnoozeRule.clamped(nil), 0)
        XCTAssertEqual(SnoozeRule.clamped(-1), 0)
        XCTAssertEqual(SnoozeRule.clamped(1), 1)
        XCTAssertEqual(SnoozeRule.clamped(5), 2)
    }

    func testOnlyTheFirstRingsOfferSnooze() {
        XCTAssertFalse(SnoozeRule.offersSnooze(ring: 0, allowed: nil))
        XCTAssertFalse(SnoozeRule.offersSnooze(ring: 0, allowed: 0))
        XCTAssertTrue(SnoozeRule.offersSnooze(ring: 0, allowed: 1))
        XCTAssertFalse(SnoozeRule.offersSnooze(ring: 1, allowed: 1))
        XCTAssertTrue(SnoozeRule.offersSnooze(ring: 1, allowed: 2))
        XCTAssertFalse(SnoozeRule.offersSnooze(ring: 2, allowed: 2))
        XCTAssertFalse(SnoozeRule.offersSnooze(ring: 2, allowed: 9))
    }

    func testSilencesOnlyWithAnotherRingInsideTheWindow() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(SnoozeRule.maySilence(now: now, scheduledRings: [now.addingTimeInterval(170)]))
        XCTAssertTrue(SnoozeRule.maySilence(now: now, scheduledRings: [now.addingTimeInterval(SnoozeRule.window)]))
        XCTAssertFalse(SnoozeRule.maySilence(now: now, scheduledRings: []))
        XCTAssertFalse(SnoozeRule.maySilence(now: now, scheduledRings: [now.addingTimeInterval(-10)]))
        XCTAssertFalse(SnoozeRule.maySilence(now: now, scheduledRings: [now.addingTimeInterval(SnoozeRule.window + 1)]))
    }

    func testBackupsCarryTheirRingNumber() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 22))!
        let planned = ArmingPlan.make(
            alarmID: UUID(), hour: 7, minute: 0, weekdays: [2, 3, 4, 5, 6], now: now, calendar: calendar
        )
        XCTAssertEqual(planned.first?.kind, .main)
        XCTAssertEqual(planned.first?.ring, 0)
        let firstMorning = planned.filter { $0.kind == .backup && $0.dayKey == planned.first?.dayKey }
        XCTAssertEqual(firstMorning.map(\.ring), Array(1...BackupPlanner.backupCount))
    }

    func testLogCountsPerMorningAndKeepsTheLastDays() {
        var log: [String: Int] = [:]
        log = SnoozeLog.added(log, dayKey: "2026-12-21")
        log = SnoozeLog.added(log, dayKey: "2026-12-21")
        log = SnoozeLog.added(log, dayKey: "2026-12-22")
        XCTAssertEqual(log["2026-12-21"], 2)
        XCTAssertEqual(log["2026-12-22"], 1)
        let trimmed = SnoozeLog.added(log, dayKey: "2026-12-23", keep: 2)
        XCTAssertNil(trimmed["2026-12-21"])
        XCTAssertEqual(trimmed.count, 2)
    }
}

final class SkipPlanTests: XCTestCase {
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

    private let workdays: Set<Int> = [2, 3, 4, 5, 6]
    private let id = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!

    func testTheNextRingIsTheOneThatCanBeSkipped() {
        // Thursday 10 December, 22:00. The next workday ring is Friday 07:00.
        let slot = SkipPlan.nextSkippable(hour: 7, minute: 0, weekdays: workdays, now: date("2026-12-10T22:00:00Z"), calendar: calendar)
        XCTAssertEqual(slot?.dayKey, "2026-12-11")
        XCTAssertEqual(slot?.fireDate, date("2026-12-11T07:00:00Z"))
    }

    func testAOneOffAlarmIsNotSkippedButTurnedOff() {
        XCTAssertNil(SkipPlan.nextSkippable(hour: 7, minute: 0, weekdays: [], now: date("2026-12-10T22:00:00Z"), calendar: calendar))
    }

    func testASkippedFridayLeavesTheMainAlarmWithoutFridayAndRingsNextFridayFixed() {
        let shape = SkipPlan.shape(hour: 7, minute: 0, weekdays: workdays, skipDayKey: "2026-12-11", now: date("2026-12-10T22:00:00Z"), calendar: calendar)
        XCTAssertEqual(shape.mainWeekdays, [2, 3, 4, 5])
        XCTAssertEqual(shape.skipped?.fireDate, date("2026-12-11T07:00:00Z"))
        XCTAssertEqual(shape.resume?.dayKey, "2026-12-18")
        XCTAssertEqual(shape.resume?.fireDate, date("2026-12-18T07:00:00Z"))
    }

    func testOnceTheSkippedTimeHasPassedTheWeekIsWholeAgain() {
        let shape = SkipPlan.shape(hour: 7, minute: 0, weekdays: workdays, skipDayKey: "2026-12-11", now: date("2026-12-11T07:00:01Z"), calendar: calendar)
        XCTAssertEqual(shape.mainWeekdays, workdays)
        XCTAssertNil(shape.resume)
        XCTAssertNil(shape.skipped)
    }

    func testASkipOnADayTheAlarmDoesNotRingOrABadKeyIsIgnored() {
        let now = date("2026-12-10T22:00:00Z")
        XCTAssertNil(SkipPlan.skippedFire(dayKey: "2026-12-12", hour: 7, minute: 0, weekdays: workdays, now: now, calendar: calendar))
        XCTAssertNil(SkipPlan.skippedFire(dayKey: "2026-02-31", hour: 7, minute: 0, weekdays: workdays, now: now, calendar: calendar))
        XCTAssertNil(SkipPlan.skippedFire(dayKey: "soon", hour: 7, minute: 0, weekdays: workdays, now: now, calendar: calendar))
        XCTAssertNil(SkipPlan.skippedFire(dayKey: nil, hour: 7, minute: 0, weekdays: workdays, now: now, calendar: calendar))
    }

    func testSkippingCloseToTheRingTakesTheMission() {
        let fire = date("2026-12-11T07:00:00Z")
        XCTAssertTrue(SkipPlan.needsProof(skippedFire: fire, now: date("2026-12-11T05:00:00Z")))
        XCTAssertTrue(SkipPlan.needsProof(skippedFire: fire, now: date("2026-12-11T04:00:00Z")))
        XCTAssertFalse(SkipPlan.needsProof(skippedFire: fire, now: date("2026-12-10T22:00:00Z")))
    }

    func testTheArmingPlanDropsTheSkippedMorningAndKeepsTwoChainsAhead() {
        let plan = ArmingPlan.make(
            alarmID: id, hour: 7, minute: 0, weekdays: workdays,
            now: date("2026-12-10T22:00:00Z"), calendar: calendar, skipDayKey: "2026-12-11", lead: 0
        )
        let main = plan.filter { $0.kind == .main }
        XCTAssertEqual(main.count, 1)
        XCTAssertEqual(main.first?.fingerprint, "main|7:0|2,3,4,5")
        XCTAssertFalse(plan.contains { $0.dayKey == "2026-12-11" })
        let chainDays = Set(plan.filter { $0.kind == .backup && $0.ring > 0 }.compactMap(\.dayKey))
        XCTAssertEqual(chainDays, ["2026-12-14", "2026-12-15"])
        let resume = plan.filter { $0.kind == .backup && $0.ring == 0 }
        XCTAssertEqual(resume.count, 1)
        XCTAssertEqual(resume.first?.fireDate, date("2026-12-18T07:00:00Z"))
        XCTAssertEqual(resume.first?.id, AlarmIdentity.backup(alarmID: id, dayKey: "2026-12-18", hour: 7, minute: 0, index: 0))
    }

    func testAOnceAWeekAlarmHasNoRepeatingAlarmWhileSkippedButItsResumeMorningHasAChain() {
        let plan = ArmingPlan.make(
            alarmID: id, hour: 7, minute: 0, weekdays: [6],
            now: date("2026-12-10T22:00:00Z"), calendar: calendar, skipDayKey: "2026-12-11", lead: 0
        )
        XCTAssertTrue(plan.filter { $0.kind == .main }.isEmpty)
        let resumeMorning = plan.filter { $0.dayKey == "2026-12-18" }
        XCTAssertEqual(resumeMorning.map(\.ring).sorted(), Array(0...10))
        XCTAssertEqual(resumeMorning.first { $0.ring == 0 }?.fireDate, date("2026-12-18T07:00:00Z"))
    }

    func testWithoutASkipThePlanIsUnchanged() {
        let now = date("2026-12-10T22:00:00Z")
        let plain = ArmingPlan.make(alarmID: id, hour: 7, minute: 0, weekdays: workdays, now: now, calendar: calendar, lead: 0)
        let expired = ArmingPlan.make(alarmID: id, hour: 7, minute: 0, weekdays: workdays, now: now, calendar: calendar, skipDayKey: "2026-12-10", lead: 0)
        XCTAssertEqual(plain, expired)
        XCTAssertEqual(plain.first { $0.kind == .main }?.fingerprint, "main|7:0|2,3,4,5,6")
    }

    func testTheSkipMatchesWhatAlarmKitHolds() {
        let plan = ArmingPlan.make(
            alarmID: id, hour: 7, minute: 0, weekdays: workdays,
            now: date("2026-12-10T22:00:00Z"), calendar: calendar, skipDayKey: "2026-12-11", lead: 0
        )
        let main = plan.first { $0.kind == .main }!
        XCTAssertTrue(ScheduleMatch.matches(.relative(hour: 7, minute: 0, weekdays: [2, 3, 4, 5]), plan: main))
        XCTAssertFalse(ScheduleMatch.matches(.relative(hour: 7, minute: 0, weekdays: workdays), plan: main))
    }

    func testTheNextRingPassesOverTheSkippedMorning() {
        let now = date("2026-12-10T22:00:00Z")
        XCTAssertEqual(
            NextRing.after(now, hour: 7, minute: 0, weekdays: workdays, skipDay: "2026-12-11", calendar: calendar),
            date("2026-12-14T07:00:00Z")
        )
        XCTAssertEqual(
            NextRing.after(now, hour: 7, minute: 0, weekdays: workdays, skipDay: nil, calendar: calendar),
            date("2026-12-11T07:00:00Z")
        )
        // After the skipped time the stale key changes nothing.
        XCTAssertEqual(
            NextRing.after(date("2026-12-11T08:00:00Z"), hour: 7, minute: 0, weekdays: workdays, skipDay: "2026-12-11", calendar: calendar),
            date("2026-12-14T07:00:00Z")
        )
    }

    func testTheWidgetBoardSkipsTheMorningToo() {
        let board = AlarmBoard(alarms: [
            AlarmBoard.Alarm(hour: 7, minute: 0, weekdays: workdays, backupUntil: date("2026-12-15T07:30:00Z"), skipDay: "2026-12-11")
        ])
        let now = date("2026-12-10T22:00:00Z")
        XCTAssertEqual(board.status(at: now, calendar: calendar), .ready(date("2026-12-14T07:00:00Z")))
        XCTAssertFalse(board.changes(after: now, calendar: calendar).contains(date("2026-12-11T07:00:00Z")))
    }

    func testAnOlderBoardWithoutASkipStillLoads() throws {
        let json = #"{"alarms":[{"hour":7,"minute":0,"weekdays":[2,3]}],"blocked":false}"#
        let board = try JSONDecoder().decode(AlarmBoard.self, from: Data(json.utf8))
        XCTAssertNil(board.alarms.first?.skipDay)
    }

    func testASkippedMorningDoesNotBreakTheStreak() {
        let thursday = date("2026-12-10T07:05:00Z")
        let monday = date("2026-12-14T07:05:00Z")
        XCTAssertEqual(
            MorningStreak.next(current: 4, lastSuccess: thursday, now: monday, scheduledWeekdays: workdays, calendar: calendar, skippedDayKeys: ["2026-12-11"]),
            5
        )
        XCTAssertEqual(
            MorningStreak.next(current: 4, lastSuccess: thursday, now: monday, scheduledWeekdays: workdays, calendar: calendar),
            1
        )
    }
}

final class LostAndFoundTests: XCTestCase {
    func testOneThingPerWinUpToThirty() {
        XCTAssertEqual(LostAndFound.found(wins: 0), 0)
        XCTAssertEqual(LostAndFound.found(wins: 7), 7)
        XCTAssertEqual(LostAndFound.found(wins: 45), 30)
        XCTAssertEqual(LostAndFound.found(wins: -2), 0)
    }

    func testTheFirstWinFindsTheFirstThing() {
        XCTAssertEqual(LostAndFound.newlyFound(winsBefore: 0, winsAfter: 1), 0)
        XCTAssertEqual(LostAndFound.newlyFound(winsBefore: 29, winsAfter: 30), 29)
    }

    func testNoNewThingWithoutANewWinOrAfterTheLast() {
        XCTAssertNil(LostAndFound.newlyFound(winsBefore: 5, winsAfter: 5))
        XCTAssertNil(LostAndFound.newlyFound(winsBefore: 30, winsAfter: 31))
    }

    func testEarlierUsersStartWithTheirMornings() {
        XCTAssertEqual(LostAndFound.startingWins(recordedMornings: 12, streak: 4), 12)
        XCTAssertEqual(LostAndFound.startingWins(recordedMornings: 0, streak: 3), 3)
    }
}

final class MissedMorningTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }
    private let weekdays: Set<Int> = [2, 3, 4, 5, 6]
    private let chain: TimeInterval = 30 * 60

    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    private func missed(now: String, ringsSince: String? = nil, lastWin: String? = nil, skip: String? = nil) -> Date? {
        MissedMorning.fire(hour: 7, minute: 0, weekdays: weekdays, skipDayKey: skip,
                           ringsSince: ringsSince.map(date), lastWin: lastWin.map(date),
                           now: date(now), chain: chain, calendar: calendar)
    }

    func testAChainThatRangOutWithoutAWinIsAMiss() {
        // Wednesday 16 December 2026.
        XCTAssertEqual(missed(now: "2026-12-16T09:00:00Z", lastWin: "2026-12-15T07:02:00Z"), date("2026-12-16T07:00:00Z"))
    }

    func testAWinAfterTheRingIsNotAMiss() {
        XCTAssertNil(missed(now: "2026-12-16T09:00:00Z", lastWin: "2026-12-16T07:04:00Z"))
    }

    func testNotAMissWhileBackupsMayStillRing() {
        XCTAssertNil(missed(now: "2026-12-16T07:20:00Z"))
    }

    func testAnAlarmSetAfterItsOwnTimeNeverRang() {
        XCTAssertNil(missed(now: "2026-12-16T11:00:00Z", ringsSince: "2026-12-16T10:30:00Z"))
    }

    func testASkippedMorningIsNotAMiss() {
        XCTAssertNil(missed(now: "2026-12-16T09:00:00Z", skip: "2026-12-16"))
    }

    func testADayWithoutARingIsNotAMiss() {
        // Saturday 19 December: weekdays only.
        XCTAssertNil(missed(now: "2026-12-19T09:00:00Z"))
    }

    func testYesterdaysRingIsNotTodaysMiss() {
        XCTAssertNil(missed(now: "2026-12-16T06:30:00Z"))
    }
}

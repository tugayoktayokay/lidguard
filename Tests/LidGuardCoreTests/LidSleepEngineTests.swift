import XCTest
@testable import LidGuardCore

final class LidSleepEngineTests: XCTestCase {
    func testNormalLidCloseTriggersSleepAfterRequiredHits() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            enabled: true,
            dryRun: false,
            darkThreshold: 50_000,
            requiredDarkHits: 3,
            minIdleSeconds: 2.5,
            wakeCooldownSeconds: 10.0,
            edgeTriggerOnly: true
        ))

        XCTAssertEqual(engine.evaluate(rawLight: 200_000, idleSeconds: 0.1, now: 100), .bright(rawValue: 200_000))
        XCTAssertEqual(engine.evaluate(rawLight: 1_000, idleSeconds: 3.0, now: 101), .darkCounting(rawValue: 1_000, hits: 1, required: 3))
        XCTAssertEqual(engine.evaluate(rawLight: 500, idleSeconds: 3.8, now: 102), .darkCounting(rawValue: 500, hits: 2, required: 3))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 4.6, now: 103), .triggeredSleep(rawValue: 0))
    }

    func testDryRunModeNeverTriggersRealSleep() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            enabled: true,
            dryRun: true,
            darkThreshold: 50_000,
            requiredDarkHits: 2,
            minIdleSeconds: 2.0,
            edgeTriggerOnly: true
        ))

        _ = engine.evaluate(rawLight: 100_000, idleSeconds: 5.0, now: 10)
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 5.0, now: 11), .darkCounting(rawValue: 0, hits: 1, required: 2))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 5.8, now: 12), .triggeredDryRun(rawValue: 0))
    }

    func testUserTypingInDarkRoomPreventsSleep() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            darkThreshold: 50_000,
            requiredDarkHits: 2,
            minIdleSeconds: 2.5
        ))

        _ = engine.evaluate(rawLight: 150_000, idleSeconds: 0.0, now: 10)
        // User is actively typing (idle < 2.5s)
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 0.4, now: 11), .ignoredUserActive(rawValue: 0, idleSeconds: 0.4))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 1.2, now: 12), .ignoredUserActive(rawValue: 0, idleSeconds: 1.2))
        XCTAssertEqual(engine.darkHits, 0)
    }

    func testWakeCooldownAndDarkRoomEdgeProtectionPreventSleepLoop() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            darkThreshold: 50_000,
            requiredDarkHits: 2,
            minIdleSeconds: 2.0,
            wakeCooldownSeconds: 10.0,
            edgeTriggerOnly: true
        ))

        engine.notifySystemDidWake(now: 100)

        // During cooldown
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 20.0, now: 105), .wakeCooldown(remainingSeconds: 5.0))

        // After cooldown, still in a dark room -> edgeTriggerOnly prevents sleep loop
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 25.0, now: 111), .ignoredAlreadyDark(rawValue: 0))

        // Once bright light is seen again, subsequent lid close works normally
        XCTAssertEqual(engine.evaluate(rawLight: 80_000, idleSeconds: 1.0, now: 112), .bright(rawValue: 80_000))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 5.0, now: 113), .darkCounting(rawValue: 0, hits: 1, required: 2))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 6.0, now: 114), .triggeredSleep(rawValue: 0))
    }

    func testDisabledEngineNeverTriggers() {
        let engine = LidSleepEngine(config: LidGuardConfig(enabled: false))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 100.0, now: 50), .disabled)
    }

    func testBriefDarknessResetsCounterWhenLightReturns() {
        let engine = LidSleepEngine(config: LidGuardConfig(darkThreshold: 50_000, requiredDarkHits: 3, minIdleSeconds: 1.0))
        _ = engine.evaluate(rawLight: 100_000, idleSeconds: 5.0, now: 1)
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 5.0, now: 2), .darkCounting(rawValue: 0, hits: 1, required: 3))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 5.8, now: 3), .darkCounting(rawValue: 0, hits: 2, required: 3))
        // Hand moves away from sensor
        XCTAssertEqual(engine.evaluate(rawLight: 90_000, idleSeconds: 6.0, now: 4), .bright(rawValue: 90_000))
        XCTAssertEqual(engine.darkHits, 0)
    }

    func testExternalDisplayPausesSleepInClamshellMode() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            darkThreshold: 50_000,
            requiredDarkHits: 2,
            minIdleSeconds: 2.0,
            pauseOnExternalDisplay: true
        ))

        _ = engine.evaluate(rawLight: 120_000, idleSeconds: 0.0, now: 10, externalDisplayConnected: false)

        // External display plugged in and lid closed (0 lux, idle for 30s) -> stays awake
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 30.0, now: 40, externalDisplayConnected: true), .pausedExternalDisplay)
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 60.0, now: 70, externalDisplayConnected: true), .pausedExternalDisplay)
        XCTAssertEqual(engine.darkHits, 0)

        // External display unplugged while lid is still closed -> resumes and triggers sleep
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 61.0, now: 71, externalDisplayConnected: false), .darkCounting(rawValue: 0, hits: 1, required: 2))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 62.0, now: 72, externalDisplayConnected: false), .triggeredSleep(rawValue: 0))
    }

    func testExternalDisplayProtectionCanBeDisabled() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            darkThreshold: 50_000,
            requiredDarkHits: 1,
            minIdleSeconds: 2.0,
            pauseOnExternalDisplay: false
        ))

        _ = engine.evaluate(rawLight: 120_000, idleSeconds: 0.0, now: 10, externalDisplayConnected: true)
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 5.0, now: 15, externalDisplayConnected: true), .triggeredSleep(rawValue: 0))
    }

    func testBrightLightDuringWakeCooldownArmsNextSleep() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            darkThreshold: 50_000,
            requiredDarkHits: 2,
            minIdleSeconds: 2.0,
            wakeCooldownSeconds: 10.0,
            edgeTriggerOnly: true
        ))

        // First sleep cycle
        _ = engine.evaluate(rawLight: 150_000, idleSeconds: 0.0, now: 10)
        _ = engine.evaluate(rawLight: 0, idleSeconds: 5.0, now: 11)
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 6.0, now: 12), .triggeredSleep(rawValue: 0))

        // System wakes, user opens lid briefly during the 10s cooldown (bright light seen),
        // then closes lid before cooldown finishes.
        engine.notifySystemDidWake(now: 100)
        XCTAssertEqual(engine.evaluate(rawLight: 120_000, idleSeconds: 0.5, now: 103), .wakeCooldown(remainingSeconds: 7.0))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 1.0, now: 108), .wakeCooldown(remainingSeconds: 2.0))

        // Once cooldown ends, lid is already closed -> MUST still trigger second sleep!
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 4.0, now: 111), .darkCounting(rawValue: 0, hits: 1, required: 2))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 5.0, now: 112), .triggeredSleep(rawValue: 0))
    }

    func testSecondSleepCycleAfterWakeInDimRoomWorksViaRelativeDrop() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            darkThreshold: 50_000,
            requiredDarkHits: 2,
            minIdleSeconds: 2.0,
            wakeCooldownSeconds: 10.0,
            edgeTriggerOnly: true
        ))

        // First sleep works (initial wasBright = true)
        _ = engine.evaluate(rawLight: 0, idleSeconds: 5.0, now: 10)
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 6.0, now: 11), .triggeredSleep(rawValue: 0))

        // Wake in a dim room (25_000 < 50_000 threshold, e.g. evening lamp)
        engine.notifySystemDidWake(now: 100)
        _ = engine.evaluate(rawLight: 25_000, idleSeconds: 0.2, now: 105)
        // Still open in dim room after cooldown -> should NOT sleep while open
        XCTAssertEqual(engine.evaluate(rawLight: 25_000, idleSeconds: 10.0, now: 115), .ignoredAlreadyDark(rawValue: 25_000))

        // User physically closes lid -> light drops sharply from 25_000 to 0
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 5.0, now: 120), .darkCounting(rawValue: 0, hits: 1, required: 2))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 6.0, now: 121), .triggeredSleep(rawValue: 0))
    }

    func testMultipleConsecutiveSleepWakeCycles() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            darkThreshold: 50_000,
            requiredDarkHits: 2,
            minIdleSeconds: 2.0,
            wakeCooldownSeconds: 10.0,
            edgeTriggerOnly: true
        ))

        for cycle in 0..<3 {
            let base = TimeInterval(cycle * 100)
            _ = engine.evaluate(rawLight: 100_000, idleSeconds: 0.5, now: base + 20)
            _ = engine.evaluate(rawLight: 0, idleSeconds: 3.0, now: base + 25)
            XCTAssertEqual(
                engine.evaluate(rawLight: 0, idleSeconds: 4.0, now: base + 26),
                .triggeredSleep(rawValue: 0),
                "Cycle \(cycle + 1) failed to trigger sleep"
            )
            engine.notifySystemWillSleep()
            engine.notifySystemDidWake(now: base + 50)
        }
    }

    func testClockJumpBackwardsDoesNotFreezeCooldown() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            darkThreshold: 50_000,
            requiredDarkHits: 1,
            minIdleSeconds: 2.0,
            wakeCooldownSeconds: 10.0,
            edgeTriggerOnly: true
        ))

        engine.notifySystemDidWake(now: 10_000)
        // NTP adjusts wall clock backwards by 1 hour
        let outcome = engine.evaluate(rawLight: 100_000, idleSeconds: 0.0, now: 6_400)
        XCTAssertEqual(outcome, .wakeCooldown(remainingSeconds: 10.0))
        // 11 seconds later, cooldown must have expired
        XCTAssertEqual(engine.evaluate(rawLight: 100_000, idleSeconds: 0.0, now: 6_411), .bright(rawValue: 100_000))
    }

    func testRejectedSleepAttemptRetriesAfterCooldown() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            darkThreshold: 50_000,
            requiredDarkHits: 2,
            minIdleSeconds: 2.0,
            wakeCooldownSeconds: 10.0,
            edgeTriggerOnly: true
        ))

        _ = engine.evaluate(rawLight: 100_000, idleSeconds: 0.0, now: 10)
        _ = engine.evaluate(rawLight: 0, idleSeconds: 4.0, now: 11)
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 5.0, now: 12), .triggeredSleep(rawValue: 0))

        // Suppose pmset sleepnow was rejected by a power assertion (no willSleep/didWake arrived).
        // During cooldown it waits without spamming pmset:
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 8.0, now: 15), .wakeCooldown(remainingSeconds: 7.0))

        // Once cooldown expires and lid is still closed, it MUST retry sleep instead of locking up:
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 16.0, now: 23), .darkCounting(rawValue: 0, hits: 1, required: 2))
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 17.0, now: 24), .triggeredSleep(rawValue: 0))
    }

    func testStaleDimLightSpikeDoesNotCauseFalsePositiveHoursLater() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            darkThreshold: 50_000,
            requiredDarkHits: 1,
            minIdleSeconds: 2.0,
            wakeCooldownSeconds: 10.0,
            edgeTriggerOnly: true
        ))

        engine.notifySystemDidWake(now: 100)
        // Brief phone flashlight spike during evening
        _ = engine.evaluate(rawLight: 20_000, idleSeconds: 0.5, now: 120)
        // 5 minutes later in dark room, user pauses typing for 5 seconds -> must NOT sleep
        XCTAssertEqual(engine.evaluate(rawLight: 0, idleSeconds: 5.0, now: 420), .ignoredAlreadyDark(rawValue: 0))
    }

    func testDimRoomRelativeDropWorksWithSlightLightLeakAndHighThreshold() {
        let engine = LidSleepEngine(config: LidGuardConfig(
            darkThreshold: 100_000,
            requiredDarkHits: 1,
            minIdleSeconds: 2.0,
            wakeCooldownSeconds: 10.0,
            edgeTriggerOnly: true
        ))

        engine.notifySystemDidWake(now: 100)
        // Evening dim room (15_000 < 100_000 sensitive threshold)
        _ = engine.evaluate(rawLight: 15_000, idleSeconds: 0.5, now: 115)
        // Lid closes with slight light leak (2_500 <= 15_000/5 = 3_000) within 30s
        XCTAssertEqual(engine.evaluate(rawLight: 2_500, idleSeconds: 5.0, now: 125), .triggeredSleep(rawValue: 2_500))
    }
}

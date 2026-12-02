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
}

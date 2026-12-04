import Foundation

public struct LidGuardConfig: Equatable {
    public var enabled: Bool
    public var dryRun: Bool
    public var darkThreshold: Int64
    public var requiredDarkHits: Int
    public var minIdleSeconds: TimeInterval
    public var wakeCooldownSeconds: TimeInterval
    public var edgeTriggerOnly: Bool
    public var pauseOnExternalDisplay: Bool

    public init(
        enabled: Bool = true,
        dryRun: Bool = false,
        darkThreshold: Int64 = 50_000,
        requiredDarkHits: Int = 3,
        minIdleSeconds: TimeInterval = 2.5,
        wakeCooldownSeconds: TimeInterval = 10.0,
        edgeTriggerOnly: Bool = true,
        pauseOnExternalDisplay: Bool = true
    ) {
        self.enabled = enabled
        self.dryRun = dryRun
        self.darkThreshold = darkThreshold
        self.requiredDarkHits = requiredDarkHits
        self.minIdleSeconds = minIdleSeconds
        self.wakeCooldownSeconds = wakeCooldownSeconds
        self.edgeTriggerOnly = edgeTriggerOnly
        self.pauseOnExternalDisplay = pauseOnExternalDisplay
    }
}

public enum TickOutcome: Equatable {
    case disabled
    case pausedExternalDisplay
    case wakeCooldown(remainingSeconds: TimeInterval)
    case sensorUnavailable
    case bright(rawValue: Int64)
    case ignoredAlreadyDark(rawValue: Int64)
    case ignoredUserActive(rawValue: Int64, idleSeconds: TimeInterval)
    case darkCounting(rawValue: Int64, hits: Int, required: Int)
    case triggeredDryRun(rawValue: Int64)
    case triggeredSleep(rawValue: Int64)
}

/// Pure, deterministic state machine for lid-close detection via ambient light.
/// Fully testable in isolation without touching real hardware or sleeping the Mac.
public final class LidSleepEngine {
    public var config: LidGuardConfig
    public private(set) var darkHits: Int = 0
    public private(set) var wasBright: Bool = true
    public private(set) var lastRawLight: Int64?
    public private(set) var postWakePeakLight: Int64 = 0
    public private(set) var lastDimLightAt: TimeInterval?
    public private(set) var wakeCooldownUntil: TimeInterval = 0

    /// Window during which a sharp drop from dim ambient light to near-zero is treated as lid close.
    private static let dimLightDropWindowSeconds: TimeInterval = 30.0

    public init(config: LidGuardConfig = LidGuardConfig()) {
        self.config = config
    }

    public func notifySystemWillSleep() {
        darkHits = 0
        postWakePeakLight = 0
        lastDimLightAt = nil
        if config.edgeTriggerOnly {
            wasBright = false
        }
    }

    public func notifySystemDidWake(now: TimeInterval) {
        darkHits = 0
        postWakePeakLight = 0
        lastDimLightAt = nil
        wakeCooldownUntil = now + config.wakeCooldownSeconds
        if config.edgeTriggerOnly {
            wasBright = false
        }
    }

    public func resetCounters() {
        darkHits = 0
    }

    /// Evaluates one sensor sample and returns what action should be taken.
    public func evaluate(
        rawLight: Int64?,
        idleSeconds: TimeInterval,
        now: TimeInterval,
        externalDisplayConnected: Bool = false
    ) -> TickOutcome {
        if let rawLight {
            lastRawLight = rawLight
        }

        guard config.enabled else {
            darkHits = 0
            return .disabled
        }

        if config.pauseOnExternalDisplay && externalDisplayConnected {
            darkHits = 0
            return .pausedExternalDisplay
        }

        // Guard against backward wall-clock jumps (e.g. NTP adjustment after wake)
        if wakeCooldownUntil - now > config.wakeCooldownSeconds {
            wakeCooldownUntil = now + config.wakeCooldownSeconds
        }

        let significantDimLight = max(Int64(4_000), min(Int64(12_000), config.darkThreshold / 5))

        if now < wakeCooldownUntil {
            darkHits = 0
            // Track bright / dim-room light even during cooldown so closing the lid
            // shortly after waking still arms the next sleep cycle instead of getting stuck.
            if let light = rawLight {
                if light >= significantDimLight {
                    postWakePeakLight = max(postWakePeakLight, light)
                    lastDimLightAt = now
                }
                if light >= config.darkThreshold {
                    wasBright = true
                }
            }
            return .wakeCooldown(remainingSeconds: wakeCooldownUntil - now)
        }

        guard let light = rawLight else {
            return .sensorUnavailable
        }

        if light >= significantDimLight {
            postWakePeakLight = max(postWakePeakLight, light)
            lastDimLightAt = now
        }

        if light >= config.darkThreshold {
            darkHits = 0
            wasBright = true
            return .bright(rawValue: light)
        }

        // Light is below threshold
        if config.edgeTriggerOnly && !wasBright {
            // If the user was recently in a dim room (below threshold, e.g. evening lighting) and
            // physically closed the lid (light drops sharply to near-zero within 30s), arm sleep.
            let lidClosedCeiling = min(config.darkThreshold / 4, max(Int64(2_000), postWakePeakLight / 5))
            let isRecentDimLight = lastDimLightAt.map { (now - $0) <= Self.dimLightDropWindowSeconds && now >= $0 } ?? false
            if isRecentDimLight && postWakePeakLight >= significantDimLight && light <= lidClosedCeiling {
                wasBright = true
            } else {
                darkHits = 0
                return .ignoredAlreadyDark(rawValue: light)
            }
        }

        if idleSeconds < config.minIdleSeconds {
            darkHits = 0
            return .ignoredUserActive(rawValue: light, idleSeconds: idleSeconds)
        }

        darkHits += 1
        if darkHits >= max(1, config.requiredDarkHits) {
            darkHits = 0
            postWakePeakLight = 0
            lastDimLightAt = nil
            if config.dryRun {
                wasBright = false
                return .triggeredDryRun(rawValue: light)
            } else {
                // Cooldown prevents rapid-fire pmset calls while leaving `wasBright` armed if
                // macOS rejects sleep due to a power assertion; `willSleep`/`didWake` clears `wasBright`
                // once the Mac actually enters sleep.
                wakeCooldownUntil = now + config.wakeCooldownSeconds
                return .triggeredSleep(rawValue: light)
            }
        }

        return .darkCounting(rawValue: light, hits: darkHits, required: max(1, config.requiredDarkHits))
    }

    public static func formatLux(_ rawValue: Int64?) -> String {
        guard let raw = rawValue else { return "Unavailable" }
        let lux = Double(raw) / 65_536.0
        return String(format: "%.2f lux (%lld)", lux, raw)
    }
}

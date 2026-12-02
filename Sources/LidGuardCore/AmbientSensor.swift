import Foundation
import IOKit
import CoreGraphics

public protocol AmbientSensorReading {
    func readMaxAmbientBrightness() -> Int64?
}

public protocol IdleTimeReading {
    func currentIdleSeconds() -> TimeInterval
}

public protocol SleepExecuting {
    @discardableResult
    func sleepNow() -> Bool
}

/// Native IOKit reader for Apple Silicon (M1/M2/M3/M4+) ambient light sensor.
/// Queries IOMobileFramebuffer services directly with zero subprocesses.
public final class IOKitAmbientSensor: AmbientSensorReading {
    public init() {}

    public func readMaxAmbientBrightness() -> Int64? {
        guard let matching = IOServiceMatching("IOMobileFramebuffer") else {
            return nil
        }

        var iterator: io_iterator_t = 0
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard kr == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var maxBrightness: Int64?
        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }

            if let unmanaged = IORegistryEntryCreateCFProperty(
                service,
                "AmbientBrightness" as CFString,
                kCFAllocatorDefault,
                0
            ) {
                let value = unmanaged.takeRetainedValue()
                if let num = value as? NSNumber {
                    let raw = num.int64Value
                    if let currentMax = maxBrightness {
                        if raw > currentMax { maxBrightness = raw }
                    } else {
                        maxBrightness = raw
                    }
                }
            }
        }

        return maxBrightness
    }
}

/// Reads seconds since the last keyboard, mouse, or trackpad HID event.
public final class CoreGraphicsIdleReader: IdleTimeReading {
    public init() {}

    public func currentIdleSeconds() -> TimeInterval {
        let anyInput = CGEventType(rawValue: ~0) ?? .null
        return CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: anyInput)
    }
}

/// Triggers macOS system sleep safely via pmset (no root required).
public final class SystemSleepExecutor: SleepExecuting {
    public init() {}

    @discardableResult
    public func sleepNow() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["sleepnow"]
        do {
            try process.run()
            return true
        } catch {
            return false
        }
    }
}

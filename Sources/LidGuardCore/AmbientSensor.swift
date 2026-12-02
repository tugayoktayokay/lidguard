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

public protocol ExternalDisplayDetecting {
    func hasExternalDisplayConnected() -> Bool
}

/// Detects whether any non-built-in (external) display is currently online.
/// Protects clamshell / external monitor workflows from unwanted sleep.
public final class CoreGraphicsDisplayDetector: ExternalDisplayDetecting {
    public init() {}

    public func hasExternalDisplayConnected() -> Bool {
        var displayCount: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            return false
        }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetOnlineDisplayList(displayCount, &displays, &displayCount) == .success else {
            return false
        }
        return displays.prefix(Int(displayCount)).contains { CGDisplayIsBuiltin($0) == 0 }
    }
}

/// Native IOKit reader for Apple Silicon (M1/M2/M3/M4+) ambient light sensor.
/// Queries the built-in display's IOMobileFramebuffer directly (ignoring external/unused
/// display pipes that report a hardcoded 65536 dummy value) with zero subprocesses.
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

        var builtInBrightness: Int64?
        var fallbackBrightness: Int64?

        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }

            guard let raw = readInt64Property(service, key: "AmbientBrightness") else {
                continue
            }

            if fallbackBrightness == nil {
                fallbackBrightness = raw
            }

            let isBuiltIn = readBoolProperty(service, key: "IOMFBSupports2DBL") == true
                || readBoolProperty(service, key: "BLMPowergateEnable") == true

            if isBuiltIn {
                builtInBrightness = raw
                break
            }
        }

        return builtInBrightness ?? fallbackBrightness
    }

    private func readInt64Property(_ service: io_registry_entry_t, key: String) -> Int64? {
        guard let unmanaged = IORegistryEntryCreateCFProperty(
            service,
            key as CFString,
            kCFAllocatorDefault,
            0
        ) else {
            return nil
        }
        return (unmanaged.takeRetainedValue() as? NSNumber)?.int64Value
    }

    private func readBoolProperty(_ service: io_registry_entry_t, key: String) -> Bool? {
        guard let unmanaged = IORegistryEntryCreateCFProperty(
            service,
            key as CFString,
            kCFAllocatorDefault,
            0
        ) else {
            return nil
        }
        return (unmanaged.takeRetainedValue() as? NSNumber)?.boolValue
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

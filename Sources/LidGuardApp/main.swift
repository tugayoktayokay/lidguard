import AppKit
import Foundation
import LidGuardCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let sensor = IOKitAmbientSensor()
    private let idleReader = CoreGraphicsIdleReader()
    private let sleepExecutor = SystemSleepExecutor()
    private let launchAgent = LaunchAgentManager()

    private var engine: LidSleepEngine!
    private var statusItem: NSStatusItem!
    private var pollTimer: Timer?

    private var dryRunTriggerCount = 0
    private var lastEventSummary = "Ready"
    private let startInDryRun: Bool

    private enum Keys {
        static let enabled = "lidguard.enabled"
        static let dryRun = "lidguard.dryRun"
        static let threshold = "lidguard.darkThreshold"
        static let edgeOnly = "lidguard.edgeTriggerOnly"
    }

    init(startInDryRun: Bool) {
        self.startInDryRun = startInDryRun
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let defaults = UserDefaults.standard
        let enabled = defaults.object(forKey: Keys.enabled) as? Bool ?? true
        let savedDryRun = defaults.object(forKey: Keys.dryRun) as? Bool ?? false
        let threshold = Int64(defaults.object(forKey: Keys.threshold) as? Int ?? 50_000)
        let edgeOnly = defaults.object(forKey: Keys.edgeOnly) as? Bool ?? true

        let config = LidGuardConfig(
            enabled: enabled,
            dryRun: startInDryRun || savedDryRun,
            darkThreshold: threshold,
            requiredDarkHits: 3,
            minIdleSeconds: 2.5,
            wakeCooldownSeconds: 10.0,
            edgeTriggerOnly: edgeOnly
        )
        engine = LidSleepEngine(config: config)

        setupStatusItem()
        observeWakeEvents()
        startPolling()
        updateUI()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusIcon()
        rebuildMenu()
    }

    private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        let symbolName: String
        let tooltip: String
        if !engine.config.enabled {
            symbolName = "pause.circle"
            tooltip = "LidGuard: Paused"
        } else if engine.config.dryRun {
            symbolName = "testtube.2"
            tooltip = "LidGuard: Dry-Run Test Mode (Will NOT sleep)"
        } else {
            symbolName = "moon.zzz.fill"
            tooltip = "LidGuard: Active"
        }

        if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "LidGuard") {
            image.isTemplate = true
            button.image = image
            button.title = ""
        } else {
            button.title = engine.config.enabled ? (engine.config.dryRun ? "TEST" : "LG") : "OFF"
        }
        button.toolTip = "\(tooltip) — \(LidSleepEngine.formatLux(engine.lastRawLight))"
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        // Toggle active
        let toggleItem = NSMenuItem(
            title: engine.config.enabled ? "Status: Active (Click to Pause)" : "Status: Paused (Click to Resume)",
            action: #selector(toggleEnabled),
            keyEquivalent: ""
        )
        toggleItem.target = self
        menu.addItem(toggleItem)

        // Dry-Run toggle
        let dryRunItem = NSMenuItem(
            title: "Dry-Run Test Mode (Never Sleeps)",
            action: #selector(toggleDryRun),
            keyEquivalent: ""
        )
        dryRunItem.target = self
        dryRunItem.state = engine.config.dryRun ? .on : .off
        menu.addItem(dryRunItem)

        menu.addItem(.separator())

        // Live telemetry
        let lightItem = NSMenuItem(
            title: "Ambient Light: \(LidSleepEngine.formatLux(engine.lastRawLight))",
            action: nil,
            keyEquivalent: ""
        )
        lightItem.isEnabled = false
        menu.addItem(lightItem)

        let thresholdItem = NSMenuItem(
            title: "Threshold: \(LidSleepEngine.formatLux(engine.config.darkThreshold))",
            action: nil,
            keyEquivalent: ""
        )
        thresholdItem.isEnabled = false
        menu.addItem(thresholdItem)

        let stateItem = NSMenuItem(
            title: "State: \(lastEventSummary)",
            action: nil,
            keyEquivalent: ""
        )
        stateItem.isEnabled = false
        menu.addItem(stateItem)

        if dryRunTriggerCount > 0 {
            let dryCountItem = NSMenuItem(
                title: "Dry-Run Triggers: \(dryRunTriggerCount)",
                action: nil,
                keyEquivalent: ""
            )
            dryCountItem.isEnabled = false
            menu.addItem(dryCountItem)
        }

        menu.addItem(.separator())

        // Dark room edge-trigger toggle
        let edgeItem = NSMenuItem(
            title: "Dark Room Protection (Sudden Drop Only)",
            action: #selector(toggleEdgeOnly),
            keyEquivalent: ""
        )
        edgeItem.target = self
        edgeItem.state = engine.config.edgeTriggerOnly ? .on : .off
        menu.addItem(edgeItem)

        // Sensitivity submenu
        let sensitivityRoot = NSMenuItem(title: "Sensitivity Threshold", action: nil, keyEquivalent: "")
        let sensitivityMenu = NSMenu()
        let presets: [(String, Int64)] = [
            ("Pitch Black (10,000 — Fewest false triggers)", 10_000),
            ("Normal (50,000 — Recommended)", 50_000),
            ("Sensitive (100,000 — Bright rooms)", 100_000)
        ]
        for (label, value) in presets {
            let item = NSMenuItem(title: label, action: #selector(selectThreshold(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = NSNumber(value: value)
            item.state = (engine.config.darkThreshold == value) ? .on : .off
            sensitivityMenu.addItem(item)
        }
        sensitivityMenu.addItem(.separator())
        let calibrateItem = NSMenuItem(
            title: "Calibrate (+20% above current light)",
            action: #selector(calibrateFromCurrent),
            keyEquivalent: ""
        )
        calibrateItem.target = self
        sensitivityMenu.addItem(calibrateItem)
        sensitivityRoot.submenu = sensitivityMenu
        menu.addItem(sensitivityRoot)

        // Launch at login
        let loginItem = NSMenuItem(
            title: "Launch at Login",
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        loginItem.target = self
        loginItem.state = launchAgent.isInstalled ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let sleepNowItem = NSMenuItem(title: "Sleep Now", action: #selector(sleepNowAction), keyEquivalent: "")
        sleepNowItem.target = self
        menu.addItem(sleepNowItem)

        let quitItem = NSMenuItem(title: "Quit LidGuard", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func updateUI() {
        updateStatusIcon()
        rebuildMenu()
    }

    private func observeWakeEvents() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleSystemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    @objc private func handleSystemDidWake() {
        engine.notifySystemDidWake(now: Date().timeIntervalSince1970)
        lastEventSummary = "Wake cooldown (\(Int(engine.config.wakeCooldownSeconds))s)"
        updateUI()
    }

    private func startPolling() {
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
            self?.tick()
        }
        if let pollTimer {
            RunLoop.main.add(pollTimer, forMode: .common)
        }
    }

    private func tick() {
        let rawLight = sensor.readMaxAmbientBrightness()
        let idle = idleReader.currentIdleSeconds()
        let now = Date().timeIntervalSince1970

        let outcome = engine.evaluate(rawLight: rawLight, idleSeconds: idle, now: now)
        switch outcome {
        case .disabled:
            lastEventSummary = "Paused"
        case .wakeCooldown(let remaining):
            lastEventSummary = String(format: "Wake cooldown (%.0fs)", ceil(remaining))
        case .sensorUnavailable:
            lastEventSummary = "Ambient sensor unavailable"
        case .bright:
            lastEventSummary = "Lid open (monitoring)"
        case .ignoredAlreadyDark:
            lastEventSummary = "Dark room (waiting for light)"
        case .ignoredUserActive:
            lastEventSummary = "Dark, user active (protected)"
        case .darkCounting(_, let hits, let required):
            lastEventSummary = "Dark detected (\(hits)/\(required))"
        case .triggeredDryRun(let raw):
            dryRunTriggerCount += 1
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm:ss"
            let ts = formatter.string(from: Date())
            lastEventSummary = "DRY-RUN sleep at \(ts)"
            NSSound.beep()
            fputs("[LidGuard][DRY-RUN \(ts)] Would trigger sleep now (raw=\(raw))\n", stdout)
            fflush(stdout)
        case .triggeredSleep:
            lastEventSummary = "Sleeping..."
            sleepExecutor.sleepNow()
        }

        updateUI()
    }

    @objc private func toggleEnabled() {
        engine.config.enabled.toggle()
        engine.resetCounters()
        UserDefaults.standard.set(engine.config.enabled, forKey: Keys.enabled)
        updateUI()
    }

    @objc private func toggleDryRun() {
        engine.config.dryRun.toggle()
        engine.resetCounters()
        UserDefaults.standard.set(engine.config.dryRun, forKey: Keys.dryRun)
        updateUI()
    }

    @objc private func toggleEdgeOnly() {
        engine.config.edgeTriggerOnly.toggle()
        UserDefaults.standard.set(engine.config.edgeTriggerOnly, forKey: Keys.edgeOnly)
        updateUI()
    }

    @objc private func selectThreshold(_ sender: NSMenuItem) {
        guard let num = sender.representedObject as? NSNumber else { return }
        engine.config.darkThreshold = num.int64Value
        UserDefaults.standard.set(Int(num.int64Value), forKey: Keys.threshold)
        updateUI()
    }

    @objc private func calibrateFromCurrent() {
        guard let current = sensor.readMaxAmbientBrightness() else { return }
        let calibrated = max(5_000, Int64(Double(current) * 1.2) + 2_000)
        engine.config.darkThreshold = calibrated
        UserDefaults.standard.set(Int(calibrated), forKey: Keys.threshold)
        lastEventSummary = "Calibrated to \(calibrated)"
        updateUI()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if launchAgent.isInstalled {
                try launchAgent.uninstall()
            } else {
                let execPath = Bundle.main.executablePath ?? CommandLine.arguments[0]
                try launchAgent.install(appExecutablePath: execPath)
            }
        } catch {
            lastEventSummary = "Login item error: \(error.localizedDescription)"
        }
        updateUI()
    }

    @objc private func sleepNowAction() {
        if engine.config.dryRun {
            dryRunTriggerCount += 1
            lastEventSummary = "DRY-RUN manual sleep"
            NSSound.beep()
            updateUI()
        } else {
            sleepExecutor.sleepNow()
        }
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

// MARK: - CLI Entry Point

let args = CommandLine.arguments

if args.contains("--help") || args.contains("-h") {
    print("""
    LidGuard — Automatic sleep workaround for MacBooks with a broken Hall (lid) sensor.

    Usage:
      LidGuard             Launch the menu bar application
      LidGuard --dry-run   Launch in isolated Dry-Run Test Mode (never sleeps your Mac)
      LidGuard --probe     Read the live ambient light sensor & idle time once and exit
    """)
    exit(0)
}

if args.contains("--probe") {
    let sensor = IOKitAmbientSensor()
    let idle = CoreGraphicsIdleReader()
    let raw = sensor.readMaxAmbientBrightness()
    print("AmbientBrightness: \(LidSleepEngine.formatLux(raw))")
    print(String(format: "HIDIdleSeconds: %.2fs", idle.currentIdleSeconds()))
    exit(raw != nil ? 0 : 1)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate(startInDryRun: args.contains("--dry-run"))
app.delegate = delegate
app.run()

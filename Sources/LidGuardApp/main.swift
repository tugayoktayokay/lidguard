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

    private var selectedLanguage: AppLanguage = .auto
    private var dryRunTriggerCount = 0
    private var lastEventSummary = ""
    private let startInDryRun: Bool

    private enum Keys {
        static let enabled = "lidguard.enabled"
        static let dryRun = "lidguard.dryRun"
        static let threshold = "lidguard.darkThreshold"
        static let edgeOnly = "lidguard.edgeTriggerOnly"
        static let language = "lidguard.language"
    }

    init(startInDryRun: Bool) {
        self.startInDryRun = startInDryRun
        super.init()
    }

    private func t(_ key: L10nKey) -> String {
        L10n.t(key, lang: selectedLanguage)
    }

    private func tf(_ key: L10nKey, _ args: CVarArg...) -> String {
        let template = L10n.t(key, lang: selectedLanguage)
        return String(format: template, arguments: args)
    }

    private func formattedLight(_ raw: Int64?) -> String {
        guard let raw else { return t(.unavailable) }
        return LidSleepEngine.formatLux(raw)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let defaults = UserDefaults.standard
        if let savedLang = defaults.string(forKey: Keys.language),
           let parsed = AppLanguage(rawValue: savedLang) {
            selectedLanguage = parsed
        } else {
            selectedLanguage = .auto
        }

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
        lastEventSummary = t(.stateReady)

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
            tooltip = t(.tooltipPaused)
        } else if engine.config.dryRun {
            symbolName = "testtube.2"
            tooltip = t(.tooltipDryRun)
        } else {
            symbolName = "moon.zzz.fill"
            tooltip = t(.tooltipActive)
        }

        if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "LidGuard") {
            image.isTemplate = true
            button.image = image
            button.title = ""
        } else {
            button.title = engine.config.enabled ? (engine.config.dryRun ? "TEST" : "LG") : "OFF"
        }
        button.toolTip = "\(tooltip) — \(formattedLight(engine.lastRawLight))"
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        // Toggle active
        let toggleItem = NSMenuItem(
            title: engine.config.enabled ? t(.statusActivePause) : t(.statusPausedResume),
            action: #selector(toggleEnabled),
            keyEquivalent: ""
        )
        toggleItem.target = self
        menu.addItem(toggleItem)

        // Dry-Run toggle
        let dryRunItem = NSMenuItem(
            title: t(.dryRunToggle),
            action: #selector(toggleDryRun),
            keyEquivalent: ""
        )
        dryRunItem.target = self
        dryRunItem.state = engine.config.dryRun ? .on : .off
        menu.addItem(dryRunItem)

        menu.addItem(.separator())

        // Live telemetry
        let lightItem = NSMenuItem(
            title: tf(.ambientLightLabel, formattedLight(engine.lastRawLight)),
            action: nil,
            keyEquivalent: ""
        )
        lightItem.isEnabled = false
        menu.addItem(lightItem)

        let thresholdItem = NSMenuItem(
            title: tf(.thresholdLabel, formattedLight(engine.config.darkThreshold)),
            action: nil,
            keyEquivalent: ""
        )
        thresholdItem.isEnabled = false
        menu.addItem(thresholdItem)

        let stateItem = NSMenuItem(
            title: tf(.stateLabel, lastEventSummary),
            action: nil,
            keyEquivalent: ""
        )
        stateItem.isEnabled = false
        menu.addItem(stateItem)

        if dryRunTriggerCount > 0 {
            let dryCountItem = NSMenuItem(
                title: tf(.dryRunTriggersLabel, dryRunTriggerCount),
                action: nil,
                keyEquivalent: ""
            )
            dryCountItem.isEnabled = false
            menu.addItem(dryCountItem)
        }

        menu.addItem(.separator())

        // Dark room edge-trigger toggle
        let edgeItem = NSMenuItem(
            title: t(.darkRoomProtection),
            action: #selector(toggleEdgeOnly),
            keyEquivalent: ""
        )
        edgeItem.target = self
        edgeItem.state = engine.config.edgeTriggerOnly ? .on : .off
        menu.addItem(edgeItem)

        // Sensitivity submenu
        let sensitivityRoot = NSMenuItem(title: t(.sensitivityMenu), action: nil, keyEquivalent: "")
        let sensitivityMenu = NSMenu()
        let presets: [(L10nKey, Int64)] = [
            (.presetPitchBlack, 10_000),
            (.presetNormal, 50_000),
            (.presetSensitive, 100_000)
        ]
        for (labelKey, value) in presets {
            let item = NSMenuItem(title: t(labelKey), action: #selector(selectThreshold(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = NSNumber(value: value)
            item.state = (engine.config.darkThreshold == value) ? .on : .off
            sensitivityMenu.addItem(item)
        }
        sensitivityMenu.addItem(.separator())
        let calibrateItem = NSMenuItem(
            title: t(.calibrateFromCurrent),
            action: #selector(calibrateFromCurrent),
            keyEquivalent: ""
        )
        calibrateItem.target = self
        sensitivityMenu.addItem(calibrateItem)
        sensitivityRoot.submenu = sensitivityMenu
        menu.addItem(sensitivityRoot)

        // Language submenu
        let langRoot = NSMenuItem(title: t(.languageMenu), action: nil, keyEquivalent: "")
        let langMenu = NSMenu()
        for langOption in AppLanguage.allCases {
            let title = (langOption == .auto) ? t(.languageAuto) : langOption.nativeDisplayName
            let item = NSMenuItem(title: title, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = langOption.rawValue
            item.state = (selectedLanguage == langOption) ? .on : .off
            langMenu.addItem(item)
        }
        langRoot.submenu = langMenu
        menu.addItem(langRoot)

        // Launch at login
        let loginItem = NSMenuItem(
            title: t(.launchAtLogin),
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        loginItem.target = self
        loginItem.state = launchAgent.isInstalled ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let sleepNowItem = NSMenuItem(title: t(.sleepNow), action: #selector(sleepNowAction), keyEquivalent: "")
        sleepNowItem.target = self
        menu.addItem(sleepNowItem)

        let quitItem = NSMenuItem(title: t(.quitApp), action: #selector(quitApp), keyEquivalent: "q")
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
        lastEventSummary = tf(.stateWakeCooldown, Int(engine.config.wakeCooldownSeconds))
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
            lastEventSummary = t(.statePaused)
        case .wakeCooldown(let remaining):
            lastEventSummary = tf(.stateWakeCooldown, Int(ceil(remaining)))
        case .sensorUnavailable:
            lastEventSummary = t(.stateSensorUnavailable)
        case .bright:
            lastEventSummary = t(.stateLidOpen)
        case .ignoredAlreadyDark:
            lastEventSummary = t(.stateDarkRoomWaiting)
        case .ignoredUserActive:
            lastEventSummary = t(.stateDarkUserActive)
        case .darkCounting(_, let hits, let required):
            lastEventSummary = tf(.stateDarkCounting, hits, required)
        case .triggeredDryRun(let raw):
            dryRunTriggerCount += 1
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm:ss"
            let ts = formatter.string(from: Date())
            lastEventSummary = tf(.stateDryRunTriggered, ts)
            NSSound.beep()
            fputs("[LidGuard][DRY-RUN \(ts)] Would trigger sleep now (raw=\(raw))\n", stdout)
            fflush(stdout)
        case .triggeredSleep:
            lastEventSummary = t(.stateSleeping)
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

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let lang = AppLanguage(rawValue: raw) else { return }
        selectedLanguage = lang
        UserDefaults.standard.set(lang.rawValue, forKey: Keys.language)
        lastEventSummary = t(.stateReady)
        updateUI()
    }

    @objc private func calibrateFromCurrent() {
        guard let current = sensor.readMaxAmbientBrightness() else { return }
        let calibrated = max(5_000, Int64(Double(current) * 1.2) + 2_000)
        engine.config.darkThreshold = calibrated
        UserDefaults.standard.set(Int(calibrated), forKey: Keys.threshold)
        lastEventSummary = tf(.stateCalibrated, calibrated)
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
            lastEventSummary = tf(.stateLoginError, error.localizedDescription)
        }
        updateUI()
    }

    @objc private func sleepNowAction() {
        if engine.config.dryRun {
            dryRunTriggerCount += 1
            lastEventSummary = t(.stateDryRunManual)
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

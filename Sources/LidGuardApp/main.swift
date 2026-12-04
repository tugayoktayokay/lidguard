import AppKit
import Foundation
import LidGuardCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let appVersion: String = {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.4.3"
    }()
    private static let githubURL = URL(string: "https://github.com/tugayoktayokay/lidguard")!
    private static let updateCheckIntervalSeconds: TimeInterval = 24 * 60 * 60

    private let sensor = IOKitAmbientSensor()
    private let idleReader = CoreGraphicsIdleReader()
    private let displayDetector = CoreGraphicsDisplayDetector()
    private let sleepExecutor = SystemSleepExecutor()
    private let launchAgent = LaunchAgentManager()
    private let updateChecker = UpdateChecker()

    private var engine: LidSleepEngine!
    private var statusItem: NSStatusItem!
    private var pollTimer: Timer?
    private var updateTimer: Timer?
    private var activityToken: NSObjectProtocol?

    // Persistent menu items so titles & states update LIVE even while the menu is open
    private let menu = NSMenu()
    private let updateAvailableItem = NSMenuItem(title: "", action: #selector(showAvailableUpdate), keyEquivalent: "")
    private let updateSeparator = NSMenuItem.separator()
    private let toggleItem = NSMenuItem(title: "", action: #selector(toggleEnabled), keyEquivalent: "")
    private let lightItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")

    // Submenus
    private let sensitivityRoot = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let calibrateItem = NSMenuItem(title: "", action: #selector(calibrateFromCurrent), keyEquivalent: "")
    private let advancedRoot = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let dryRunItem = NSMenuItem(title: "", action: #selector(toggleDryRun), keyEquivalent: "")
    private let edgeItem = NSMenuItem(title: "", action: #selector(toggleEdgeOnly), keyEquivalent: "")
    private let externalDisplayItem = NSMenuItem(title: "", action: #selector(toggleExternalDisplayProtection), keyEquivalent: "")
    private let autoUpdateItem = NSMenuItem(title: "", action: #selector(toggleAutoCheckUpdates), keyEquivalent: "")
    private let thresholdItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let stateItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let dryCountItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")

    private let langRoot = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
    private let sleepNowItem = NSMenuItem(title: "", action: #selector(sleepNowAction), keyEquivalent: "")
    private let checkUpdatesItem = NSMenuItem(title: "", action: #selector(checkForUpdatesAction), keyEquivalent: "")
    private let aboutItem = NSMenuItem(title: "", action: #selector(showAbout), keyEquivalent: "")
    private let quitItem = NSMenuItem(title: "", action: #selector(quitApp), keyEquivalent: "q")

    private var presetItems: [(key: L10nKey, value: Int64, item: NSMenuItem)] = []
    private var languageItems: [(lang: AppLanguage, item: NSMenuItem)] = []

    private var selectedLanguage: AppLanguage = .auto
    private var dryRunTriggerCount = 0
    private var isPausedByExternalDisplay = false
    private var autoCheckUpdates = true
    private var availableUpdate: ReleaseInfo?
    private var isInstallingUpdate = false
    private var lastEventSummary = ""
    private let startInDryRun: Bool

    private enum Keys {
        static let enabled = "lidguard.enabled"
        static let dryRun = "lidguard.dryRun"
        static let threshold = "lidguard.darkThreshold"
        static let edgeOnly = "lidguard.edgeTriggerOnly"
        static let pauseOnExternalDisplay = "lidguard.pauseOnExternalDisplay"
        static let autoCheckUpdates = "lidguard.autoCheckUpdates"
        static let lastPromptedVersion = "lidguard.lastPromptedVersion"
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
        let execPath = Bundle.main.executablePath ?? CommandLine.arguments[0]
        launchAgent.syncPathIfInstalled(appExecutablePath: execPath)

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
        let pauseOnExternal = defaults.object(forKey: Keys.pauseOnExternalDisplay) as? Bool ?? true
        autoCheckUpdates = defaults.object(forKey: Keys.autoCheckUpdates) as? Bool ?? true

        let config = LidGuardConfig(
            enabled: enabled,
            dryRun: startInDryRun || savedDryRun,
            darkThreshold: threshold,
            requiredDarkHits: 3,
            minIdleSeconds: 2.5,
            wakeCooldownSeconds: 10.0,
            edgeTriggerOnly: edgeOnly,
            pauseOnExternalDisplay: pauseOnExternal
        )
        engine = LidSleepEngine(config: config)
        lastEventSummary = t(.stateReady)

        setupStatusItem()
        observeWakeEvents()
        // Prevent macOS App Nap from throttling or suspending the polling timer after sleep/wake
        // while still allowing normal idle system sleep.
        activityToken = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep],
            reason: "Monitor ambient light sensor for lid-close sleep"
        )
        tick()
        startPolling()
        startUpdateScheduler()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        buildMenuOnce()
        statusItem.menu = menu
        updateUI()
    }

    private func buildMenuOnce() {
        menu.autoenablesItems = false

        // Update banner (hidden unless a newer GitHub release is detected)
        updateAvailableItem.target = self
        updateAvailableItem.isHidden = true
        updateSeparator.isHidden = true
        menu.addItem(updateAvailableItem)
        menu.addItem(updateSeparator)

        // Top-level: clean and focused
        toggleItem.target = self
        menu.addItem(toggleItem)

        lightItem.isEnabled = false
        menu.addItem(lightItem)

        menu.addItem(.separator())

        // Sensitivity submenu
        let sensitivityMenu = NSMenu()
        let presets: [(L10nKey, Int64)] = [
            (.presetPitchBlack, 10_000),
            (.presetNormal, 50_000),
            (.presetSensitive, 100_000)
        ]
        for (labelKey, value) in presets {
            let item = NSMenuItem(title: "", action: #selector(selectThreshold(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = NSNumber(value: value)
            sensitivityMenu.addItem(item)
            presetItems.append((labelKey, value, item))
        }
        sensitivityMenu.addItem(.separator())
        calibrateItem.target = self
        sensitivityMenu.addItem(calibrateItem)
        sensitivityRoot.submenu = sensitivityMenu
        menu.addItem(sensitivityRoot)

        // Advanced & Diagnostics submenu (keeps main menu clean)
        let advancedMenu = NSMenu()
        advancedMenu.autoenablesItems = false

        dryRunItem.target = self
        advancedMenu.addItem(dryRunItem)

        edgeItem.target = self
        advancedMenu.addItem(edgeItem)

        externalDisplayItem.target = self
        advancedMenu.addItem(externalDisplayItem)

        autoUpdateItem.target = self
        advancedMenu.addItem(autoUpdateItem)

        advancedMenu.addItem(.separator())

        thresholdItem.isEnabled = false
        advancedMenu.addItem(thresholdItem)

        stateItem.isEnabled = false
        advancedMenu.addItem(stateItem)

        dryCountItem.isEnabled = false
        dryCountItem.isHidden = true
        advancedMenu.addItem(dryCountItem)

        advancedRoot.submenu = advancedMenu
        menu.addItem(advancedRoot)

        // Language submenu
        let langMenu = NSMenu()
        for langOption in AppLanguage.allCases {
            let item = NSMenuItem(title: "", action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = langOption.rawValue
            langMenu.addItem(item)
            languageItems.append((langOption, item))
        }
        langRoot.submenu = langMenu
        menu.addItem(langRoot)

        // Launch at login
        loginItem.target = self
        menu.addItem(loginItem)

        menu.addItem(.separator())

        sleepNowItem.target = self
        menu.addItem(sleepNowItem)

        checkUpdatesItem.target = self
        menu.addItem(checkUpdatesItem)

        aboutItem.target = self
        menu.addItem(aboutItem)

        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        let symbolName: String
        let tooltip: String
        if !engine.config.enabled {
            symbolName = "pause.circle"
            tooltip = t(.tooltipPaused)
        } else if isPausedByExternalDisplay {
            symbolName = "display"
            tooltip = t(.tooltipExternalDisplay)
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

    /// Updates menu item titles & states in place so values refresh LIVE while menu is open.
    private func updateUI() {
        updateStatusIcon()

        if let release = availableUpdate {
            updateAvailableItem.isHidden = false
            updateSeparator.isHidden = false
            updateAvailableItem.title = isInstallingUpdate
                ? t(.updateInstalling)
                : tf(.updateAvailableMenu, release.version)
            updateAvailableItem.isEnabled = !isInstallingUpdate
        } else {
            updateAvailableItem.isHidden = true
            updateSeparator.isHidden = true
        }

        toggleItem.title = engine.config.enabled ? t(.statusActivePause) : t(.statusPausedResume)
        lightItem.title = tf(.ambientLightLabel, formattedLight(engine.lastRawLight))

        sensitivityRoot.title = t(.sensitivityMenu)
        for entry in presetItems {
            entry.item.title = t(entry.key)
            entry.item.state = (engine.config.darkThreshold == entry.value) ? .on : .off
        }
        calibrateItem.title = t(.calibrateFromCurrent)

        advancedRoot.title = t(.advancedMenu)
        dryRunItem.title = t(.dryRunToggle)
        dryRunItem.state = engine.config.dryRun ? .on : .off
        edgeItem.title = t(.darkRoomProtection)
        edgeItem.state = engine.config.edgeTriggerOnly ? .on : .off
        externalDisplayItem.title = t(.externalDisplayProtection)
        externalDisplayItem.state = engine.config.pauseOnExternalDisplay ? .on : .off
        autoUpdateItem.title = t(.autoCheckUpdates)
        autoUpdateItem.state = autoCheckUpdates ? .on : .off
        thresholdItem.title = tf(.thresholdLabel, formattedLight(engine.config.darkThreshold))
        stateItem.title = tf(.stateLabel, lastEventSummary)
        dryCountItem.isHidden = (dryRunTriggerCount == 0)
        if dryRunTriggerCount > 0 {
            dryCountItem.title = tf(.dryRunTriggersLabel, dryRunTriggerCount)
        }

        langRoot.title = t(.languageMenu)
        for entry in languageItems {
            entry.item.title = (entry.lang == .auto) ? t(.languageAuto) : entry.lang.nativeDisplayName
            entry.item.state = (selectedLanguage == entry.lang) ? .on : .off
        }

        loginItem.title = t(.launchAtLogin)
        loginItem.state = launchAgent.isInstalled ? .on : .off

        sleepNowItem.title = t(.sleepNow)
        checkUpdatesItem.title = isInstallingUpdate ? t(.updateInstalling) : t(.checkForUpdates)
        checkUpdatesItem.isEnabled = !isInstallingUpdate
        aboutItem.title = t(.aboutMenu)
        quitItem.title = t(.quitApp)
    }

    private func observeWakeEvents() {
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(
            self,
            selector: #selector(handleSystemWillSleep),
            name: NSWorkspace.willSleepNotification,
            object: nil
        )
        nc.addObserver(
            self,
            selector: #selector(handleSystemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        nc.addObserver(
            self,
            selector: #selector(handleScreensDidWake),
            name: NSWorkspace.screensDidWakeNotification,
            object: nil
        )
    }

    @objc private func handleSystemWillSleep() {
        DispatchQueue.main.async { [weak self] in
            self?.engine.notifySystemWillSleep()
        }
    }

    @objc private func handleSystemDidWake() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.engine.notifySystemDidWake(now: Date().timeIntervalSince1970)
            self.lastEventSummary = self.tf(.stateWakeCooldown, Int(self.engine.config.wakeCooldownSeconds))
            self.restartPolling()
            self.tick()
        }
    }

    @objc private func handleScreensDidWake() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.engine.resetCounters()
            self.restartPolling()
            self.tick()
        }
    }

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer(timeInterval: 0.6, repeats: true) { [weak self] _ in
            self?.tick()
        }
        if let pollTimer {
            RunLoop.main.add(pollTimer, forMode: .common)
        }
    }

    private func restartPolling() {
        startPolling()
    }

    private func startUpdateScheduler() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            guard let self, self.autoCheckUpdates else { return }
            self.performUpdateCheck(userInitiated: false)
        }

        updateTimer = Timer(timeInterval: Self.updateCheckIntervalSeconds, repeats: true) { [weak self] _ in
            guard let self, self.autoCheckUpdates else { return }
            self.performUpdateCheck(userInitiated: false)
        }
        if let updateTimer {
            RunLoop.main.add(updateTimer, forMode: .common)
        }
    }

    private func performUpdateCheck(userInitiated: Bool) {
        updateChecker.checkForUpdates(currentVersion: Self.appVersion) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .updateAvailable(let release):
                    self.availableUpdate = release
                    self.updateUI()
                    let lastPrompted = UserDefaults.standard.string(forKey: Keys.lastPromptedVersion)
                    if userInitiated || lastPrompted != release.version {
                        UserDefaults.standard.set(release.version, forKey: Keys.lastPromptedVersion)
                        self.promptUpdate(release)
                    }
                case .upToDate(let current):
                    self.availableUpdate = nil
                    self.updateUI()
                    if userInitiated {
                        self.showAlert(
                            title: self.t(.updateUpToDateTitle),
                            body: self.tf(.updateUpToDateBody, current)
                        )
                    }
                case .failed(let message):
                    if userInitiated {
                        self.showAlert(
                            title: self.t(.updateFailedTitle),
                            body: message
                        )
                    }
                }
            }
        }
    }

    private func promptUpdate(_ release: ReleaseInfo) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = tf(.updateAvailableTitle, release.version)

        var body = tf(.updateAvailableBody, Self.appVersion, release.version)
        let notes = release.releaseNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            let preview = notes.count > 500 ? String(notes.prefix(500)) + "…" : notes
            body += "\n\n" + preview
        }
        alert.informativeText = body

        if let icon = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: "Update") {
            alert.icon = icon
        }

        let canSelfUpdate = release.zipDownloadURL != nil && Bundle.main.bundleURL.pathExtension == "app"
        if canSelfUpdate {
            alert.addButton(withTitle: t(.updateInstallButton))
            alert.addButton(withTitle: t(.updateOpenReleaseButton))
            alert.addButton(withTitle: t(.updateLaterButton))
        } else {
            alert.addButton(withTitle: t(.updateOpenReleaseButton))
            alert.addButton(withTitle: t(.updateLaterButton))
        }

        let response = alert.runModal()
        if canSelfUpdate {
            if response == .alertFirstButtonReturn {
                installUpdate(release)
            } else if response == .alertSecondButtonReturn {
                NSWorkspace.shared.open(release.htmlURL)
            }
        } else if response == .alertFirstButtonReturn {
            NSWorkspace.shared.open(release.htmlURL)
        }
    }

    private func installUpdate(_ release: ReleaseInfo) {
        isInstallingUpdate = true
        updateUI()

        updateChecker.downloadAndInstall(
            release: release,
            currentAppURL: Bundle.main.bundleURL
        ) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success:
                    NSApplication.shared.terminate(nil)
                case .failure(let error):
                    self.isInstallingUpdate = false
                    self.updateUI()
                    NSApp.activate(ignoringOtherApps: true)
                    let alert = NSAlert()
                    alert.alertStyle = .warning
                    alert.messageText = self.t(.updateFailedTitle)
                    alert.informativeText = error.localizedDescription
                    alert.addButton(withTitle: self.t(.updateOpenReleaseButton))
                    alert.addButton(withTitle: self.t(.aboutClose))
                    if alert.runModal() == .alertFirstButtonReturn {
                        NSWorkspace.shared.open(release.htmlURL)
                    }
                }
            }
        }
    }

    private func showAlert(title: String, body: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = title
        alert.informativeText = body
        alert.addButton(withTitle: t(.aboutClose))
        alert.runModal()
    }

    private func tick() {
        let rawLight = sensor.readMaxAmbientBrightness()
        let idle = idleReader.currentIdleSeconds()
        let externalConnected = displayDetector.hasExternalDisplayConnected()
        let now = Date().timeIntervalSince1970

        let outcome = engine.evaluate(
            rawLight: rawLight,
            idleSeconds: idle,
            now: now,
            externalDisplayConnected: externalConnected
        )
        isPausedByExternalDisplay = (outcome == .pausedExternalDisplay)

        switch outcome {
        case .disabled:
            lastEventSummary = t(.statePaused)
        case .pausedExternalDisplay:
            lastEventSummary = t(.stateExternalDisplayPaused)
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
        engine.resetCounters()
        UserDefaults.standard.set(engine.config.edgeTriggerOnly, forKey: Keys.edgeOnly)
        tick()
    }

    @objc private func toggleExternalDisplayProtection() {
        engine.config.pauseOnExternalDisplay.toggle()
        engine.resetCounters()
        UserDefaults.standard.set(engine.config.pauseOnExternalDisplay, forKey: Keys.pauseOnExternalDisplay)
        tick()
    }

    @objc private func toggleAutoCheckUpdates() {
        autoCheckUpdates.toggle()
        UserDefaults.standard.set(autoCheckUpdates, forKey: Keys.autoCheckUpdates)
        updateUI()
    }

    @objc private func showAvailableUpdate() {
        guard let release = availableUpdate else { return }
        promptUpdate(release)
    }

    @objc private func checkForUpdatesAction() {
        performUpdateCheck(userInitiated: true)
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

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = tf(.aboutTitle, Self.appVersion)
        alert.informativeText = t(.aboutBody)
        if let icon = NSImage(systemSymbolName: "moon.zzz.fill", accessibilityDescription: "LidGuard") {
            alert.icon = icon
        }
        alert.addButton(withTitle: t(.aboutClose))
        alert.addButton(withTitle: t(.aboutOpenGitHub))

        let response = alert.runModal()
        if response == .alertSecondButtonReturn {
            NSWorkspace.shared.open(Self.githubURL)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pollTimer?.invalidate()
        updateTimer?.invalidate()
        if let token = activityToken {
            ProcessInfo.processInfo.endActivity(token)
            activityToken = nil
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
    let display = CoreGraphicsDisplayDetector()
    let raw = sensor.readMaxAmbientBrightness()
    print("AmbientBrightness: \(LidSleepEngine.formatLux(raw))")
    print(String(format: "HIDIdleSeconds: %.2fs", idle.currentIdleSeconds()))
    print("ExternalDisplayConnected: \(display.hasExternalDisplayConnected())")
    exit(raw != nil ? 0 : 1)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate(startInDryRun: args.contains("--dry-run"))
app.delegate = delegate
app.run()

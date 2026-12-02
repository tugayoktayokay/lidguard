import Foundation

public enum AppLanguage: String, CaseIterable, Equatable {
    case auto = "auto"
    case en = "en"
    case tr = "tr"
    case de = "de"
    case es = "es"
    case fr = "fr"

    public static var concreteLanguages: [AppLanguage] {
        [.en, .tr, .de, .es, .fr]
    }

    public var nativeDisplayName: String {
        switch self {
        case .auto: return "Auto (System)"
        case .en: return "English"
        case .tr: return "Türkçe"
        case .de: return "Deutsch"
        case .es: return "Español"
        case .fr: return "Français"
        }
    }

    public static func resolve(
        _ selected: AppLanguage,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> AppLanguage {
        if selected != .auto {
            return selected
        }
        for code in preferredLanguages {
            let prefix = code.prefix(2).lowercased()
            if let match = concreteLanguages.first(where: { $0.rawValue == prefix }) {
                return match
            }
        }
        return .en
    }
}

public enum L10nKey: CaseIterable {
    case tooltipActive
    case tooltipPaused
    case tooltipDryRun
    case tooltipExternalDisplay
    case statusActivePause
    case statusPausedResume
    case dryRunToggle
    case ambientLightLabel
    case thresholdLabel
    case stateLabel
    case dryRunTriggersLabel
    case darkRoomProtection
    case externalDisplayProtection
    case sensitivityMenu
    case advancedMenu
    case presetPitchBlack
    case presetNormal
    case presetSensitive
    case calibrateFromCurrent
    case languageMenu
    case languageAuto
    case launchAtLogin
    case sleepNow
    case aboutMenu
    case aboutTitle
    case aboutBody
    case aboutOpenGitHub
    case aboutClose
    case quitApp
    case stateReady
    case statePaused
    case stateExternalDisplayPaused
    case stateWakeCooldown
    case stateSensorUnavailable
    case stateLidOpen
    case stateDarkRoomWaiting
    case stateDarkUserActive
    case stateDarkCounting
    case stateDryRunTriggered
    case stateDryRunManual
    case stateSleeping
    case stateCalibrated
    case stateLoginError
    case unavailable
    case updateAvailableMenu
    case checkForUpdates
    case autoCheckUpdates
    case updateAvailableTitle
    case updateAvailableBody
    case updateInstallButton
    case updateOpenReleaseButton
    case updateLaterButton
    case updateUpToDateTitle
    case updateUpToDateBody
    case updateFailedTitle
    case updateInstalling
}

public enum L10n {
    public static func t(_ key: L10nKey, lang: AppLanguage) -> String {
        let resolved = AppLanguage.resolve(lang)
        switch resolved {
        case .tr: return tr[key] ?? en[key]!
        case .de: return de[key] ?? en[key]!
        case .es: return es[key] ?? en[key]!
        case .fr: return fr[key] ?? en[key]!
        case .en, .auto: return en[key]!
        }
    }

    public static func format(_ key: L10nKey, lang: AppLanguage, _ args: CVarArg...) -> String {
        let template = t(key, lang: lang)
        return String(format: template, arguments: args)
    }

    private static let en: [L10nKey: String] = [
        .tooltipActive: "LidGuard: Active",
        .tooltipPaused: "LidGuard: Paused",
        .tooltipDryRun: "LidGuard: Dry-Run Test Mode (Will NOT sleep)",
        .tooltipExternalDisplay: "LidGuard: External Display Connected (Paused)",
        .statusActivePause: "Status: Active (Click to Pause)",
        .statusPausedResume: "Status: Paused (Click to Resume)",
        .dryRunToggle: "Dry-Run Test Mode (Never Sleeps)",
        .ambientLightLabel: "Ambient Light: %@",
        .thresholdLabel: "Threshold: %@",
        .stateLabel: "State: %@",
        .dryRunTriggersLabel: "Dry-Run Triggers: %d",
        .darkRoomProtection: "Dark Room Protection (Sudden Drop Only)",
        .externalDisplayProtection: "Pause When External Display Connected",
        .sensitivityMenu: "Sensitivity",
        .advancedMenu: "Advanced & Diagnostics",
        .presetPitchBlack: "Pitch Black (10,000 — Fewest false triggers)",
        .presetNormal: "Normal (50,000 — Recommended)",
        .presetSensitive: "Sensitive (100,000 — Bright rooms)",
        .calibrateFromCurrent: "Calibrate (+20% above current light)",
        .languageMenu: "Language",
        .languageAuto: "Auto (System)",
        .launchAtLogin: "Launch at Login",
        .sleepNow: "Sleep Now",
        .aboutMenu: "About LidGuard",
        .aboutTitle: "LidGuard v%@",
        .aboutBody: "Automatic sleep workaround for Apple Silicon MacBooks with a broken Hall (lid) sensor.\n\nCreated by Tugay Oktay Okay\nLicense: MIT (Open Source)\ngithub.com/tugayoktayokay/lidguard",
        .aboutOpenGitHub: "Open GitHub",
        .aboutClose: "OK",
        .quitApp: "Quit LidGuard",
        .stateReady: "Ready",
        .statePaused: "Paused",
        .stateExternalDisplayPaused: "External display connected (paused)",
        .stateWakeCooldown: "Wake cooldown (%ds)",
        .stateSensorUnavailable: "Ambient sensor unavailable",
        .stateLidOpen: "Lid open (monitoring)",
        .stateDarkRoomWaiting: "Dark room (waiting for light)",
        .stateDarkUserActive: "Dark, user active (protected)",
        .stateDarkCounting: "Dark detected (%d/%d)",
        .stateDryRunTriggered: "DRY-RUN sleep at %@",
        .stateDryRunManual: "DRY-RUN manual sleep",
        .stateSleeping: "Sleeping...",
        .stateCalibrated: "Calibrated to %lld",
        .stateLoginError: "Login item error: %@",
        .unavailable: "Unavailable",
        .updateAvailableMenu: "Update Available: v%@...",
        .checkForUpdates: "Check for Updates...",
        .autoCheckUpdates: "Check for Updates Automatically",
        .updateAvailableTitle: "Update Available: LidGuard v%@",
        .updateAvailableBody: "You are currently using v%@. Version v%@ is available.",
        .updateInstallButton: "Install & Restart",
        .updateOpenReleaseButton: "Open Release Page",
        .updateLaterButton: "Later",
        .updateUpToDateTitle: "LidGuard is Up to Date",
        .updateUpToDateBody: "You already have the latest version (v%@).",
        .updateFailedTitle: "Update Check Failed",
        .updateInstalling: "Downloading update..."
    ]

    private static let tr: [L10nKey: String] = [
        .tooltipActive: "LidGuard: Aktif",
        .tooltipPaused: "LidGuard: Duraklatıldı",
        .tooltipDryRun: "LidGuard: Test Modu (Uyutmaz)",
        .tooltipExternalDisplay: "LidGuard: Harici Ekran Bağlı (Duraklatıldı)",
        .statusActivePause: "Durum: Aktif (Duraklat)",
        .statusPausedResume: "Durum: Duraklatıldı (Başlat)",
        .dryRunToggle: "Test Modu — Dry-Run (Asla Uyutmaz)",
        .ambientLightLabel: "Ortam Işığı: %@",
        .thresholdLabel: "Eşik Değeri: %@",
        .stateLabel: "Durum: %@",
        .dryRunTriggersLabel: "Test Tetikleme Sayısı: %d",
        .darkRoomProtection: "Karanlık Oda Koruması (Sadece Ani Düşüş)",
        .externalDisplayProtection: "Harici Ekran Bağlıyken Duraklat (Clamshell)",
        .sensitivityMenu: "Hassasiyet",
        .advancedMenu: "Gelişmiş & Tanılama",
        .presetPitchBlack: "Zifiri Karanlık (10.000 — En az yanlış tetikleme)",
        .presetNormal: "Normal (50.000 — Önerilen)",
        .presetSensitive: "Hassas (100.000 — Aydınlık ortamlar)",
        .calibrateFromCurrent: "Kalibre Et (mevcut ışığın +%20 üstü)",
        .languageMenu: "Dil / Language",
        .languageAuto: "Otomatik (Sistem)",
        .launchAtLogin: "Oturum Açılışında Başlat",
        .sleepNow: "Şimdi Uyut",
        .aboutMenu: "LidGuard Hakkında",
        .aboutTitle: "LidGuard v%@",
        .aboutBody: "Kapak (Hall) sensörü arızalı Apple Silicon MacBook'lar için ortam ışığı tabanlı otomatik uyku uygulaması.\n\nGeliştirici: Tugay Oktay Okay\nLisans: MIT (Açık Kaynak)\ngithub.com/tugayoktayokay/lidguard",
        .aboutOpenGitHub: "GitHub'da Aç",
        .aboutClose: "Tamam",
        .quitApp: "LidGuard'dan Çık",
        .stateReady: "Hazır",
        .statePaused: "Duraklatıldı",
        .stateExternalDisplayPaused: "Harici ekran bağlı (duraklatıldı)",
        .stateWakeCooldown: "Uyanma beklemesi (%d sn)",
        .stateSensorUnavailable: "Işık sensörü okunamıyor",
        .stateLidOpen: "Kapak açık (izleniyor)",
        .stateDarkRoomWaiting: "Karanlık oda (ışık bekleniyor)",
        .stateDarkUserActive: "Karanlık, kullanıcı aktif (korumalı)",
        .stateDarkCounting: "Karanlık algılandı (%d/%d)",
        .stateDryRunTriggered: "TEST uyku tetiklendi (%@)",
        .stateDryRunManual: "TEST manuel uyku",
        .stateSleeping: "Uyutuluyor...",
        .stateCalibrated: "Kalibre edildi: %lld",
        .stateLoginError: "Başlangıç hatası: %@",
        .unavailable: "Okunamıyor",
        .updateAvailableMenu: "Yeni Sürüm Mevcut: v%@...",
        .checkForUpdates: "Güncellemeleri Denetle...",
        .autoCheckUpdates: "Güncellemeleri Otomatik Denetle",
        .updateAvailableTitle: "Yeni Sürüm Mevcut: LidGuard v%@",
        .updateAvailableBody: "Mevcut sürüm: v%@. Yeni sürüm (v%@) yayınlandı.",
        .updateInstallButton: "Yükle ve Yeniden Başlat",
        .updateOpenReleaseButton: "Sürüm Sayfasını Aç",
        .updateLaterButton: "Sonra",
        .updateUpToDateTitle: "LidGuard Güncel",
        .updateUpToDateBody: "Zaten en güncel sürümü kullanıyorsunuz (v%@).",
        .updateFailedTitle: "Güncelleme Denetimi Başarısız",
        .updateInstalling: "Güncelleme indiriliyor..."
    ]

    private static let de: [L10nKey: String] = [
        .tooltipActive: "LidGuard: Aktiv",
        .tooltipPaused: "LidGuard: Pausiert",
        .tooltipDryRun: "LidGuard: Testmodus (Kein Ruhezustand)",
        .tooltipExternalDisplay: "LidGuard: Externes Display verbunden (Pausiert)",
        .statusActivePause: "Status: Aktiv (Pausieren)",
        .statusPausedResume: "Status: Pausiert (Fortsetzen)",
        .dryRunToggle: "Testmodus — Dry-Run (Kein Ruhezustand)",
        .ambientLightLabel: "Umgebungslicht: %@",
        .thresholdLabel: "Schwellenwert: %@",
        .stateLabel: "Zustand: %@",
        .dryRunTriggersLabel: "Test-Auslösungen: %d",
        .darkRoomProtection: "Dunkelraum-Schutz (Nur plötzlicher Abfall)",
        .externalDisplayProtection: "Bei externem Display pausieren (Clamshell)",
        .sensitivityMenu: "Empfindlichkeit",
        .advancedMenu: "Erweitert & Diagnose",
        .presetPitchBlack: "Stockdunkel (10.000 — Wenigste Fehlauslösungen)",
        .presetNormal: "Normal (50.000 — Empfohlen)",
        .presetSensitive: "Empfindlich (100.000 — Helle Räume)",
        .calibrateFromCurrent: "Kalibrieren (+20% über aktuellem Licht)",
        .languageMenu: "Sprache / Language",
        .languageAuto: "Automatisch (System)",
        .launchAtLogin: "Bei Anmeldung starten",
        .sleepNow: "Jetzt Ruhezustand",
        .aboutMenu: "Über LidGuard",
        .aboutTitle: "LidGuard v%@",
        .aboutBody: "Automatischer Ruhezustand für Apple-Silicon-MacBooks mit defektem Hall-Sensor.\n\nEntwickelt von Tugay Oktay Okay\nLizenz: MIT (Open Source)\ngithub.com/tugayoktayokay/lidguard",
        .aboutOpenGitHub: "GitHub öffnen",
        .aboutClose: "OK",
        .quitApp: "LidGuard beenden",
        .stateReady: "Bereit",
        .statePaused: "Pausiert",
        .stateExternalDisplayPaused: "Externes Display verbunden (pausiert)",
        .stateWakeCooldown: "Aufwach-Pause (%ds)",
        .stateSensorUnavailable: "Lichtsensor nicht verfügbar",
        .stateLidOpen: "Deckel offen (überwacht)",
        .stateDarkRoomWaiting: "Dunkler Raum (warte auf Licht)",
        .stateDarkUserActive: "Dunkel, Benutzer aktiv (geschützt)",
        .stateDarkCounting: "Dunkelheit erkannt (%d/%d)",
        .stateDryRunTriggered: "TEST-Ruhezustand um %@",
        .stateDryRunManual: "TEST manueller Ruhezustand",
        .stateSleeping: "Ruhezustand...",
        .stateCalibrated: "Kalibriert auf %lld",
        .stateLoginError: "Autostart-Fehler: %@",
        .unavailable: "Nicht verfügbar",
        .updateAvailableMenu: "Update verfügbar: v%@...",
        .checkForUpdates: "Nach Updates suchen...",
        .autoCheckUpdates: "Automatisch nach Updates suchen",
        .updateAvailableTitle: "Update verfügbar: LidGuard v%@",
        .updateAvailableBody: "Aktuelle Version: v%@. Version v%@ ist verfügbar.",
        .updateInstallButton: "Installieren & Neu starten",
        .updateOpenReleaseButton: "Release-Seite öffnen",
        .updateLaterButton: "Später",
        .updateUpToDateTitle: "LidGuard ist aktuell",
        .updateUpToDateBody: "Sie nutzen bereits die neueste Version (v%@).",
        .updateFailedTitle: "Update-Prüfung fehlgeschlagen",
        .updateInstalling: "Update wird heruntergeladen..."
    ]

    private static let es: [L10nKey: String] = [
        .tooltipActive: "LidGuard: Activo",
        .tooltipPaused: "LidGuard: En pausa",
        .tooltipDryRun: "LidGuard: Modo Prueba (No suspenderá)",
        .tooltipExternalDisplay: "LidGuard: Pantalla externa conectada (En pausa)",
        .statusActivePause: "Estado: Activo (Pausar)",
        .statusPausedResume: "Estado: En pausa (Reanudar)",
        .dryRunToggle: "Modo Prueba — Dry-Run (Nunca suspende)",
        .ambientLightLabel: "Luz ambiental: %@",
        .thresholdLabel: "Umbral: %@",
        .stateLabel: "Estado: %@",
        .dryRunTriggersLabel: "Disparos de prueba: %d",
        .darkRoomProtection: "Protección cuarto oscuro (Solo caída brusca)",
        .externalDisplayProtection: "Pausar con pantalla externa (Clamshell)",
        .sensitivityMenu: "Sensibilidad",
        .advancedMenu: "Avanzado y diagnóstico",
        .presetPitchBlack: "Oscuridad total (10.000 — Menos falsos positivos)",
        .presetNormal: "Normal (50.000 — Recomendado)",
        .presetSensitive: "Sensible (100.000 — Ambientes luminosos)",
        .calibrateFromCurrent: "Calibrar (+20% sobre luz actual)",
        .languageMenu: "Idioma / Language",
        .languageAuto: "Automático (Sistema)",
        .launchAtLogin: "Iniciar al iniciar sesión",
        .sleepNow: "Suspender ahora",
        .aboutMenu: "Acerca de LidGuard",
        .aboutTitle: "LidGuard v%@",
        .aboutBody: "Suspensión automática para MacBooks Apple Silicon con sensor Hall averiado.\n\nCreado por Tugay Oktay Okay\nLicencia: MIT (Código abierto)\ngithub.com/tugayoktayokay/lidguard",
        .aboutOpenGitHub: "Abrir en GitHub",
        .aboutClose: "Aceptar",
        .quitApp: "Salir de LidGuard",
        .stateReady: "Listo",
        .statePaused: "En pausa",
        .stateExternalDisplayPaused: "Pantalla externa conectada (en pausa)",
        .stateWakeCooldown: "Espera tras despertar (%ds)",
        .stateSensorUnavailable: "Sensor de luz no disponible",
        .stateLidOpen: "Tapa abierta (monitoreando)",
        .stateDarkRoomWaiting: "Cuarto oscuro (esperando luz)",
        .stateDarkUserActive: "Oscuro, usuario activo (protegido)",
        .stateDarkCounting: "Oscuridad detectada (%d/%d)",
        .stateDryRunTriggered: "PRUEBA suspensión a las %@",
        .stateDryRunManual: "PRUEBA suspensión manual",
        .stateSleeping: "Suspendiendo...",
        .stateCalibrated: "Calibrado a %lld",
        .stateLoginError: "Error de inicio automático: %@",
        .unavailable: "No disponible",
        .updateAvailableMenu: "Actualización disponible: v%@...",
        .checkForUpdates: "Buscar actualizaciones...",
        .autoCheckUpdates: "Buscar actualizaciones automáticamente",
        .updateAvailableTitle: "Actualización disponible: LidGuard v%@",
        .updateAvailableBody: "Versión actual: v%@. La versión v%@ está disponible.",
        .updateInstallButton: "Instalar y reiniciar",
        .updateOpenReleaseButton: "Abrir página de descarga",
        .updateLaterButton: "Más tarde",
        .updateUpToDateTitle: "LidGuard está actualizado",
        .updateUpToDateBody: "Ya tienes la última versión (v%@).",
        .updateFailedTitle: "Error al buscar actualizaciones",
        .updateInstalling: "Descargando actualización..."
    ]

    private static let fr: [L10nKey: String] = [
        .tooltipActive: "LidGuard : Actif",
        .tooltipPaused: "LidGuard : En pause",
        .tooltipDryRun: "LidGuard : Mode Test (Pas de veille)",
        .tooltipExternalDisplay: "LidGuard : Écran externe connecté (En pause)",
        .statusActivePause: "Statut : Actif (Mettre en pause)",
        .statusPausedResume: "Statut : En pause (Reprendre)",
        .dryRunToggle: "Mode Test — Dry-Run (Jamais de veille)",
        .ambientLightLabel: "Lumière ambiante : %@",
        .thresholdLabel: "Seuil : %@",
        .stateLabel: "État : %@",
        .dryRunTriggersLabel: "Déclenchements test : %d",
        .darkRoomProtection: "Protection pièce sombre (Chute brusque uniquement)",
        .externalDisplayProtection: "Mettre en pause avec écran externe (Clamshell)",
        .sensitivityMenu: "Sensibilité",
        .advancedMenu: "Avancé et diagnostic",
        .presetPitchBlack: "Noir total (10 000 — Moins de faux positifs)",
        .presetNormal: "Normal (50 000 — Recommandé)",
        .presetSensitive: "Sensible (100 000 — Pièces lumineuses)",
        .calibrateFromCurrent: "Calibrer (+20% au-dessus de la lumière actuelle)",
        .languageMenu: "Langue / Language",
        .languageAuto: "Automatique (Système)",
        .launchAtLogin: "Lancer à l'ouverture de session",
        .sleepNow: "Mettre en veille maintenant",
        .aboutMenu: "À propos de LidGuard",
        .aboutTitle: "LidGuard v%@",
        .aboutBody: "Mise en veille automatique pour MacBook Apple Silicon avec capteur Hall défectueux.\n\nCréé par Tugay Oktay Okay\nLicence : MIT (Open Source)\ngithub.com/tugayoktayokay/lidguard",
        .aboutOpenGitHub: "Ouvrir sur GitHub",
        .aboutClose: "OK",
        .quitApp: "Quitter LidGuard",
        .stateReady: "Prêt",
        .statePaused: "En pause",
        .stateExternalDisplayPaused: "Écran externe connecté (en pause)",
        .stateWakeCooldown: "Délai après réveil (%ds)",
        .stateSensorUnavailable: "Capteur de lumière indisponible",
        .stateLidOpen: "Capot ouvert (surveillance)",
        .stateDarkRoomWaiting: "Pièce sombre (attente de lumière)",
        .stateDarkUserActive: "Sombre, utilisateur actif (protégé)",
        .stateDarkCounting: "Obscurité détectée (%d/%d)",
        .stateDryRunTriggered: "TEST veille à %@",
        .stateDryRunManual: "TEST veille manuelle",
        .stateSleeping: "Mise en veille...",
        .stateCalibrated: "Calibré à %lld",
        .stateLoginError: "Erreur de démarrage : %@",
        .unavailable: "Indisponible",
        .updateAvailableMenu: "Mise à jour disponible : v%@...",
        .checkForUpdates: "Vérifier les mises à jour...",
        .autoCheckUpdates: "Vérifier automatiquement les mises à jour",
        .updateAvailableTitle: "Mise à jour disponible : LidGuard v%@",
        .updateAvailableBody: "Version actuelle : v%@. La version v%@ est disponible.",
        .updateInstallButton: "Installer et redémarrer",
        .updateOpenReleaseButton: "Ouvrir la page de version",
        .updateLaterButton: "Plus tard",
        .updateUpToDateTitle: "LidGuard est à jour",
        .updateUpToDateBody: "Vous disposez déjà de la dernière version (v%@).",
        .updateFailedTitle: "Échec de la vérification",
        .updateInstalling: "Téléchargement de la mise à jour..."
    ]
}

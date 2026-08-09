import SwiftUI
import UserNotifications
import AppKit
import Combine
import ServiceManagement
import AVFoundation
import CoreMediaIO

@main
struct BlinkReminderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

struct Quotes {
    static let english = [
        "Look at something 20 feet away.",
        "Take a deep breath and relax.",
        "Blink often to keep your eyes hydrated.",
        "Stretch your neck and shoulders.",
        "Drink some water.",
        "Your eyes need rest to stay sharp.",
        "Focus on something distant.",
        "Relax your jaw and shoulders.",
        "Give your mind a moment of silence.",
        "Stare out the window and pretend you're in a music video.",
        "Your monitor misses you, but it needs space.",
        "A quick blink is a tiny nap for your eyes.",
        "Hydrate before you dy-drate! (Wait, just drink water).",
        "The pixels will be here when you get back.",
        "Is that a bird? Is that a plane? No, it's just a break.",
        "If you can read this, you're not looking 20 feet away!",
        "Rumor has it, blinking makes you 1% more awesome.",
        "Stretch like a cat. No one is watching. Probably."
    ]
    
    static let hindi = [
        "Tension nahi lene ka, break lene ka!",
        "Ae Circuit, isko bol break lene ko!",
        "Bhidu, aankhein hai toh jahaan hai. Relax kar!",
        "Load nahi lene ka, mast rehne ka.",
        "Kya re bhidu, thak gaya kya?",
        "Jadoo ki jhappi... for your eyes.",
        "All Izz Well!",
        "Utha le re baba, utha le... mereko nahi, is laptop ko utha le!",
        "Yeh Baburao ka style hai! Break toh banta hai.",
        "Dene wala jab bhi deta, deta chappar faad ke... toh break bhi chappar faad ke le!",
        "Khopdi tod saale ka! Break nahi lega toh?",
        "Mast joke maara re! Ab break le."
    ]
    
    static let nepali = [
        "Sathi, aankha ko jyoti nai thulo kura ho. Ekchin aaram gara.",
        "Mero naam Rajesh Hamal, ra ma bhanchu: Break leu!",
        "Herne katha hoina, herne byatha ho. Aankha lai aaram deu!",
        "Eh... aankha dukhyo bhane maile ke garne? Break leu na!",
        "Aankha futla hai! Ekchin aaram garnu pardaina?",
        "Tyo monitor lai katti hereko? Maile ta break liye hai!",
        "Namaste! Sanchai hunuhuncha? Aankha lai ali aaram chaincha hai.",
        "Desh banauna gaaro cha, tara aankha jogauna sajilo cha. Break linus!",
        "Gaaun ma huda ta hariyali herinthyo, yaha ta screen matra. Ekchin baaira herau!"
    ]
    
    static func getActiveQuotes() -> [String] {
        let defaults = UserDefaults.standard
        // Defaults: English enabled, others disabled if not set.
        // Actually, let's respect the stored values.
        // We will register defaults in AppDelegate.
        
        var quotes: [String] = []
        
        if defaults.bool(forKey: "LangEnglish") {
            quotes.append(contentsOf: english)
        }
        if defaults.bool(forKey: "LangHindi") {
            quotes.append(contentsOf: hindi)
        }
        if defaults.bool(forKey: "LangNepali") {
            quotes.append(contentsOf: nepali)
        }
        
        // Fallback to English if nothing selected but feature is enabled, 
        // or empty if strictly following selection. 
        // Let's fallback to English if empty to avoid blank screen.
        if quotes.isEmpty {
            quotes.append(contentsOf: english)
        }
        
        return quotes
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    var statusItem: NSStatusItem?
    var timer: Timer?
    var preReminderTimer: Timer?
    var statusRefreshTimer: Timer?
    var cameraUsageMonitor: Timer?
    var manualPauseResumeTimer: Timer?
    var nextBreakDate: Date?
    var interval: TimeInterval = 20 * 60 // 20 minutes
    var overlayEnabled: Bool = true // Default to overlay since notifications are flaky
    var overlayWindows: [OverlayWindow] = []
    var menuBarCharacterWindows: [MenuBarCharacterWindow] = []
    var isManuallyPaused: Bool = false
    var isAutoPausedForVideoCall: Bool = false
    var manualPauseUntil: Date?
    
    var isPaused: Bool {
        isManuallyPaused || isAutoPausedForVideoCall
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        
        // Register User Defaults
        UserDefaults.standard.register(defaults: [
            "MotivationEnabled": true,
            "LangEnglish": true,
            "LangHindi": false,
            "LangNepali": false,
            "FirstRun": true,
            "StrictMode": false,
            "MaxSkipsPerHour": -1, // -1 = Unlimited
            "AutoPauseForCamera": true,
            "MenuBarCharacterKind": "random",
        ])
        
        // Handle Launch at Login on First Run
        if UserDefaults.standard.bool(forKey: "FirstRun") {
            enableLaunchAtLogin()
            UserDefaults.standard.set(false, forKey: "FirstRun")
        }
        
        // Hide dock icon
        NSApp.setActivationPolicy(.accessory)
        
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        updateStatusIcon()
        
        setupMenu()
        requestNotificationPermission()
        startVideoCallMonitoring()
        startStatusRefreshTimer()
        
        // Add Sleep/Wake Observers
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(suspendTimer), name: NSWorkspace.willSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(resumeTimer), name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(suspendTimer), name: NSWorkspace.screensDidSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(resumeTimer), name: NSWorkspace.screensDidWakeNotification, object: nil)
        
        startTimer()
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        cleanup()
    }
    
    deinit {
        cleanup()
    }
    
    private func cleanup() {
        // Remove notification observers to prevent memory leaks
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        
        // Invalidate timer
        timer?.invalidate()
        timer = nil
        cameraUsageMonitor?.invalidate()
        cameraUsageMonitor = nil
        preReminderTimer?.invalidate()
        preReminderTimer = nil
        statusRefreshTimer?.invalidate()
        statusRefreshTimer = nil
        closeMenuBarCharacters()
        manualPauseResumeTimer?.invalidate()
        manualPauseResumeTimer = nil
        
        // Close all overlay windows
        overlayWindows.forEach { $0.close() }
        overlayWindows.removeAll()
        
        // Remove status item
        if let statusItem = statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
        statusItem = nil
    }
    
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
    
    func setupMenu() {
        let menu = NSMenu()
        
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        menu.addItem(NSMenuItem(title: "Blink Reminder v\(version)", action: nil, keyEquivalent: ""))
        let statusInfoItem = NSMenuItem(title: "Status: Running", action: nil, keyEquivalent: "")
        statusInfoItem.tag = 9001
        statusInfoItem.isEnabled = false
        menu.addItem(statusInfoItem)
        menu.addItem(NSMenuItem.separator())
        
        // Launch at Login
        let launchAtLoginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin(_:)), keyEquivalent: "")
        launchAtLoginItem.state = isLaunchAtLoginEnabled() ? .on : .off
        menu.addItem(launchAtLoginItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // Interval Submenu
        let intervalMenu = NSMenuItem(title: "Interval", action: nil, keyEquivalent: "")
        let subMenu = NSMenu()
        let intervals = [
            ("20 Minutes", 20 * 60.0),
            ("10 Minutes", 10 * 60.0),
            ("5 Minutes", 5 * 60.0),
            ("1 Minute (Test)", 60.0),
            ("10 Seconds (Test)", 10.0)
        ]
        
        for (title, time) in intervals {
            let item = NSMenuItem(title: title, action: #selector(changeInterval(_:)), keyEquivalent: "")
            item.representedObject = time
            if time == interval { item.state = .on }
            subMenu.addItem(item)
        }
        intervalMenu.submenu = subMenu
        menu.addItem(intervalMenu)
        
        // Max Skips / Hour Submenu
        let skipsMenu = NSMenuItem(title: "Max Skips / Hour", action: nil, keyEquivalent: "")
        let skipsSubMenu = NSMenu()
        let currentMaxSkips = UserDefaults.standard.integer(forKey: "MaxSkipsPerHour")
        let skipOptions = [
            ("Strict (0)", 0),
            ("1 Skip", 1),
            ("3 Skips", 3),
            ("5 Skips", 5),
            ("Unlimited", -1)
        ]
        
        for (title, val) in skipOptions {
            let item = NSMenuItem(title: title, action: #selector(changeMaxSkips(_:)), keyEquivalent: "")
            item.tag = val
            item.state = (val == currentMaxSkips) ? .on : .off
            skipsSubMenu.addItem(item)
        }
        skipsMenu.submenu = skipsSubMenu
        menu.addItem(skipsMenu)
        
        // Settings Submenu (Motivations)
        let settingsMenu = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        let settingsSubMenu = NSMenu()
        
        // Motivation Toggle
        let motivationItem = NSMenuItem(title: "Enable Motivation Text", action: #selector(toggleMotivation(_:)), keyEquivalent: "")
        motivationItem.state = UserDefaults.standard.bool(forKey: "MotivationEnabled") ? .on : .off
        settingsSubMenu.addItem(motivationItem)
        
        settingsSubMenu.addItem(NSMenuItem.separator())
        settingsSubMenu.addItem(NSMenuItem(title: "Languages:", action: nil, keyEquivalent: ""))
        
        let langEnglish = NSMenuItem(title: "English", action: #selector(toggleLanguage(_:)), keyEquivalent: "")
        langEnglish.representedObject = "LangEnglish"
        langEnglish.state = UserDefaults.standard.bool(forKey: "LangEnglish") ? .on : .off
        settingsSubMenu.addItem(langEnglish)
        
        let langHindi = NSMenuItem(title: "Hindi", action: #selector(toggleLanguage(_:)), keyEquivalent: "")
        langHindi.representedObject = "LangHindi"
        langHindi.state = UserDefaults.standard.bool(forKey: "LangHindi") ? .on : .off
        settingsSubMenu.addItem(langHindi)
        
        let langNepali = NSMenuItem(title: "Nepali", action: #selector(toggleLanguage(_:)), keyEquivalent: "")
        langNepali.representedObject = "LangNepali"
        langNepali.state = UserDefaults.standard.bool(forKey: "LangNepali") ? .on : .off
        settingsSubMenu.addItem(langNepali)
        
        settingsMenu.submenu = settingsSubMenu
        menu.addItem(settingsMenu)
        
        // Strict Mode Toggle
        let strictModeItem = NSMenuItem(title: "Strict Mode", action: #selector(toggleStrictMode(_:)), keyEquivalent: "")
        strictModeItem.state = UserDefaults.standard.bool(forKey: "StrictMode") ? .on : .off
        menu.addItem(strictModeItem)
        
        // Overlay Toggle
        let overlayItem = NSMenuItem(title: "Use Screen Overlay", action: #selector(toggleOverlay(_:)), keyEquivalent: "")
        overlayItem.state = overlayEnabled ? .on : .off
        menu.addItem(overlayItem)
        
        // Auto-Pause Toggle
        let autoPauseItem = NSMenuItem(title: "Auto-Pause for Video Call", action: #selector(toggleAutoPause(_:)), keyEquivalent: "")
        autoPauseItem.state = UserDefaults.standard.bool(forKey: "AutoPauseForCamera") ? .on : .off
        menu.addItem(autoPauseItem)
        
        let characterMenu = NSMenuItem(title: "Menu Bar Character", action: nil, keyEquivalent: "")
        let characterSubMenu = NSMenu()
        let selectedCharacter = UserDefaults.standard.string(forKey: "MenuBarCharacterKind") ?? "random"
        for (title, value) in [("Random", "random"), ("Cat", "cat"), ("Frog", "frog"), ("Fox", "fox")] {
            let item = NSMenuItem(title: title, action: #selector(changeMenuBarCharacter(_:)), keyEquivalent: "")
            item.representedObject = value
            item.state = selectedCharacter == value ? .on : .off
            characterSubMenu.addItem(item)
        }
        characterMenu.submenu = characterSubMenu
        menu.addItem(characterMenu)
        
        menu.addItem(NSMenuItem.separator())
        
        let pauseForMenu = NSMenuItem(title: "Pause For", action: nil, keyEquivalent: "")
        let pauseForSubMenu = NSMenu()
        pauseForSubMenu.addItem(NSMenuItem(title: "15 Minutes", action: #selector(pauseFor15Minutes), keyEquivalent: ""))
        pauseForSubMenu.addItem(NSMenuItem(title: "30 Minutes", action: #selector(pauseFor30Minutes), keyEquivalent: ""))
        pauseForSubMenu.addItem(NSMenuItem(title: "1 Hour", action: #selector(pauseFor1Hour), keyEquivalent: ""))
        pauseForMenu.submenu = pauseForSubMenu
        menu.addItem(pauseForMenu)
        
        menu.addItem(NSMenuItem(title: "Pause", action: #selector(togglePause(_:)), keyEquivalent: "p"))
        menu.addItem(NSMenuItem(title: "Preview Menu Bar Character", action: #selector(previewMenuBarCharacter), keyEquivalent: "c"))
        menu.addItem(NSMenuItem(title: "Trigger Break Now", action: #selector(triggerBreak), keyEquivalent: "b"))
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        
        statusItem?.menu = menu
    }
    
    // MARK: - Launch at Login Logic
    func isLaunchAtLoginEnabled() -> Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false // Fallback/Unknown for older OS
    }
    
    @objc func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        if #available(macOS 13.0, *) {
            let service = SMAppService.mainApp
            do {
                if service.status == .enabled {
                    try service.unregister()
                    sender.state = .off
                } else {
                    try service.register()
                    sender.state = .on
                }
            } catch {
                print("Failed to toggle Launch at Login: \(error)")
            }
        }
    }
    
    func enableLaunchAtLogin() {
        if #available(macOS 13.0, *) {
            let service = SMAppService.mainApp
            if service.status != .enabled {
                try? service.register()
            }
        }
    }
    
    @objc func changeInterval(_ sender: NSMenuItem) {
        if let newInterval = sender.representedObject as? TimeInterval {
            self.interval = newInterval
            startTimer()
            updateMenuStates()
        }
    }
    
    @objc func changeMaxSkips(_ sender: NSMenuItem) {
        let val = sender.tag
        UserDefaults.standard.set(val, forKey: "MaxSkipsPerHour")
        updateMenuStates()
    }
    
    @objc func toggleOverlay(_ sender: NSMenuItem) {
        overlayEnabled.toggle()
        updateMenuStates()
    }
    
    @objc func toggleAutoPause(_ sender: NSMenuItem) {
        let current = UserDefaults.standard.bool(forKey: "AutoPauseForCamera")
        UserDefaults.standard.set(!current, forKey: "AutoPauseForCamera")
        sender.state = !current ? .on : .off
        // Re-evaluate current state immediately
        checkVideoCallState()
    }
    
    @objc func changeMenuBarCharacter(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String else { return }
        UserDefaults.standard.set(value, forKey: "MenuBarCharacterKind")
        updateMenuStates()
    }
    
    @objc func pauseFor15Minutes() {
        pauseForDuration(15 * 60)
    }
    
    @objc func pauseFor30Minutes() {
        pauseForDuration(30 * 60)
    }
    
    @objc func pauseFor1Hour() {
        pauseForDuration(60 * 60)
    }
    
    @objc func toggleMotivation(_ sender: NSMenuItem) {
        let current = UserDefaults.standard.bool(forKey: "MotivationEnabled")
        UserDefaults.standard.set(!current, forKey: "MotivationEnabled")
        sender.state = !current ? .on : .off
    }
    
    @objc func toggleLanguage(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        let current = UserDefaults.standard.bool(forKey: key)
        UserDefaults.standard.set(!current, forKey: key)
        sender.state = !current ? .on : .off
    }
    
    @objc func toggleStrictMode(_ sender: NSMenuItem) {
        let current = UserDefaults.standard.bool(forKey: "StrictMode")
        UserDefaults.standard.set(!current, forKey: "StrictMode")
        sender.state = !current ? .on : .off
    }

    @objc func togglePause(_ sender: NSMenuItem) {
        if isAutoPausedForVideoCall && !isManuallyPaused {
            return
        }
        if isManuallyPaused {
            clearManualPauseSchedule()
            isManuallyPaused = false
        } else {
            clearManualPauseSchedule()
            isManuallyPaused = true
        }
        applyPauseState()
    }
    
    func pauseForDuration(_ duration: TimeInterval) {
        clearManualPauseSchedule()
        isManuallyPaused = true
        manualPauseUntil = Date().addingTimeInterval(duration)
        
        manualPauseResumeTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.clearManualPauseSchedule()
            self.isManuallyPaused = false
            self.applyPauseState()
        }
        
        if let manualPauseResumeTimer {
            RunLoop.current.add(manualPauseResumeTimer, forMode: .common)
        }
        
        applyPauseState()
    }
    
    func clearManualPauseSchedule() {
        manualPauseResumeTimer?.invalidate()
        manualPauseResumeTimer = nil
        manualPauseUntil = nil
    }
    
    func remainingManualPauseText() -> String? {
        guard let manualPauseUntil else { return nil }
        let remaining = manualPauseUntil.timeIntervalSinceNow
        guard remaining > 0 else { return nil }
        let remainingMinutes = Int(ceil(remaining / 60.0))
        return "\(remainingMinutes)m left"
    }
    
    func refreshManualPauseIfExpired() {
        guard isManuallyPaused, let manualPauseUntil else { return }
        if Date() >= manualPauseUntil {
            clearManualPauseSchedule()
            isManuallyPaused = false
        }
    }
    
    func formattedRemainingTime(until date: Date) -> String {
        let remaining = max(0, Int(ceil(date.timeIntervalSinceNow)))
        if remaining >= 60 {
            let minutes = remaining / 60
            let seconds = remaining % 60
            return seconds == 0 ? "\(minutes) minute\(minutes == 1 ? "" : "s")" : "\(minutes)m \(seconds)s"
        }
        return "\(remaining)s"
    }
    
    func startStatusRefreshTimer() {
        statusRefreshTimer?.invalidate()
        statusRefreshTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.updateMenuStates()
        }
        if let statusRefreshTimer {
            RunLoop.current.add(statusRefreshTimer, forMode: .common)
        }
    }
    
    func updateMenuStates() {
        guard let menu = statusItem?.menu else { return }
        
        // Update Interval Checks
        if let intervalItem = menu.items.first(where: { $0.title == "Interval" }), let sub = intervalItem.submenu {
            for item in sub.items {
                item.state = (item.representedObject as? TimeInterval == interval) ? .on : .off
            }
        }
        
        // Update Max Skips Check
        let currentMax = UserDefaults.standard.integer(forKey: "MaxSkipsPerHour")
        if let skipItem = menu.items.first(where: { $0.title == "Max Skips / Hour" }), let sub = skipItem.submenu {
            for item in sub.items {
                item.state = (item.tag == currentMax) ? .on : .off
            }
        }
        
        // Update Overlay Check
        if let overlayItem = menu.items.first(where: { $0.title == "Use Screen Overlay" }) {
            overlayItem.state = overlayEnabled ? .on : .off
        }
        
        // Update Auto-Pause
        if let autoPauseItem = menu.items.first(where: { $0.title == "Auto-Pause for Video Call" }) {
            autoPauseItem.state = UserDefaults.standard.bool(forKey: "AutoPauseForCamera") ? .on : .off
        }
        
        // Update Strict Mode
        if let strictItem = menu.items.first(where: { $0.title == "Strict Mode" }) {
            strictItem.state = UserDefaults.standard.bool(forKey: "StrictMode") ? .on : .off
        }
        
        // Update Character Selection
        let selectedCharacter = UserDefaults.standard.string(forKey: "MenuBarCharacterKind") ?? "random"
        if let characterItem = menu.items.first(where: { $0.title == "Menu Bar Character" }), let sub = characterItem.submenu {
            for item in sub.items {
                item.state = (item.representedObject as? String == selectedCharacter) ? .on : .off
            }
        }

        // Update Pause Title
        if let pauseItem = menu.items.first(where: { $0.action == #selector(togglePause(_:)) }) {
            if isAutoPausedForVideoCall && !isManuallyPaused {
                pauseItem.title = "Paused (Video Call)"
            } else {
                pauseItem.title = isManuallyPaused ? "Resume" : "Pause"
            }
            pauseItem.state = isPaused ? .on : .off
            pauseItem.isEnabled = !(isAutoPausedForVideoCall && !isManuallyPaused)
        }
        
        if let statusInfoItem = menu.item(withTag: 9001) {
            if isAutoPausedForVideoCall {
                statusInfoItem.title = "Status: Paused (Video Call)"
            } else if isManuallyPaused {
                if let remaining = remainingManualPauseText() {
                    statusInfoItem.title = "Status: Paused (\(remaining))"
                } else {
                    statusInfoItem.title = "Status: Paused (Manual)"
                }
            } else if let nextBreakDate {
                statusInfoItem.title = "Status: Running, triggering break in \(formattedRemainingTime(until: nextBreakDate))"
            } else {
                statusInfoItem.title = "Status: Running"
            }
        }
    }
    
    @objc func suspendTimer() {
        timer?.invalidate()
        timer = nil
        preReminderTimer?.invalidate()
        preReminderTimer = nil
        nextBreakDate = nil
        closeMenuBarCharacters()
    }
    
    @objc func resumeTimer() {
        refreshManualPauseIfExpired()
        applyPauseState()
    }

    func requestNotificationPermission() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            // Permission handler
        }
        
        center.getNotificationSettings { settings in
            // Settings handler
        }
    }
    
    func startTimer() {
        timer?.invalidate()
        timer = nil
        preReminderTimer?.invalidate()
        preReminderTimer = nil
        closeMenuBarCharacters()
        guard !isPaused else { return }
        nextBreakDate = Date().addingTimeInterval(interval)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.handleScheduledBreak()
        }
        // Add to common runloop modes to ensure it fires even in certain app states
        RunLoop.current.add(timer!, forMode: .common)
        schedulePreReminderAnimation()
        updateMenuStates()
    }
    
    func schedulePreReminderAnimation() {
        preReminderTimer?.invalidate()
        preReminderTimer = nil
        let warningDuration: TimeInterval = min(60, max(5, interval))
        let delay = max(0.1, interval - warningDuration)
        preReminderTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self, !self.isPaused else { return }
            self.startMenuBarCharacters(duration: warningDuration)
        }
        if let preReminderTimer {
            RunLoop.current.add(preReminderTimer, forMode: .common)
        }
    }
    
    @objc func previewMenuBarCharacter() {
        guard !isPaused else { return }
        startMenuBarCharacters(duration: 60)
    }
    
    func handleScheduledBreak() {
        nextBreakDate = Date().addingTimeInterval(interval)
        triggerBreak()
        schedulePreReminderAnimation()
        updateMenuStates()
    }
    
    @objc func triggerBreak() {
        closeMenuBarCharacters()
        if overlayEnabled {
            showOverlay()
        } else {
            sendNotification()
        }
    }
    
    func startVideoCallMonitoring() {
        // Always schedule the timer, but gate behavior inside checkVideoCallState()
        checkVideoCallState()
        cameraUsageMonitor?.invalidate()
        cameraUsageMonitor = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.checkVideoCallState()
        }
        if let cameraUsageMonitor {
            RunLoop.current.add(cameraUsageMonitor, forMode: .common)
        }
    }
    
    func checkVideoCallState() {
        refreshManualPauseIfExpired()
        
        let autoPauseEnabled = UserDefaults.standard.bool(forKey: "AutoPauseForCamera")
        if !autoPauseEnabled {
            // If auto-pause is disabled but we were previously auto-paused, clear it
            if isAutoPausedForVideoCall {
                isAutoPausedForVideoCall = false
                applyPauseState()
            }
            updateMenuStates()
            return
        }

        let isCameraRunning = isAnyCameraRunningCMIO() || isAnyCaptureDeviceInUse()

        guard isAutoPausedForVideoCall != isCameraRunning else {
            updateMenuStates()
            return
        }
        isAutoPausedForVideoCall = isCameraRunning
        if isAutoPausedForVideoCall {
            // Close any visible overlays immediately when auto-paused
            overlayWindows.forEach { $0.close() }
            overlayWindows.removeAll()
        }
        applyPauseState()
    }
    
    func isAnyCaptureDeviceInUse() -> Bool {
        var discoveryDeviceTypes: [AVCaptureDevice.DeviceType] = [
            .builtInWideAngleCamera,
            .externalUnknown
        ]
        if #available(macOS 13.0, *) {
            discoveryDeviceTypes.append(.deskViewCamera)
        }
        if #available(macOS 14.0, *) {
            discoveryDeviceTypes.append(.continuityCamera)
            discoveryDeviceTypes.append(.external)
        }
        
        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: discoveryDeviceTypes,
            mediaType: .video,
            position: .unspecified
        )
        
        if discoverySession.devices.contains(where: { $0.isInUseByAnotherApplication }) {
            return true
        }
        
        return false
    }

    private func isAnyCameraRunningCMIO() -> Bool {
        var propertyAddress = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )

        var dataSize: UInt32 = 0
        var dataUsed: UInt32 = 0
        var status = CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &propertyAddress, 0, nil, &dataSize)
        if status != noErr || dataSize == 0 { return false }

        let deviceCount = Int(dataSize) / MemoryLayout<CMIOObjectID>.size
        var deviceIDs = [CMIOObjectID](repeating: 0, count: deviceCount)

        status = CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &propertyAddress, 0, nil, dataSize, &dataUsed, &deviceIDs)
        if status != noErr { return false }

        for deviceID in deviceIDs {
            // Check if device is a camera by asking for its stream configuration of video scope
            var classAddr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIOObjectPropertyClass),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            var classID = UInt32(0)
            let classSize = UInt32(MemoryLayout.size(ofValue: classID))
            var classUsed: UInt32 = 0
            let classStatus = CMIOObjectGetPropertyData(deviceID, &classAddr, 0, nil, classSize, &classUsed, &classID)
            if classStatus != noErr { continue }

            // Only consider camera devices
            if classID != kCMIODeviceClassID { continue }

            // Now check if the device is running somewhere
            var runningAddr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            var isRunning: UInt32 = 0
            let isRunningSize = UInt32(MemoryLayout.size(ofValue: isRunning))
            var isRunningUsed: UInt32 = 0
            let runStatus = CMIOObjectGetPropertyData(deviceID, &runningAddr, 0, nil, isRunningSize, &isRunningUsed, &isRunning)
            if runStatus == noErr && isRunning != 0 {
                return true
            }
        }
        return false
    }
    
    func applyPauseState() {
        if isPaused {
            timer?.invalidate()
            timer = nil
            preReminderTimer?.invalidate()
            preReminderTimer = nil
            nextBreakDate = nil
            // Ensure overlays and menu bar characters are dismissed while paused
            overlayWindows.forEach { $0.close() }
            overlayWindows.removeAll()
            closeMenuBarCharacters()
        } else {
            startTimer()
        }
        
        updateStatusIcon()
        updateMenuStates()
    }
    
    func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        
        if isPaused {
            button.image = NSImage(systemSymbolName: "eye.slash", accessibilityDescription: "Blink Reminder (Paused)")
            button.image?.isTemplate = true
            if isAutoPausedForVideoCall && !isManuallyPaused {
                button.setAccessibilityLabel("Blink Reminder (Paused for video call)")
            } else {
                button.setAccessibilityLabel("Blink Reminder (Paused)")
            }
            return
        }
        
        button.image = NSImage(systemSymbolName: "eye", accessibilityDescription: "Blink Reminder")
        button.image?.isTemplate = true
    }
    
    var skipTimestamps: [Date] = []
    
    func showOverlay() {
        DispatchQueue.main.async {
            // Close existing if any
            self.overlayWindows.forEach { $0.close() }
            self.overlayWindows.removeAll()
            
            // Prepare motivations
            let enabled = UserDefaults.standard.bool(forKey: "MotivationEnabled")
            let quotes = enabled ? Quotes.getActiveQuotes() : []
            
            // Check strict mode
            let isStrict = UserDefaults.standard.bool(forKey: "StrictMode")
            
            // Check Skip Limit
            let maxSkips = UserDefaults.standard.integer(forKey: "MaxSkipsPerHour")
            
            // Cleanup old timestamps (older than 1 hour)
            let now = Date()
            self.skipTimestamps = self.skipTimestamps.filter { now.timeIntervalSince($0) < 3600 }
            
            let canSkip = (maxSkips == -1) || (self.skipTimestamps.count < maxSkips)
            
            for screen in NSScreen.screens {
                let window = OverlayWindow(frame: screen.frame)
                let view = OverlayView(onDismiss: {
                    // Close all windows when any one dismisses
                    self.overlayWindows.forEach { $0.close() }
                    self.overlayWindows.removeAll()
                }, onSkipAction: {
                    // Record skip
                    self.skipTimestamps.append(Date())
                }, quotes: quotes, isStrict: isStrict, canSkip: canSkip)
                window.contentView = NSHostingView(rootView: view)
                window.makeKeyAndOrderFront(nil)
                // Ensure it floats above everything
                window.level = .floating
                self.overlayWindows.append(window)
            }
            
            NSApp.activate(ignoringOtherApps: true)
        }
    }
    
    func selectedMenuBarCharacterKind() -> PixelCharacterKind? {
        switch UserDefaults.standard.string(forKey: "MenuBarCharacterKind") ?? "random" {
        case "cat": return .cat
        case "frog": return .frog
        case "fox": return .fox
        default: return nil
        }
    }
    
    func startMenuBarCharacters(duration: TimeInterval) {
        DispatchQueue.main.async {
            self.closeMenuBarCharacters()
            let iconX: CGFloat? = self.statusItem?.button.flatMap { button in
                guard let window = button.window else { return nil }
                return window.convertToScreen(button.convert(button.bounds, to: nil)).midX
            }
            for screen in NSScreen.screens {
                let visibleFrame = screen.visibleFrame
                let startX = iconX.flatMap { screen.frame.minX...screen.frame.maxX ~= $0 ? $0 - screen.frame.minX : nil }
                    ?? screen.frame.width * 0.75
                let frame = NSRect(
                    x: screen.frame.minX,
                    y: visibleFrame.maxY,
                    width: screen.frame.width,
                    height: screen.frame.maxY - visibleFrame.maxY
                )
                let window = MenuBarCharacterWindow(frame: frame)
                window.contentView = NSHostingView(rootView: MenuBarCharacterView(duration: duration, selectedKind: self.selectedMenuBarCharacterKind(), startX: startX))
                window.orderFrontRegardless()
                self.menuBarCharacterWindows.append(window)
            }
        }
    }
    
    func closeMenuBarCharacters() {
        menuBarCharacterWindows.forEach { $0.close() }
        menuBarCharacterWindows.removeAll()
    }
    
    func sendNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Time to Blink!"
        content.body = "Rest your eyes for 20 seconds."
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

// MARK: - Overlay Window
class OverlayWindow: NSPanel {
    init(frame: NSRect) {
        super.init(
            contentRect: frame,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        self.isFloatingPanel = true
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = false
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }
}

// MARK: - Menu Bar Character Window
class MenuBarCharacterWindow: NSPanel {
    init(frame: NSRect) {
        super.init(
            contentRect: frame,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        self.isFloatingPanel = true
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = false
        self.ignoresMouseEvents = true
        self.level = .statusBar
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }
}

enum PixelCharacterKind: String, CaseIterable {
    case cat
    case frog
    case fox
    
    var spriteFacesLeft: Bool { self != .cat }
    
    func rows(pose: Int, eyesClosed: Bool) -> [String] {
        let eye = eyesClosed ? "X" : "W"
        switch self {
        case .cat:
            // Side-view tabby cat inspired by classic pixel sprite sheets.
            if pose.isMultiple(of: 2) {
                return [
                    "................",
                    "...........XX...",
                    "..........XTTX..",
                    "..XX.....XTTX...",
                    ".XTTXXXXXTTX....",
                    "XTTTTTTTTTTXX...",
                    "XTTX\(eye)TTTTX\(eye)TX...",
                    ".XTTTTTTTTTX....",
                    "..XTXTTXTX......",
                    "...X...X.X......",
                    "..XX..XX.XX.....",
                    "................"
                ]
            } else {
                return [
                    "................",
                    "...........XX...",
                    "..........XTTX..",
                    "...XX....XTTX...",
                    "..XTTXXXXTTX....",
                    ".XTTTTTTTTTXX...",
                    ".XTX\(eye)TTTTX\(eye)TX...",
                    "..XTTTTTTTTX....",
                    "...XTXTTXTX.....",
                    "..XX.X...X......",
                    ".....XX..XX.....",
                    "................"
                ]
            }
        case .frog:
            // Squat frog: wide body, big eyes, springy legs.
            if pose.isMultiple(of: 2) {
                return [
                    "................",
                    "...XX....XX.....",
                    "..XGGX..XGGX....",
                    ".XG\(eye)GXXXXG\(eye)GX...",
                    ".XGGGGGGGGGGX...",
                    "XGGGLLLLLLGGGX..",
                    "XGGLLPPPPLLGGX..",
                    ".XGGGGGGGGGGX...",
                    "..XXGXXXXGXX....",
                    ".XGXX....XXGX...",
                    "XGX........XGX..",
                    "................"
                ]
            } else {
                return [
                    "................",
                    "...XX....XX.....",
                    "..XGGX..XGGX....",
                    ".XG\(eye)GXXXXG\(eye)GX...",
                    ".XGGGGGGGGGGX...",
                    "XGGGLLLLLLGGGX..",
                    "XGGLLPPPPLLGGX..",
                    ".XGGGGGGGGGGX...",
                    "..XGGXXXXGGX....",
                    "...XX....XX.....",
                    "..XGX....XGX....",
                    "................"
                ]
            }
        case .fox:
            // Side-view fox: pointy ears and big cream-tipped tail.
            if pose.isMultiple(of: 2) {
                return [
                    "................",
                    "....XX..........",
                    "...XOOX......XX.",
                    "..XOOOWXXXXXXCCX",
                    ".XOOX\(eye)OOOOOOCCX",
                    "XOOOOOOOOOOOCCX.",
                    ".XOOOCCCCOOOX...",
                    "..XOOOOOOOOX....",
                    "...XOXOOXOX.....",
                    "..XX.X..X.XX....",
                    "................",
                    "................"
                ]
            } else {
                return [
                    "................",
                    "....XX..........",
                    "...XOOX.....XX..",
                    "..XOOOWXXXXXCCX.",
                    ".XOOX\(eye)OOOOOCCX.",
                    "XOOOOOOOOOOCCX..",
                    ".XOOOCCCCOOX....",
                    "..XOOOOOOOX.....",
                    "...XOXOOXOX.....",
                    "....XX..XX......",
                    "...XX....XX.....",
                    "................"
                ]
            }
        }
    }
}

struct PixelSpriteView: View {
    let kind: PixelCharacterKind
    let pose: Int
    let facingLeft: Bool
    let eyesClosed: Bool
    let isHanging: Bool
    
    private let pixelSize: CGFloat = 3
    private let gap: CGFloat = 0
    
    var body: some View {
        Group {
            if let image = spriteImage() {
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: spriteSize.width, height: spriteSize.height)
            } else {
                let rows = kind.rows(pose: pose, eyesClosed: eyesClosed)
                VStack(spacing: gap) {
                    ForEach(rows.indices, id: \.self) { rowIndex in
                        let pixels = Array(rows[rowIndex])
                        HStack(spacing: gap) {
                            ForEach(pixels.indices, id: \.self) { columnIndex in
                                Rectangle()
                                    .fill(color(for: pixels[columnIndex]))
                                    .frame(width: pixelSize, height: pixelSize)
                                    .opacity(pixels[columnIndex] == "." ? 0 : 1)
                            }
                        }
                    }
                }
                .padding(2)
                .background(Color.white.opacity(0.001))
                .scaleEffect(x: facingLeft == kind.spriteFacesLeft ? 1 : -1, y: 1)
            }
        }
        .drawingGroup(opaque: false, colorMode: .nonLinear)
    }
    
    private var spriteSize: CGSize {
        switch kind {
        case .cat: return CGSize(width: 42, height: 42)
        case .frog: return CGSize(width: 48, height: 48)
        case .fox: return CGSize(width: 74, height: 52)
        }
    }
    
    private var frameCount: Int {
        switch kind {
        case .cat: return 9
        case .frog: return 6
        case .fox: return 20
        }
    }
    
    private func spriteImage() -> NSImage? {
        let frame = pose % frameCount
        let direction = facingLeft ? "left" : "right"
        let name = String(format: "%@_%@_%02d", kind.rawValue, direction, frame)
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Sprites") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }
    
    private func color(for pixel: Character) -> Color {
        switch pixel {
        case "X": return Color(red: 0.07, green: 0.05, blue: 0.04)
        case "T": return Color(red: 0.72, green: 0.48, blue: 0.30)
        case "O": return Color(red: 0.95, green: 0.42, blue: 0.12)
        case "C": return Color(red: 1.00, green: 0.83, blue: 0.52)
        case "G": return Color(red: 0.23, green: 0.70, blue: 0.22)
        case "L": return Color(red: 0.55, green: 0.92, blue: 0.38)
        case "W": return .white
        case "P": return Color(red: 1.00, green: 0.46, blue: 0.62)
        default: return .clear
        }
    }
}

struct MenuBarCharacterView: View {
    let duration: TimeInterval
    let selectedKind: PixelCharacterKind?
    let startX: CGFloat
    private let characterKinds = PixelCharacterKind.allCases
    
    @State private var characterKind = PixelCharacterKind.allCases.randomElement() ?? .cat
    @State private var x: CGFloat = 0
    @State private var y: CGFloat = 12
    @State private var rotation: Double = 0
    @State private var actionYOffset: CGFloat = 0
    @State private var stretchX: CGFloat = 1
    @State private var squashY: CGFloat = 1
    @State private var opacity: Double = 0
    @State private var pose = 0
    @State private var facingLeft = true
    @State private var eyesClosed = false
    @State private var isHanging = false
    @State private var isActive = true
    @State private var startedAt = Date()
    
    var body: some View {
        GeometryReader { geometry in
            PixelSpriteView(kind: characterKind, pose: pose, facingLeft: facingLeft, eyesClosed: eyesClosed, isHanging: isHanging)
                .scaleEffect(0.55)
                .shadow(color: .black.opacity(0.28), radius: 0, x: 2, y: 2)
                .position(x: x, y: y + gaitBounce + actionYOffset)
                .opacity(opacity)
                .onAppear {
                    characterKind = selectedKind ?? (characterKinds.randomElement() ?? .cat)
                    startedAt = Date()
                    x = max(0, min(geometry.size.width, startX))
                    y = geometry.size.height / 2
                    withAnimation(.easeIn(duration: 0.2)) {
                        opacity = 1
                    }
                    startSpriteLoop()
                    scheduleNextMove(in: geometry.size)
                }
                .onDisappear {
                    isActive = false
                }
        }
        .allowsHitTesting(false)
    }
    
    private var gaitBounce: CGFloat {
        0
    }
    
    private func startSpriteLoop() {
        guard isActive else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            guard isActive else { return }
            pose += 1
            if !eyesClosed && Double.random(in: 0...1) < 0.08 {
                blinkEyes()
            }
            startSpriteLoop()
        }
    }
    
    private func blinkEyes() {
        eyesClosed = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            eyesClosed = false
        }
    }
    
    private enum AnimalAction {
        case catScamper
        case frogLeap
        case foxTrot
        case foxRoll
    }
    
    private func perform(_ action: AnimalAction, duration: Double) {
        switch action {
        case .catScamper:
            actionYOffset = 0
        case .frogLeap:
            withAnimation(.easeOut(duration: duration * 0.45)) {
                actionYOffset = -30
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + duration * 0.45) {
                withAnimation(.easeIn(duration: duration * 0.45)) {
                    actionYOffset = 0
                }
            }
        case .foxTrot:
            actionYOffset = 0
        case .foxRoll:
            // No rotation/shape morphing; use fox run frames as a quick playful dash instead.
            actionYOffset = 0
        }
    }
    
    private func scheduleNextMove(in size: CGSize) {
        guard isActive else { return }
        let elapsed = Date().timeIntervalSince(startedAt)
        guard elapsed < duration else {
            withAnimation(.easeOut(duration: 0.25)) {
                opacity = 0
            }
            return
        }
        
        let progress = max(0, min(1, elapsed / max(duration, 1)))
        let groundY = size.height / 2
        let minX = size.width * 0.25
        let maxX = size.width * 0.75
        let targetX: CGFloat
        let targetY: CGFloat
        let targetRotation: Double
        let nextIsHanging: Bool
        let moveDuration: Double
        let pause: Double
        let animalAction: AnimalAction
        
        switch characterKind {
        case .cat:
            // Cat: slowly pace from edge to edge with long, lazy pauses.
            let movingLeft = x <= minX ? false : x >= maxX ? true : facingLeft
            let stride = CGFloat.random(in: 40...90) * (movingLeft ? -1 : 1)
            targetX = max(minX, min(maxX, x + stride))
            targetY = groundY
            targetRotation = 0
            nextIsHanging = false
            moveDuration = Double.random(in: 2...3.5)
            pause = Double.random(in: 0.6...1.5)
            animalAction = .catScamper
            if Double.random(in: 0...1) < 0.30 { blinkEyes() }
        case .frog:
            // Frog: crouch, spring up in an arc, land and pause.
            let stride = CGFloat.random(in: 70...155) * (Bool.random() ? -1 : 1)
            targetX = max(minX, min(maxX, x + stride))
            targetY = groundY
            targetRotation = 0
            nextIsHanging = false
            moveDuration = Double.random(in: 0.58...0.95)
            pause = Double.random(in: 0.35...0.85)
            animalAction = .frogLeap
        case .fox:
            // Fox: sneaky trot with rare playful dash, all landing back on the bar.
            let wantsRoll = Double.random(in: 0...1) < 0.28
            if Double.random(in: 0...1) < 0.22 {
                targetX = max(minX, min(maxX, (size.width / 2) + CGFloat.random(in: -90...90)))
            } else {
                let drift = size.width * CGFloat(1 - progress)
                targetX = max(minX, min(maxX, drift + CGFloat.random(in: -130...90)))
            }
            targetY = groundY
            targetRotation = 0
            nextIsHanging = false
            moveDuration = wantsRoll ? Double.random(in: 0.62...0.9) : Double.random(in: 0.75...1.25)
            pause = wantsRoll ? Double.random(in: 0.25...0.5) : Double.random(in: 0.05...0.35)
            animalAction = wantsRoll ? .foxRoll : .foxTrot
        }
        
        facingLeft = targetX < x
        isHanging = nextIsHanging
        perform(animalAction, duration: moveDuration)
        
        let movementAnimation: Animation = characterKind == .cat ? .easeInOut(duration: moveDuration) : .linear(duration: moveDuration)
        withAnimation(movementAnimation) {
            x = targetX
            y = targetY
            rotation = targetRotation
        }
        
        if selectedKind == nil && Double.random(in: 0...1) < 0.05 {
            characterKind = characterKinds.randomElement() ?? characterKind
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + moveDuration + pause) {
            scheduleNextMove(in: size)
        }
    }
}

// MARK: - Overlay View
struct OverlayView: View {
    var onDismiss: () -> Void
    var onSkipAction: () -> Void
    var quotes: [String]
    var isStrict: Bool
    var canSkip: Bool
    
    @State private var timeLeft = 20
    @State private var timer: Timer.TimerPublisher = Timer.publish(every: 1, on: .main, in: .common)
    @State private var connectedTimer: Cancellable?
    @State private var isEyeOpen = true
    @State private var isBreathing = false
    @State private var motivationText = ""
    @State private var isActive = true
    
    var body: some View {
        ZStack {
            // Dark Background
            Color.black.opacity(0.85)
                .edgesIgnoringSafeArea(.all)
            
            VStack(spacing: 30) {
                // Two Eyes Face
                HStack(spacing: 20) {
                    Image(systemName: "eye.fill")
                        .font(.system(size: 80))
                    Image(systemName: "eye.fill")
                        .font(.system(size: 80))
                }
                .foregroundColor(.white)
                .scaleEffect(y: isEyeOpen ? 1.0 : 0.1)
                .animation(.easeInOut(duration: 0.15), value: isEyeOpen)
                .scaleEffect(isBreathing ? 1.05 : 1.0)
                .animation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true), value: isBreathing)
                .onAppear {
                    isBreathing = true
                    if let randomQuote = quotes.randomElement() {
                        motivationText = randomQuote
                    } else {
                        // If motivation is disabled or empty list
                         motivationText = ""
                    }
                }
                
                Text("Rest Your Eyes")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundColor(.white)
                
                if !motivationText.isEmpty {
                    Text(motivationText)
                        .font(.title2)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                
                Text("\(timeLeft)")
                    .font(.system(size: 60, weight: .heavy, design: .monospaced))
                    .foregroundColor(.blue)
                    .padding()
                    .background(Circle().stroke(Color.blue, lineWidth: 4))
                
                if !isStrict && canSkip {
                    Button(action: {
                        onSkipAction()
                        onDismiss()
                    }) {
                        Text("Skip Break")
                            .font(.headline)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.2))
                            .cornerRadius(10)
                            .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                } else {
                     Text(isStrict ? "Strict Mode On" : "Skip Limit Reached")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.5))
                        .padding(.top, 10)
                }
            }
        }
        .onAppear {
            isActive = true
            self.connectedTimer = self.timer.connect()
            startBlinking()
        }
        .onDisappear {
            isActive = false
            connectedTimer?.cancel()
            connectedTimer = nil
        }
        .onReceive(timer) { _ in
            guard isActive else { return }
            if timeLeft > 0 {
                timeLeft -= 1
            } else {
                onDismiss()
            }
        }
    }
    
    func startBlinking() {
        guard isActive else { return }
        
        // More frequent blink interval between 1 and 3 seconds
        let randomInterval = Double.random(in: 1.0...3.0)
        
        DispatchQueue.main.asyncAfter(deadline: .now() + randomInterval) {
            guard self.isActive else { return }
            
            // Close eye
            self.isEyeOpen = false
            
            // Open eye after 150ms
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                guard self.isActive else { return }
                
                self.isEyeOpen = true
                
                // Maybe double blink? (20% chance)
                if Double.random(in: 0...1) < 0.2 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        guard self.isActive else { return }
                        self.isEyeOpen = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            guard self.isActive else { return }
                            self.isEyeOpen = true
                            self.startBlinking()
                        }
                    }
                } else {
                    self.startBlinking()
                }
            }
        }
    }
}
            

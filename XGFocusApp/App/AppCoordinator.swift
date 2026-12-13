import AppKit
import Combine
import Darwin
import XGFocusCore
import Foundation

@MainActor
final class AppCoordinator: ObservableObject {
    @Published private(set) var state: AppState
    @Published private(set) var currentInstant: AppInstant
    @Published private(set) var todaySummary: DailySummary
    @Published private(set) var appSettings: AppSettings

    @Published private(set) var dataError: String?
    private(set) var wallDate: Date
    private var calendar: Calendar
    private var lastCheckpoint: AppInstant
    private var pendingDataWrite: Task<Void, Never>?
    private var dataWriteID: UUID?
    private let diagnosticDataRoot: URL?
    private var dataPaths: AppPaths
    private var timer: Timer?
    private let settingsStore: SettingsStore
    private let appSettingsStore: AppSettingsStore
    private let stateStore = AppStateStore()
    private let eventStore = EventStore()
    private let eyeBreakOverlayWindowController = EyeBreakOverlayWindowController()
    private let eyeCareFilterController = EyeCareFilterController()
    private let notificationClient = NotificationClient()
    private let soundPlayer = SoundPlayer()
    private lazy var statusItemController = StatusItemController(coordinator: self)
    private let settingsWindowController = SettingsWindowController()
    private var idleMonitor: IdleMonitor?
    private var workspaceEventMonitor: WorkspaceEventMonitor?
    private var appearanceObserver: NSKeyValueObservation?
    private var pendingPreferenceCommit: AppPreferences?
    private var preferenceCommitTask: Task<Void, Never>?
    private var lastCommittedPreferences: AppPreferences
    private var notificationSettings: NotificationSettingsSnapshot = .unknown

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        self.calendar = calendar

        // Isolate diagnostics before loading any preferences, snapshots or event logs.
        let diagnosticRoot = CommandLine.arguments.contains("--run-ui-diagnostics")
            ? FileManager.default.temporaryDirectory.appendingPathComponent("XGFocusUIDiagnostics-\(UUID().uuidString)", isDirectory: true)
            : nil
        self.diagnosticDataRoot = diagnosticRoot
        let defaults: UserDefaults? = diagnosticRoot == nil ? .standard : nil
        let settingsStore = SettingsStore(defaults: defaults)
        let appSettingsStore = AppSettingsStore(defaults: defaults)
        self.settingsStore = settingsStore
        self.appSettingsStore = appSettingsStore
        let appSettings = appSettingsStore.load() ?? AppSettings(customDataDirectoryPath: diagnosticRoot?.path)
        let dataPaths = AppPaths(applicationSupportDirectory: appSettings.dataDirectoryURL)
        let now = Self.makeInstant()
        let date = Date()
        let preferences = Self.normalizedPreferences(settingsStore.load() ?? AppPreferences())
        let updateStart = CommandLine.arguments.first { $0.hasPrefix("--update-start-ms=") }
            .flatMap { Int64($0.dropFirst("--update-start-ms=".count)) }
            .map { AppInstant(milliseconds: $0) }
        let restoredState = AppStateStore().load(
            now: now, wallDate: date, paths: dataPaths, preferences: preferences, calendar: calendar,
            updateStartedAt: updateStart
        ) ?? AppState.initial(now: now, preferences: preferences)
        self.wallDate = date
        self.lastCheckpoint = now
        self.appSettings = appSettings
        self.dataPaths = dataPaths
        self.currentInstant = now
        self.state = restoredState
        self.todaySummary = DailySummary(dayKey: WorkHoursPolicy.dayKey(date, calendar: calendar))
        self.lastCommittedPreferences = preferences
        syncAppearanceGlobals()
    }

    func start() {
        try? dataPaths.ensureBaseDirectories()
        settingsStore.save(state.preferences)
        appSettingsStore.save(appSettings)
        if state.preferences.notificationsEnabled {
            if notificationClient.isAvailable {
                notificationClient.requestAuthorizationIfNeeded { [weak self] settings in
                    self?.notificationSettings = settings
                }
            } else {
                state.preferences.notificationsEnabled = false
                settingsStore.save(state.preferences)
            }
        }
        refreshNotificationSettings()
        statusItemController.install()
        idleMonitor = IdleMonitor(
            threshold: { [weak self] in self?.state.preferences.idleThresholdSeconds ?? 180 },
            handler: { [weak self] event in self?.dispatch(.presence(event)) }
        )
        workspaceEventMonitor = WorkspaceEventMonitor { [weak self] event in
            self?.dispatch(event)
        }
        // Isolated timer checks should not inherit how long the host has been idle.
        if diagnosticDataRoot == nil { idleMonitor?.start() }
        workspaceEventMonitor?.start()
        refreshSummaryAndJournal(for: Date())
        refreshChrome()
        applyEyeCareFilter()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }

        appearanceObserver = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.handleSystemAppearanceChange()
            }
        }

        runUIDiagnosticsIfRequested()
    }

    func shutdown() -> Task<Void, Never>? {
        flushPendingPreferenceChanges()
        timer?.invalidate()
        timer = nil
        idleMonitor?.stop()
        workspaceEventMonitor?.stop()
        if let appearanceObserver {
            appearanceObserver.invalidate()
            self.appearanceObserver = nil
        }
        stateStore.save(state, now: Self.makeInstant(), wallDate: Date(), paths: dataPaths)
        return pendingDataWrite
    }

    var displaySnapshot: DisplaySnapshot {
        state.displaySnapshot(at: currentInstant, wallDate: wallDate, calendar: calendar)
    }

    var alignedFocusSeconds: Int? {
        state.alignedFocusSeconds(at: currentInstant, wallDate: wallDate, calendar: calendar)
    }

    var focusEyeBreak: FocusEyeBreak? {
        state.focusEyeBreak(at: currentInstant, wallDate: wallDate, calendar: calendar)
    }

    /// The deadline drives the countdown. Wall time only labels the estimated finish.
    var estimatedFocusEnd: Date? {
        guard state.pomodoro.phase == .focus, state.pomodoro.runState == .running else { return nil }
        return wallDate.addingTimeInterval(TimeInterval(state.pomodoro.remainingSeconds(at: currentInstant)))
    }

    var snoozeAvailability: SnoozeAvailability {
        state.snoozeAvailability(at: wallDate, calendar: calendar)
    }

    var canResumeReminders: Bool {
        state.suppression.hasPausedReminders(at: wallDate, calendar: calendar)
    }

    func send(_ action: UserAction) {
        dispatch(.user(action))
    }

    func updatePreferences(_ incomingPreferences: AppPreferences) {
        let preferences = Self.normalizedPreferences(incomingPreferences)
        if preferences == state.preferences,
           pendingPreferenceCommit == nil || pendingPreferenceCommit == preferences {
            return
        }

        dispatch(.user(.previewPreferences(preferences)))
        schedulePreferenceCommit(preferences)
    }

    func flushPendingPreferenceChanges() {
        preferenceCommitTask?.cancel()
        preferenceCommitTask = nil

        guard let preferences = pendingPreferenceCommit else {
            return
        }

        pendingPreferenceCommit = nil
        commitPreferencesIfNeeded(preferences)
    }

    private func schedulePreferenceCommit(_ preferences: AppPreferences) {
        pendingPreferenceCommit = preferences
        preferenceCommitTask?.cancel()
        preferenceCommitTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 750_000_000)
            guard !Task.isCancelled else {
                return
            }
            await MainActor.run {
                self?.flushPendingPreferenceChanges()
            }
        }
    }

    private func commitPreferencesIfNeeded(_ preferences: AppPreferences) {
        guard preferences != lastCommittedPreferences else {
            return
        }

        dispatch(.user(.commitPreferences(preferences)))
        lastCommittedPreferences = preferences
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        var preferences = state.preferences
        preferences.launchAtLogin = enabled
        LaunchAtLoginService.setEnabled(enabled)
        updatePreferences(preferences)
    }

    func setNotificationsEnabled(_ enabled: Bool) {
        var preferences = state.preferences
        if enabled {
            guard notificationClient.isAvailable else {
                preferences.notificationsEnabled = false
                updatePreferences(preferences)
                showNotificationUnavailable()
                return
            }

            preferences.notificationsEnabled = true
            notificationClient.requestAuthorizationIfNeeded { [weak self] settings in
                self?.notificationSettings = settings
            }
        } else {
            preferences.notificationsEnabled = false
            refreshNotificationSettings()
        }
        updatePreferences(preferences)
    }

    func previewSound(named soundName: String? = nil) {
        let name = AppSoundCatalog.normalizedName(soundName ?? state.preferences.eyeBreakStartSoundName, fallback: AppSoundCatalog.breakStartDefault)
        soundPlayer.play(name: name, volume: state.preferences.soundVolume)
    }

    var dataDirectoryPath: String {
        dataPaths.applicationSupportDirectory.path
    }

    var logsDirectoryPath: String {
        dataPaths.logsDirectory.path
    }

    var summariesDirectoryPath: String {
        dataPaths.summariesDirectory.path
    }

    var currentMonthJournalPath: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM"
        let monthKey = formatter.string(from: Date())
        return dataPaths.journalsDirectory
            .appendingPathComponent("\(monthKey).md")
            .path
    }

    var currentMonthJournalExists: Bool {
        FileManager.default.fileExists(atPath: currentMonthJournalPath)
    }

    func setSettingsLanguage(_ language: SettingsLanguage) {
        guard appSettings.language != language else {
            return
        }

        var settings = appSettings
        settings.language = language
        appSettings = settings
        appSettingsStore.save(settings)
        settingsWindowController.updateTitles(language)
        refreshChrome()
    }

    func setAppearance(_ mode: AppearanceMode) {
        guard appSettings.appearance != mode else {
            return
        }

        var settings = appSettings
        settings.appearance = mode
        appSettings = settings
        appSettingsStore.save(settings)
        applyAppearanceAcrossWindows()
    }

    func setFontScale(_ scale: FontScale) {
        guard appSettings.fontScale != scale else {
            return
        }

        var settings = appSettings
        settings.fontScale = scale
        appSettings = settings
        AppFont.scale = scale.multiplier
        appSettingsStore.save(settings)
    }

    func setAccentPalette(_ palette: AccentPalette) {
        guard appSettings.accentPalette != palette else {
            return
        }

        var settings = appSettings
        settings.accentPalette = palette
        appSettings = settings
        AppPalette.current = palette
        appSettingsStore.save(settings)
    }

    func setDensity(_ density: AppDensity) {
        guard appSettings.density != density else {
            return
        }

        var settings = appSettings
        settings.density = density
        appSettings = settings
        AppDensityProfile.current = density
        appSettingsStore.save(settings)
    }

    func setEyeCareFilterEnabled(_ enabled: Bool) {
        var preferences = state.preferences
        preferences.eyeCareFilterEnabled = enabled
        updatePreferences(preferences)
        eyeCareFilterController.update(enabled: enabled, strength: preferences.eyeCareFilterStrength)
    }

    func setEyeCareFilterStrength(_ strength: Double) {
        var preferences = state.preferences
        preferences.eyeCareFilterStrength = strength
        updatePreferences(preferences)
        if preferences.eyeCareFilterEnabled {
            eyeCareFilterController.update(enabled: true, strength: strength)
        }
    }

    /// 按 preferences 同步护眼滤镜显示状态。
    private func applyEyeCareFilter() {
        eyeCareFilterController.update(
            enabled: state.preferences.eyeCareFilterEnabled,
            strength: state.preferences.eyeCareFilterStrength
        )
    }

    /// 将外观相关全局值（字号、强调色、密度）同步到当前 `appSettings`。
    private func syncAppearanceGlobals() {
        AppFont.scale = appSettings.fontScale.multiplier
        AppPalette.current = appSettings.accentPalette
        AppDensityProfile.current = appSettings.density
    }

    /// 将外观模式应用到设置、回顾、菜单栏弹窗和眼休遮罩。
    private func applyAppearanceAcrossWindows() {
        let mode = appSettings.appearance
        settingsWindowController.applyAppearance(mode)
        statusItemController.applyAppearance(mode)
        eyeBreakOverlayWindowController.applyAppearance(mode)
    }

    private func handleSystemAppearanceChange() {
        guard appSettings.appearance == .system else {
            return
        }
        applyAppearanceAcrossWindows()
        // 系统外观变化不会改变 appSettings，手动通知 SwiftUI 重新解析
        // preferredColorScheme（其依赖的系统外观已变）。
        objectWillChange.send()
    }

    func showSettings() {
        settingsWindowController.show(coordinator: self)
    }

    func showWeeklyReview() {
        settingsWindowController.showWeeklyReview(coordinator: self)
    }

    func showAbout() {
        let panelOptions: [NSApplication.AboutPanelOptionKey: Any] = [
            .applicationName: "XG Focus",
            .applicationVersion: appVersionString,
            .version: appBuildString,
            .credits: aboutCredits
        ]

        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: panelOptions)
    }

    func chooseDataDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = dataPaths.applicationSupportDirectory
        panel.title = appSettings.language == .english ? "Choose Data Folder" : "选择数据存储文件夹"
        panel.message = appSettings.language == .english
            ? "XG Focus will create Logs, Journals, and Summaries folders inside the selected folder."
            : "XG Focus 会在所选文件夹内创建 Logs、Journals 和 Summaries 子目录。"
        panel.prompt = appSettings.language == .english ? "Use Folder" : "使用此文件夹"

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        updateDataDirectory(url, usesDefaultDirectory: false)
    }

    func resetDataDirectoryToDefault() {
        updateDataDirectory(AppPaths.defaultApplicationSupportDirectory, usesDefaultDirectory: true)
    }

    func openDataDirectory() {
        try? dataPaths.ensureBaseDirectories()
        NSWorkspace.shared.activateFileViewerSelecting([dataPaths.applicationSupportDirectory])
    }

    func openLogsDirectory() {
        try? dataPaths.ensureBaseDirectories()
        NSWorkspace.shared.activateFileViewerSelecting([dataPaths.logsDirectory])
    }

    func openSummariesDirectory() {
        try? dataPaths.ensureBaseDirectories()
        NSWorkspace.shared.activateFileViewerSelecting([dataPaths.summariesDirectory])
    }

    func regenerateCurrentMonthJournal() async {
        await refreshSummaryAndJournal(for: Date()).value
    }

    func openJournalFile(at path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func loadWeeklyRhythm() async -> WeeklyRhythm {
        // A new transition can enqueue another write while the previous one finishes.
        while let write = pendingDataWrite { await write.value }
        return await eventStore.loadWeeklyRhythm(endingAt: Date(), calendar: calendar, paths: dataPaths)
    }

    // EventStore already isolates file reads and aggregation from the main actor.
    func loadRecentSummaries(dayCount: Int) async -> [DailySummary] {
        await eventStore.loadDailySummaries(endingAt: Date(), dayCount: dayCount, calendar: calendar, paths: dataPaths)
    }

    func loadSummaries(forYear year: Int) async -> [String: DailySummary] {
        await eventStore.loadSummaries(forYear: year, calendar: calendar, paths: dataPaths)
    }

    func loadSummaries(forMonth month: Int, ofYear year: Int) async -> [String: DailySummary] {
        await eventStore.loadSummaries(forMonth: month, ofYear: year, calendar: calendar, paths: dataPaths)
    }

    func quit() {
        NSApp.terminate(nil)
    }

    private func updateDataDirectory(_ url: URL, usesDefaultDirectory: Bool) {
        flushPendingPreferenceChanges()
        Task {
            // Do not copy an event log while the previous directory is still receiving writes.
            while let write = pendingDataWrite { await write.value }
            switchDataDirectory(url, usesDefaultDirectory: usesDefaultDirectory)
        }
    }

    private func switchDataDirectory(_ url: URL, usesDefaultDirectory: Bool) {
        let newPaths = AppPaths(applicationSupportDirectory: url)

        do {
            stateStore.save(state, now: Self.makeInstant(), wallDate: Date(), paths: dataPaths)
            try copyExistingDataIfNeeded(to: newPaths)

            var settings = appSettings
            settings.customDataDirectoryPath = usesDefaultDirectory ? nil : newPaths.applicationSupportDirectory.path
            appSettings = settings
            dataPaths = newPaths
            todaySummary = DailySummary(dayKey: WorkHoursPolicy.dayKey(Date(), calendar: calendar))
            appSettingsStore.save(settings)
            stateStore.save(state, now: Self.makeInstant(), wallDate: Date(), paths: dataPaths)
            refreshSummaryAndJournal(for: Date())
        } catch {
            showDataDirectoryError(error)
        }
    }

    private func copyExistingDataIfNeeded(to newPaths: AppPaths) throws {
        let oldRoot = dataPaths.applicationSupportDirectory.resolvingSymlinksInPath()
        let newRoot = newPaths.applicationSupportDirectory.resolvingSymlinksInPath()

        if oldRoot.path == newRoot.path {
            try newPaths.ensureBaseDirectories()
            return
        }

        if isDescendant(newRoot, of: oldRoot) {
            throw dataDirectoryError(
                chinese: "新的数据目录不能放在当前数据目录内部，请选择另一个文件夹。",
                english: "The new data folder cannot be inside the current data folder. Choose another folder."
            )
        }

        guard try stateStore.canUseSnapshotLocation(paths: newPaths) else {
            throw dataDirectoryError(
                chinese: "这个文件夹中的 state.json 无法识别为 XG Focus 快照。请另选一个文件夹，以免覆盖已有数据。",
                english: "This folder has a state.json file that XG Focus cannot recognize. Choose another folder to keep the existing file safe."
            )
        }
        try dataPaths.copyExistingData(to: newPaths)
    }

    private func isDescendant(_ child: URL, of parent: URL) -> Bool {
        let childComponents = child.standardizedFileURL.pathComponents
        let parentComponents = parent.standardizedFileURL.pathComponents
        return childComponents.count > parentComponents.count
            && childComponents.prefix(parentComponents.count).elementsEqual(parentComponents)
    }

    private func dataDirectoryError(chinese: String, english: String) -> NSError {
        NSError(
            domain: "XGFocus.DataDirectory",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: appSettings.language == .english ? english : chinese]
        )
    }

    private func showDataDirectoryError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = appSettings.language == .english ? "Could Not Change Data Folder" : "无法切换数据目录"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }

    private func showNotificationUnavailable() {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = appSettings.language == .english ? "Notifications Need an App Bundle" : "系统通知需要 App Bundle"
        alert.informativeText = appSettings.language == .english
            ? "macOS UserNotifications is unavailable when XG Focus is launched with swift run. Run the built .app from Xcode or Finder to test notifications."
            : "通过 swift run 启动时，macOS UserNotifications 不可用。请从 Xcode 或 Finder 运行构建出的 .app 来测试系统通知。"
        alert.runModal()
    }

    var appVersionString: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.4.1"
    }

    var appBuildString: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "5"
    }

    private var aboutCredits: NSAttributedString {
        NSAttributedString(string: appSettings.language == .english
            ? "A lightweight menu bar app for eye breaks and Pomodoro focus.\nData stays on this Mac."
            : "一款轻量菜单栏应用，用于眼休提醒和番茄钟专注。\n数据仅保存在本机。")
    }

    private func tick() {
        dispatch(.clock(.tick))
    }

    private func dispatch(_ event: AppEvent) {
        currentInstant = Self.makeInstant()
        wallDate = Date()
        let zoneChanged = calendar.timeZone != TimeZone.current
        if zoneChanged { calendar.timeZone = .current }
        let dayKey = WorkHoursPolicy.dayKey(wallDate, calendar: calendar)
        let dayChanged = todaySummary.dayKey != dayKey || zoneChanged
        if dayChanged { todaySummary = DailySummary(dayKey: dayKey) }
        let effects = AppReducer.reduce(
            state: &state, event: event, now: currentInstant, wallDate: wallDate, calendar: calendar
        )
        apply(effects, refreshDay: dayChanged, rebuildingScreens: event == .system(.screensChanged))
        refreshChrome()
    }

    private func apply(_ effects: [AppEffect], refreshDay: Bool, rebuildingScreens: Bool) {
        var pendingNotificationSoundCue: NotificationSoundCue?
        var events: [EventEnvelope] = []
        var journalDay: Date? = refreshDay ? wallDate : nil
        var shouldPersist = false

        for effect in effects {
            switch effect {
            case .updateStatusItem:
                break
            case .showOverlay(let request):
                if request.kind == .eyeBreak, state.preferences.eyeBreakOverlayEnabled {
                    eyeBreakOverlayWindowController.show(request: request, coordinator: self)
                } else {
                    eyeBreakOverlayWindowController.dismiss()
                }
                if state.preferences.notificationsEnabled && !rebuildingScreens {
                    notificationClient.deliverOverlayNotification(
                        request,
                        language: appSettings.language,
                        soundName: pendingNotificationSoundCue?.soundName
                    )
                    pendingNotificationSoundCue = nil
                }
            case .showPreReminder(let request):
                if state.preferences.notificationsEnabled {
                    notificationClient.deliverPreReminderNotification(request, language: appSettings.language)
                }
            case .dismissOverlay:
                eyeBreakOverlayWindowController.dismiss()
            case .appendEvent(let event):
                events.append(event)
                if let cue = notificationSoundCueIfNeeded(for: event) {
                    if shouldRouteSoundThroughSystemNotifications {
                        pendingNotificationSoundCue = cue
                    } else {
                        soundPlayer.play(name: cue.soundName, volume: state.preferences.soundVolume)
                    }
                }
            case .persistState:
                shouldPersist = true
            case .regenerateJournal(let date):
                journalDay = date
            }
        }

        if shouldPersist { settingsStore.save(state.preferences) }
        let checkpointDue = state.pomodoro.runState == .running && currentInstant >= lastCheckpoint.adding(seconds: 30)
        if shouldPersist || checkpointDue {
            stateStore.save(state, now: currentInstant, wallDate: wallDate, paths: dataPaths)
            lastCheckpoint = currentInstant
        }
        if let date = journalDay ?? events.last?.occurredAt {
            refreshSummaryAndJournal(for: date, appending: events)
        }
        if let pendingNotificationSoundCue {
            notificationClient.deliverSoundCue(pendingNotificationSoundCue)
        }
    }

    private func refreshChrome() {
        statusItemController.update(snapshot: displaySnapshot)
    }

    private var shouldRouteSoundThroughSystemNotifications: Bool {
        state.preferences.respectSystemFocus
    }

    private func notificationSoundCueIfNeeded(for event: EventEnvelope) -> NotificationSoundCue? {
        guard shouldPlayAudibleCue() else {
            return nil
        }

        let soundName: String?
        let title: String
        let body: String
        switch event.kind {
        case .eyeBreakDue:
            soundName = AppSoundCatalog.normalizedBreakStartName(state.preferences.eyeBreakStartSoundName)
            title = appSettings.language == .english ? "Time to rest your eyes" : "该休息眼睛了"
            body = appSettings.language == .english ? "Look away for a short break" : "看向 6 米外，放松眼睛"
        case .pomodoroStarted:
            soundName = AppSoundCatalog.normalizedFocusStartName(state.preferences.focusStartSoundName)
            title = appSettings.language == .english ? "Focus started" : "专注开始"
            body = appSettings.language == .english ? "Stay with this session" : "进入本轮专注"
        case .pomodoroFocusCompleted:
            soundName = AppSoundCatalog.normalizedFocusCompleteName(state.preferences.focusCompleteSoundName)
            title = appSettings.language == .english ? "Focus complete" : "专注完成"
            body = appSettings.language == .english ? "Break started" : "休息阶段已开始"
        case .pomodoroBreakCompleted:
            soundName = AppSoundCatalog.normalizedBreakCompleteName(state.preferences.breakCompleteSoundName)
            title = appSettings.language == .english ? "Break complete" : "休息完成"
            body = appSettings.language == .english ? "Ready for the next focus" : "可以开始下一轮专注"
        default:
            soundName = nil
            title = ""
            body = ""
        }

        return soundName.map { NotificationSoundCue(soundName: $0, title: title, body: body) }
    }

    private func shouldPlayAudibleCue() -> Bool {
        let preferences = state.preferences
        guard preferences.soundEnabled else {
            return false
        }
        if preferences.respectSystemFocus, !preferences.notificationsEnabled {
            return false
        }
        if preferences.respectSystemFocus, !notificationSettings.allowsAudibleAppCue {
            return false
        }
        guard !state.suppression.isPresentationModeActive(at: Date()) else {
            return false
        }
        guard !(preferences.reduceFullscreenInterruptions && state.suppression.isFullscreenActive) else {
            return false
        }
        guard WorkHoursPolicy.isInsideWorkHours(Date(), calendar: calendar, preferences: preferences) else {
            return false
        }
        return true
    }

    private func refreshNotificationSettings() {
        notificationClient.refreshSettings { [weak self] settings in
            self?.notificationSettings = settings
        }
    }

    private static func makeInstant() -> AppInstant {
        AppInstant(milliseconds: Int64(ProcessInfo.processInfo.systemUptime * 1_000))
    }

    private static func normalizedPreferences(_ preferences: AppPreferences) -> AppPreferences {
        var normalized = preferences
        normalized.dailyPomodoroGoal = min(24, max(1, preferences.dailyPomodoroGoal))
        normalized.eyeBreakStartSoundName = AppSoundCatalog.normalizedBreakStartName(preferences.eyeBreakStartSoundName)
        normalized.focusStartSoundName = AppSoundCatalog.normalizedFocusStartName(preferences.focusStartSoundName)
        normalized.focusCompleteSoundName = AppSoundCatalog.normalizedFocusCompleteName(preferences.focusCompleteSoundName)
        normalized.breakCompleteSoundName = AppSoundCatalog.normalizedBreakCompleteName(preferences.breakCompleteSoundName)
        return normalized
    }

    /// Each transition writes all its events in order and rebuilds derived files once.
    @discardableResult
    private func refreshSummaryAndJournal(for date: Date, appending events: [EventEnvelope] = []) -> Task<Void, Never> {
        let preferences = state.preferences
        let calendar = calendar
        let paths = dataPaths
        let previous = pendingDataWrite
        let writeID = UUID()
        dataWriteID = writeID
        let task = Task { [eventStore, weak self] in
            await previous?.value
            defer {
                if self?.dataWriteID == writeID {
                    self?.pendingDataWrite = nil
                }
            }
            do {
                let summary = try await eventStore.regenerateJournal(
                    for: date, preferences: preferences, calendar: calendar, paths: paths, appending: events
                )
                guard let self, self.dataPaths == paths, self.calendar == calendar,
                      self.todaySummary.dayKey == summary.dayKey else { return }
                if self.todaySummary != summary { self.todaySummary = summary }
                self.dataError = nil
            } catch {
                guard let self, self.dataPaths == paths else { return }
                self.dataError = error.localizedDescription
            }
        }
        pendingDataWrite = task
        return task
    }

    private func runUIDiagnosticsIfRequested() {
        guard let diagnosticDataRoot else { return }

        Task { @MainActor in
            var failures: [String] = []
            print("XG Focus UI diagnostics started")

            if !statusItemController.isInstalledForDiagnostics {
                failures.append("status item button was not installed")
            }

            var diagnosticPreferences = state.preferences
            diagnosticPreferences.eyeBreakEnabled = true
            diagnosticPreferences.eyeBreakOverlayEnabled = true
            diagnosticPreferences.notificationsEnabled = false
            diagnosticPreferences.workHoursEnabled = false
            diagnosticPreferences.reduceFullscreenInterruptions = false
            diagnosticPreferences.eyeCareFilterStrength = 0.18
            updatePreferences(diagnosticPreferences)
            setEyeCareFilterEnabled(true)
            try? await Task.sleep(nanoseconds: 250_000_000)

            showSettings()
            try? await Task.sleep(nanoseconds: 500_000_000)
            if !settingsWindowController.isWindowVisibleForDiagnostics {
                failures.append("settings window did not become visible")
            }
            if !settingsWindowController.checkInitialFocusForDiagnostics() {
                failures.append("settings should open without selecting a control and allow keyboard navigation")
            }

            let expectedPanels = max(1, NSScreen.screens.count)
            if eyeCareFilterController.visiblePanelCountForDiagnostics < expectedPanels {
                failures.append("eye care filter did not create panels for active screens")
            }

            setEyeCareFilterEnabled(false)
            try? await Task.sleep(nanoseconds: 250_000_000)
            if eyeCareFilterController.visiblePanelCountForDiagnostics != 0 {
                failures.append("eye care filter did not hide after disabling")
            }

            if !(await statusItemController.checkPopoverForDiagnostics()) {
                failures.append("menu bar panel failed its visibility, layout or keyboard focus check")
            }
            if alignedFocusSeconds == nil {
                failures.append("no eye-break-aligned focus available with the default schedule")
            }
            send(.focusUntilEyeBreak)
            if focusEyeBreak != .combinedWithBreak || estimatedFocusEnd == nil {
                failures.append("focus did not align with the scheduled eye break")
            }
            if !(await statusItemController.checkPopoverForDiagnostics()) {
                failures.append("combined break panel failed its layout or keyboard focus check")
            }
            send(.resetPomodoro)
            send(.startFocusOnce(minutes: 45))
            if case .duringFocus = focusEyeBreak {
                print("Focus timing: next eye break is visible during a 45-minute session")
            } else {
                failures.append("expected an upcoming eye break during a longer focus")
            }
            send(.resetPomodoro)
            send(.requestEyeBreakNow)
            try? await Task.sleep(for: .milliseconds(1150))
            if statusItemController.performFocusShortcut() {
                failures.append("a focus shortcut interrupted an eye break")
            }
            if displaySnapshot.mode != .eyeBreak || displaySnapshot.primaryAction != .completeEyeBreak {
                failures.append("active eye break did not take over menu controls")
            }
            if state.presentation.activeOverlay != .eyeBreak {
                failures.append("manual eye break did not enter active eye-break state")
            }
            if eyeBreakOverlayWindowController.visiblePanelCountForDiagnostics < expectedPanels {
                failures.append("eye-break overlay did not create panels for active screens")
            }

            send(.snoozeEyeBreak)
            try? await Task.sleep(nanoseconds: 250_000_000)
            if state.presentation.activeOverlay != nil {
                failures.append("snooze did not clear active eye-break state")
            }
            if eyeBreakOverlayWindowController.visiblePanelCountForDiagnostics != 0 {
                failures.append("eye-break overlay did not dismiss after snooze")
            }

            statusItemController.performFocusShortcut()
            statusItemController.performFocusShortcut()
            setSettingsLanguage(.english)
            setFontScale(.comfortable)
            if displaySnapshot.label(in: appSettings.language) != "Focus paused"
                || displaySnapshot.primaryAction != .resumePomodoro {
                failures.append("paused focus was not labeled correctly")
            }
            if !(await statusItemController.checkPopoverForDiagnostics()) {
                failures.append("English panel failed its layout or keyboard focus check at the largest font size")
            }
            statusItemController.performFocusShortcut()
            if state.pomodoro.runState != .running || state.pomodoro.phase != .focus {
                failures.append("pomodoro did not survive start/pause/resume diagnostics")
            }

            send(.skipPomodoroPhase)
            try? await Task.sleep(nanoseconds: 250_000_000)
            if !state.pomodoro.isBreak {
                failures.append("skip from focus did not enter a pomodoro break")
            }
            send(.endPomodoroBreak)

            flushPendingPreferenceChanges()
            await pendingDataWrite?.value
            if todaySummary.focusSessionsCompleted != 0 || todaySummary.focusMinutes != 0 {
                failures.append("skipping a focus phase counted towards the daily goal")
            }

            // Exercise the queued JSONL write and review read in the isolated diagnostics directory.
            let now = Date()
            let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
            refreshSummaryAndJournal(for: now, appending: [
                EventEnvelope(
                    occurredAt: yesterday, timeZoneIdentifier: calendar.timeZone.identifier,
                    kind: .pomodoroFocusCompleted(.init(durationSeconds: 900, sessionID: UUID())), source: .system
                ),
                EventEnvelope(
                    occurredAt: now, timeZoneIdentifier: calendar.timeZone.identifier,
                    kind: .eyeBreakCompleted(.init(durationSeconds: 20, trigger: "manual")), source: .system
                )
            ])
            let rhythm = await loadWeeklyRhythm()
            if rhythm.days.count != 7 || rhythm.hours.count != 24 || rhythm.activeDays != 2
                || rhythm.totals.focusSessionsCompleted != 1 || rhythm.totals.focusMinutes != 15
                || rhythm.totals.eyeBreaksCompleted != 1 {
                failures.append("weekly review did not reflect the isolated focus and eye-break events")
            }

            showWeeklyReview()
            try? await Task.sleep(for: .milliseconds(250))
            if !settingsWindowController.isWindowVisibleForDiagnostics
                || settingsWindowController.visibleReviewTitleForDiagnostics != "7-day review"
                || NSApp.activationPolicy() != .regular {
                failures.append("weekly review and settings did not open together")
            }
            setSettingsLanguage(.chinese)
            settingsWindowController.closeSettingsForDiagnostics()
            if settingsWindowController.visibleReviewTitleForDiagnostics != "7 天回顾"
                || NSApp.activationPolicy() != .regular {
                failures.append("weekly review did not remain active and localized after settings closed")
            }
            let availability = await OnDeviceReview().availability(language: .chinese)
            print("On-device review availability (Chinese): \(availability)")

            let paths = dataPaths
            let logFiles = ((try? FileManager.default.contentsOfDirectory(at: paths.logsDirectory, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == "jsonl" }
            let journalFiles = ((try? FileManager.default.contentsOfDirectory(at: paths.journalsDirectory, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == "md" }
            let summaryFiles = ((try? FileManager.default.contentsOfDirectory(at: paths.summariesDirectory, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == "json" }
            if logFiles.isEmpty {
                failures.append("no JSONL event log was written")
            }
            if journalFiles.isEmpty {
                failures.append("no Markdown journal was written")
            }
            if summaryFiles.isEmpty {
                failures.append("no summary cache was written")
            }

            timer?.invalidate()
            idleMonitor?.stop()
            workspaceEventMonitor?.stop()
            eyeBreakOverlayWindowController.dismiss()
            eyeCareFilterController.hide()
            settingsWindowController.closeForDiagnostics()
            if NSApp.activationPolicy() != .accessory {
                failures.append("closing the last window did not restore menu-bar-only mode")
            }
            await pendingDataWrite?.value
            try? FileManager.default.removeItem(at: diagnosticDataRoot)

            if failures.isEmpty {
                print("XG Focus UI diagnostics passed")
                Darwin.exit(0)
            } else {
                for failure in failures {
                    fputs("XG Focus UI diagnostics failure: \(failure)\n", stderr)
                }
                Darwin.exit(1)
            }
        }
    }
}

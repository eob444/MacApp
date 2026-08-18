import Foundation
import Combine
import AppKit
import UserNotifications
import SwiftUI

// MARK: - Session model
struct TimerSession: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var totalSeconds: Int

    static let defaults: [TimerSession] = [
        TimerSession(name: "Focus", totalSeconds: 25 * 60),
        TimerSession(name: "Short Break", totalSeconds: 5 * 60),
        TimerSession(name: "Long Break", totalSeconds: 15 * 60),
        TimerSession(name: "Quick", totalSeconds: 3 * 60)
    ]
}

// MARK: - History entry
struct HistoryEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var date: Date
    var durationSeconds: Int
    var sessionName: String?
    var wasStopwatch: Bool

    var durationLabel: String {
        TimerManager.format(durationSeconds)
    }
}

// MARK: - Preset
struct TimePreset: Identifiable {
    let id = UUID()
    let label: String
    let seconds: Int

    static let all: [TimePreset] = [
        TimePreset(label: "1m", seconds: 60),
        TimePreset(label: "3m", seconds: 3 * 60),
        TimePreset(label: "5m", seconds: 5 * 60),
        TimePreset(label: "10m", seconds: 10 * 60),
        TimePreset(label: "15m", seconds: 15 * 60),
        TimePreset(label: "25m", seconds: 25 * 60),
        TimePreset(label: "45m", seconds: 45 * 60),
        TimePreset(label: "60m", seconds: 60 * 60)
    ]
}

// MARK: - Appearance
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case system, blue, purple, pink, red, orange, yellow, green, teal
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    var color: Color {
        switch self {
        case .system: return .blue
        case .blue: return .blue
        case .purple: return .purple
        case .pink: return .pink
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .teal: return Color(red: 0.0, green: 0.7, blue: 0.7)
        }
    }

    var nsColor: NSColor {
        switch self {
        case .system: return .controlAccentColor
        case .blue: return .systemBlue
        case .purple: return .systemPurple
        case .pink: return .systemPink
        case .red: return .systemRed
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .green: return .systemGreen
        case .teal: return NSColor(calibratedRed: 0.0, green: 0.7, blue: 0.7, alpha: 1)
        }
    }
}

// MARK: - Shared timer engine
final class TimerManager: ObservableObject {
    static let shared = TimerManager()

    // Active countdown / stopwatch
    @Published var totalSeconds: Int = 5 * 60
    @Published var remainingSeconds: Int = 5 * 60
    @Published var elapsedSeconds: Int = 0          // stopwatch
    @Published var isStopwatch = false
    @Published var isRunning = false
    @Published var isFinished = false
    @Published var pulse = false

    // Pickers
    @Published var selectedHours: Int = 0
    @Published var selectedMinutes: Int = 5
    @Published var selectedSeconds: Int = 0

    // UI
    @Published var isCompact = false
    @Published var showSettings = false
    @Published var isFloating = true
    @Published var isTransparent = true
    @Published var opacity: Double = 0.92
    @Published var windowVisible = true

    // Appearance
    @Published var appearance: AppAppearance = .system
    @Published var accent: AccentChoice = .system

    // Sessions
    @Published var sessions: [TimerSession] = TimerSession.defaults
    @Published var activeSessionId: UUID?

    // History / stats
    @Published var history: [HistoryEntry] = []
    @Published var showHistory = false

    // Finish feedback
    @Published var repeatAlert = true
    private var alertRepeatTimer: Timer?
    private var alertSoundCount = 0

    private var timerCancellable: AnyCancellable?
    private var dockProgressView: DockProgressView?
    private let sessionsKey = "MacTimerApp.sessions"
    private let historyKey = "MacTimerApp.history"

    private init() {
        loadPersisted()
        // Dock tile + notifications must wait until NSApp is ready
        // (see AppDelegate.applicationDidFinishLaunching)
    }

    // MARK: - Display helpers

    /// Value shown on digital display / menu bar
    var displaySeconds: Int {
        isStopwatch ? elapsedSeconds : remainingSeconds
    }

    var timeString: String {
        Self.format(displaySeconds)
    }

    var menuBarTitle: String {
        if isFinished { return "⏰ Done" }
        if isStopwatch {
            if isRunning || elapsedSeconds > 0 {
                return "⏱ \(Self.format(elapsedSeconds))"
            }
            return "⏱ SW"
        }
        if isRunning || remainingSeconds != totalSeconds {
            return "⏱ \(Self.format(remainingSeconds))"
        }
        return "⏱"
    }

    var progressFraction: Double {
        if isStopwatch { return 0 }
        guard totalSeconds > 0 else { return 0 }
        return Double(remainingSeconds) / Double(totalSeconds)
    }

    static func format(_ total: Int) -> String {
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    // MARK: - Mode

    func setStopwatchMode(_ on: Bool) {
        guard !isRunning else { return }
        isStopwatch = on
        isFinished = false
        pulse = false
        stopAlertRepeat()
        if on {
            elapsedSeconds = 0
        } else {
            remainingSeconds = totalSeconds
            syncPickersFromTotal()
        }
        updateDockTile()
        persistSettings()
    }

    // MARK: - Duration

    func applyPreset(_ seconds: Int) {
        guard !isRunning, !isStopwatch else { return }
        setDuration(seconds)
    }

    func setDuration(_ seconds: Int) {
        let clamped = max(0, min(seconds, 23 * 3600 + 59 * 60 + 59))
        totalSeconds = clamped
        remainingSeconds = clamped
        syncPickersFromTotal()
        isFinished = false
        pulse = false
        stopAlertRepeat()
        updateDockTile()
    }

    func updateTotalFromPickers() {
        guard !isStopwatch else { return }
        totalSeconds = selectedHours * 3600 + selectedMinutes * 60 + selectedSeconds
        remainingSeconds = totalSeconds
        updateDockTile()
    }

    func adjustByScroll(delta: CGFloat) {
        guard !isRunning else { return }
        if isStopwatch { return }
        let step = delta > 0 ? 1 : -1
        setDuration(totalSeconds + step)
    }

    private func syncPickersFromTotal() {
        selectedHours = totalSeconds / 3600
        selectedMinutes = (totalSeconds % 3600) / 60
        selectedSeconds = totalSeconds % 60
    }

    // MARK: - Sessions

    func selectSession(_ session: TimerSession) {
        guard !isRunning else { return }
        if isStopwatch { setStopwatchMode(false) }
        activeSessionId = session.id
        setDuration(session.totalSeconds)
    }

    func addSession(name: String, seconds: Int) {
        let s = TimerSession(name: name.isEmpty ? "Timer" : name, totalSeconds: max(1, seconds))
        sessions.append(s)
        saveSessions()
    }

    func deleteSession(_ session: TimerSession) {
        sessions.removeAll { $0.id == session.id }
        if activeSessionId == session.id { activeSessionId = nil }
        saveSessions()
    }

    func renameSession(_ session: TimerSession, to name: String) {
        guard let i = sessions.firstIndex(where: { $0.id == session.id }) else { return }
        sessions[i].name = name.isEmpty ? sessions[i].name : name
        saveSessions()
    }

    // MARK: - Run control

    func toggleStartPause() {
        if isRunning { stopTimer() }
        else { startTimer() }
    }

    func startTimer() {
        if isStopwatch {
            isRunning = true
            isFinished = false
            pulse = false
            stopAlertRepeat()
            timerCancellable?.cancel()
            timerCancellable = Timer.publish(every: 1.0, on: .main, in: .common)
                .autoconnect()
                .sink { [weak self] _ in self?.tick() }
            updateDockTile()
            return
        }

        guard remainingSeconds > 0 else { return }
        isRunning = true
        isFinished = false
        pulse = false
        stopAlertRepeat()
        timerCancellable?.cancel()
        timerCancellable = Timer.publish(every: 1.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.tick() }
        updateDockTile()
    }

    func stopTimer() {
        isRunning = false
        timerCancellable?.cancel()
        timerCancellable = nil
        updateDockTile()
    }

    func resetTimer() {
        // If stopwatch had time, log it before clearing
        if isStopwatch && elapsedSeconds > 0 {
            recordHistory(
                durationSeconds: elapsedSeconds,
                sessionName: "Stopwatch",
                wasStopwatch: true
            )
        }
        stopTimer()
        isFinished = false
        pulse = false
        stopAlertRepeat()
        if isStopwatch {
            elapsedSeconds = 0
        } else {
            remainingSeconds = totalSeconds
            syncPickersFromTotal()
        }
        updateDockTile()
    }

    private func tick() {
        if isStopwatch {
            elapsedSeconds += 1
            // Cap at 24h display
            if elapsedSeconds >= 24 * 3600 {
                stopTimer()
            }
            updateDockTile()
            return
        }

        if remainingSeconds > 0 {
            remainingSeconds -= 1
            updateDockTile()
            if remainingSeconds == 0 { finishTimer() }
        }
    }

    private func finishTimer() {
        stopTimer()
        isFinished = true
        pulse = true
        recordHistory(
            durationSeconds: totalSeconds,
            sessionName: activeSessionName,
            wasStopwatch: false
        )
        playFinishSound()
        postNotification()
        if repeatAlert { startAlertRepeat() }
        NSApp.activate(ignoringOtherApps: true)
        updateDockTile()
    }

    /// Call when user stops a stopwatch run to log it (optional manual log).
    func logStopwatchIfNeeded() {
        guard isStopwatch, elapsedSeconds > 0 else { return }
        recordHistory(
            durationSeconds: elapsedSeconds,
            sessionName: "Stopwatch",
            wasStopwatch: true
        )
    }

    private func recordHistory(durationSeconds: Int, sessionName: String?, wasStopwatch: Bool) {
        guard durationSeconds > 0 else { return }
        let entry = HistoryEntry(
            date: Date(),
            durationSeconds: durationSeconds,
            sessionName: sessionName,
            wasStopwatch: wasStopwatch
        )
        history.insert(entry, at: 0)
        // Keep last 200 entries
        if history.count > 200 {
            history = Array(history.prefix(200))
        }
        saveHistory()
    }

    func clearHistory() {
        history = []
        saveHistory()
    }

    // MARK: - Stats

    var todayEntries: [HistoryEntry] {
        history.filter { Calendar.current.isDateInToday($0.date) }
    }

    var todayCompletedCount: Int { todayEntries.count }

    var todayTotalSeconds: Int {
        todayEntries.reduce(0) { $0 + $1.durationSeconds }
    }

    var weekEntries: [HistoryEntry] {
        let cal = Calendar.current
        guard let weekAgo = cal.date(byAdding: .day, value: -7, to: Date()) else { return [] }
        return history.filter { $0.date >= weekAgo }
    }

    var weekTotalSeconds: Int {
        weekEntries.reduce(0) { $0 + $1.durationSeconds }
    }

    var allTimeTotalSeconds: Int {
        history.reduce(0) { $0 + $1.durationSeconds }
    }

    /// Group today's sessions by name for a quick summary line
    var todaySummaryByName: [(name: String, count: Int, seconds: Int)] {
        var map: [String: (count: Int, seconds: Int)] = [:]
        for e in todayEntries {
            let name = e.sessionName ?? (e.wasStopwatch ? "Stopwatch" : "Timer")
            let cur = map[name] ?? (0, 0)
            map[name] = (cur.count + 1, cur.seconds + e.durationSeconds)
        }
        return map.map { (name: $0.key, count: $0.value.count, seconds: $0.value.seconds) }
            .sorted { $0.seconds > $1.seconds }
    }

    // MARK: - Sound & notifications

    private func playFinishSound() {
        NSSound(named: "Glass")?.play()
        NSApp.requestUserAttention(.criticalRequest)
    }

    private func startAlertRepeat() {
        stopAlertRepeat()
        alertSoundCount = 0
        alertRepeatTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            guard let self = self, self.isFinished else {
                self?.stopAlertRepeat()
                return
            }
            self.alertSoundCount += 1
            NSSound(named: "Glass")?.play()
            if self.alertSoundCount >= 8 { self.stopAlertRepeat() }
        }
    }

    func stopAlertRepeat() {
        alertRepeatTimer?.invalidate()
        alertRepeatTimer = nil
        alertSoundCount = 0
    }

    func dismissFinished() {
        isFinished = false
        pulse = false
        stopAlertRepeat()
        updateDockTile()
    }

    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    private func postNotification() {
        let content = UNMutableNotificationContent()
        content.title = isStopwatch ? "Stopwatch stopped" : "Time's Up!"
        content.body = activeSessionName.map { "\($0) finished." } ?? "Your timer has finished."
        content.sound = .default
        content.categoryIdentifier = "TIMER_DONE"

        let request = UNNotificationRequest(
            identifier: "timer-done-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    private var activeSessionName: String? {
        sessions.first(where: { $0.id == activeSessionId })?.name
    }

    // MARK: - Dock progress

    /// Call from AppDelegate after NSApp is fully up.
    func setupDockTile() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard NSApp != nil else { return }
            if self.dockProgressView == nil {
                let view = DockProgressView(frame: NSRect(x: 0, y: 0, width: 128, height: 128))
                self.dockProgressView = view
                NSApp.dockTile.contentView = view
            }
            self.updateDockTile()
        }
    }

    func updateDockTile() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard NSApp != nil else { return }

            if self.dockProgressView == nil {
                // Not ready yet — skip quietly
                return
            }

            self.dockProgressView?.update(
                progress: self.progressFraction,
                isRunning: self.isRunning,
                isFinished: self.isFinished,
                isStopwatch: self.isStopwatch,
                label: self.dockBadgeText,
                accent: self.accent.nsColor
            )

            if self.isStopwatch {
                if self.elapsedSeconds > 0 {
                    NSApp.dockTile.badgeLabel = Self.format(self.elapsedSeconds)
                } else {
                    NSApp.dockTile.badgeLabel = nil
                }
            } else if self.isRunning || self.remainingSeconds != self.totalSeconds {
                if self.isFinished {
                    NSApp.dockTile.badgeLabel = "!"
                } else {
                    let mins = max(1, Int(ceil(Double(self.remainingSeconds) / 60.0)))
                    NSApp.dockTile.badgeLabel = "\(mins)"
                }
            } else {
                NSApp.dockTile.badgeLabel = nil
            }
            NSApp.dockTile.display()
        }
    }

    private var dockBadgeText: String {
        if isFinished { return "!" }
        if isStopwatch { return elapsedSeconds > 0 ? Self.format(elapsedSeconds) : "SW" }
        if totalSeconds <= 0 { return "" }
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        if remainingSeconds >= 3600 {
            return String(format: "%dh", remainingSeconds / 3600)
        }
        if remainingSeconds >= 60 {
            return "\(mins)m"
        }
        return "\(secs)s"
    }

    // MARK: - Appearance apply

    func applyAppearance() {
        DispatchQueue.main.async {
            switch self.appearance {
            case .system:
                NSApp.appearance = nil
            case .light:
                NSApp.appearance = NSAppearance(named: .aqua)
            case .dark:
                NSApp.appearance = NSAppearance(named: .darkAqua)
            }
        }
    }

    // MARK: - Window helpers

    func applyFloating(_ floating: Bool) {
        DispatchQueue.main.async {
            if let window = NSApplication.shared.windows.first(where: { $0.isVisible || $0.contentView != nil }) {
                window.level = floating ? .floating : .normal
            }
        }
    }

    func applyTransparency(_ transparent: Bool) {
        DispatchQueue.main.async {
            if let window = NSApplication.shared.windows.first {
                window.isOpaque = !transparent
                window.backgroundColor = transparent ? .clear : NSColor.windowBackgroundColor
            }
        }
    }

    func resizeWindow(compact: Bool) {
        DispatchQueue.main.async {
            guard let window = NSApplication.shared.windows.first else { return }
            let compactSize = NSSize(width: 220, height: 48)
            let fullSize = NSSize(width: 440, height: 760)
            if compact {
                window.minSize = compactSize
                window.maxSize = NSSize(width: 400, height: 80)
                let frame = window.frame
                let newOrigin = NSPoint(x: frame.origin.x, y: frame.origin.y + frame.size.height - compactSize.height)
                window.setFrame(NSRect(origin: newOrigin, size: compactSize), display: true, animate: true)
            } else {
                window.minSize = NSSize(width: 380, height: 520)
                window.maxSize = NSSize(width: 10000, height: 10000)
                let frame = window.frame
                let newOrigin = NSPoint(x: frame.origin.x, y: frame.origin.y + frame.size.height - fullSize.height)
                window.setFrame(NSRect(origin: newOrigin, size: fullSize), display: true, animate: true)
            }
            self.saveWindowFrame()
        }
    }

    func saveWindowFrame() {
        DispatchQueue.main.async {
            guard let window = NSApplication.shared.windows.first else { return }
            let f = window.frame
            UserDefaults.standard.set(f.origin.x, forKey: "winX")
            UserDefaults.standard.set(f.origin.y, forKey: "winY")
            UserDefaults.standard.set(f.size.width, forKey: "winW")
            UserDefaults.standard.set(f.size.height, forKey: "winH")
        }
    }

    func restoreWindowFrame() {
        DispatchQueue.main.async {
            guard let window = NSApplication.shared.windows.first else { return }
            let x = UserDefaults.standard.object(forKey: "winX") as? CGFloat
            let y = UserDefaults.standard.object(forKey: "winY") as? CGFloat
            let w = UserDefaults.standard.object(forKey: "winW") as? CGFloat
            let h = UserDefaults.standard.object(forKey: "winH") as? CGFloat
            if let x = x, let y = y, let w = w, let h = h, w > 50, h > 30 {
                window.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true)
            } else {
                window.setContentSize(NSSize(width: 440, height: 760))
                window.center()
            }
        }
    }

    func showMainWindow() {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            if let window = NSApplication.shared.windows.first {
                window.makeKeyAndOrderFront(nil)
                self.windowVisible = true
            }
        }
    }

    func hideMainWindow() {
        DispatchQueue.main.async {
            self.saveWindowFrame()
            NSApplication.shared.windows.first?.orderOut(nil)
            self.windowVisible = false
        }
    }

    func toggleMainWindow() {
        if windowVisible, NSApplication.shared.windows.first?.isVisible == true {
            hideMainWindow()
        } else {
            showMainWindow()
        }
    }

    // MARK: - Persistence

    private func saveSessions() {
        if let data = try? JSONEncoder().encode(sessions) {
            UserDefaults.standard.set(data, forKey: sessionsKey)
        }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    private func loadPersisted() {
        if let data = UserDefaults.standard.data(forKey: sessionsKey),
           let decoded = try? JSONDecoder().decode([TimerSession].self, from: data),
           !decoded.isEmpty {
            sessions = decoded
        }
        if let data = UserDefaults.standard.data(forKey: historyKey),
           let decoded = try? JSONDecoder().decode([HistoryEntry].self, from: data) {
            history = decoded
        }
        isFloating = UserDefaults.standard.object(forKey: "floating") as? Bool ?? true
        isTransparent = UserDefaults.standard.object(forKey: "transparent") as? Bool ?? true
        opacity = UserDefaults.standard.object(forKey: "opacity") as? Double ?? 0.92
        repeatAlert = UserDefaults.standard.object(forKey: "repeatAlert") as? Bool ?? true
        isStopwatch = UserDefaults.standard.object(forKey: "isStopwatch") as? Bool ?? false
        isCompact = UserDefaults.standard.object(forKey: "isCompact") as? Bool ?? false
        if let raw = UserDefaults.standard.string(forKey: "appearance"),
           let a = AppAppearance(rawValue: raw) {
            appearance = a
        }
        if let raw = UserDefaults.standard.string(forKey: "accent"),
           let a = AccentChoice(rawValue: raw) {
            accent = a
        }
        let last = UserDefaults.standard.integer(forKey: "lastDuration")
        if last > 0 {
            totalSeconds = last
            remainingSeconds = last
            syncPickersFromTotal()
        }
        if isStopwatch {
            elapsedSeconds = UserDefaults.standard.integer(forKey: "elapsedSeconds")
        }
    }

    func persistSettings() {
        UserDefaults.standard.set(isFloating, forKey: "floating")
        UserDefaults.standard.set(isTransparent, forKey: "transparent")
        UserDefaults.standard.set(opacity, forKey: "opacity")
        UserDefaults.standard.set(repeatAlert, forKey: "repeatAlert")
        UserDefaults.standard.set(totalSeconds, forKey: "lastDuration")
        UserDefaults.standard.set(isStopwatch, forKey: "isStopwatch")
        UserDefaults.standard.set(isCompact, forKey: "isCompact")
        UserDefaults.standard.set(elapsedSeconds, forKey: "elapsedSeconds")
        UserDefaults.standard.set(appearance.rawValue, forKey: "appearance")
        UserDefaults.standard.set(accent.rawValue, forKey: "accent")
        saveWindowFrame()
        saveSessions()
    }
}

// MARK: - Custom Dock tile with progress ring
final class DockProgressView: NSView {
    private var progress: Double = 1
    private var isRunning = false
    private var isFinished = false
    private var isStopwatch = false
    private var label = ""
    private var accent: NSColor = .controlAccentColor

    func update(progress: Double, isRunning: Bool, isFinished: Bool, isStopwatch: Bool, label: String, accent: NSColor) {
        self.progress = progress
        self.isRunning = isRunning
        self.isFinished = isFinished
        self.isStopwatch = isStopwatch
        self.label = label
        self.accent = accent
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let bounds = self.bounds
        let inset: CGFloat = 10
        let ringRect = bounds.insetBy(dx: inset, dy: inset)

        // Background circle
        let bg = NSBezierPath(ovalIn: ringRect)
        NSColor.black.withAlphaComponent(0.15).setFill()
        bg.fill()

        // Progress arc (countdown only)
        if !isStopwatch && progress > 0 {
            let center = NSPoint(x: bounds.midX, y: bounds.midY)
            let radius = min(ringRect.width, ringRect.height) / 2
            let path = NSBezierPath()
            let startAngle: CGFloat = 90
            let endAngle = startAngle - CGFloat(progress) * 360
            path.appendArc(withCenter: center, radius: radius - 4, startAngle: startAngle, endAngle: endAngle, clockwise: true)
            path.lineWidth = 8
            path.lineCapStyle = .round
            let color = isFinished ? NSColor.systemRed : accent
            color.setStroke()
            path.stroke()
        } else if isStopwatch && isRunning {
            // Subtle full ring for stopwatch running
            let center = NSPoint(x: bounds.midX, y: bounds.midY)
            let radius = min(ringRect.width, ringRect.height) / 2
            let path = NSBezierPath()
            path.appendArc(withCenter: center, radius: radius - 4, startAngle: 0, endAngle: 360, clockwise: false)
            path.lineWidth = 6
            accent.withAlphaComponent(0.6).setStroke()
            path.stroke()
        }

        // Center label
        let text = label as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: label.count > 3 ? 22 : 28, weight: .semibold),
            .foregroundColor: NSColor.labelColor
        ]
        let size = text.size(withAttributes: attrs)
        let origin = NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2)
        text.draw(at: origin, withAttributes: attrs)
    }
}

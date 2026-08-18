import AppKit
import Combine
import SwiftUI

/// Menu bar status item that shows remaining time and controls the timer.
final class MenuBarController: NSObject {
    static let shared = MenuBarController()

    private var statusItem: NSStatusItem?
    private var cancellables = Set<AnyCancellable>()
    private let manager = TimerManager.shared

    private override init() {
        super.init()
    }

    func setup() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item

        if let button = item.button {
            button.title = manager.menuBarTitle
            button.toolTip = "Mac Timer – click for menu"
        }

        rebuildMenu()

        // Live title updates
        manager.$remainingSeconds
            .combineLatest(manager.$isRunning, manager.$isFinished)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _, _ in
                self?.statusItem?.button?.title = self?.manager.menuBarTitle ?? "⏱"
            }
            .store(in: &cancellables)
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        // Time header
        let header = NSMenuItem(
            title: manager.isFinished ? "Time's Up!" : "Remaining: \(manager.timeString)",
            action: nil,
            keyEquivalent: ""
        )
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        // Start / Pause
        let playTitle = manager.isRunning ? "Pause" : (manager.remainingSeconds == 0 ? "Restart" : "Start")
        let play = NSMenuItem(title: playTitle, action: #selector(toggleTimer), keyEquivalent: "")
        play.target = self
        menu.addItem(play)

        let reset = NSMenuItem(title: "Reset", action: #selector(resetTimer), keyEquivalent: "")
        reset.target = self
        menu.addItem(reset)

        menu.addItem(.separator())

        // Mode
        let modeTitle = manager.isStopwatch ? "Switch to Countdown" : "Switch to Stopwatch"
        let modeItem = NSMenuItem(title: modeTitle, action: #selector(toggleMode), keyEquivalent: "")
        modeItem.target = self
        modeItem.isEnabled = !manager.isRunning
        menu.addItem(modeItem)

        menu.addItem(.separator())

        // Presets
        let presets = NSMenuItem(title: "Presets", action: nil, keyEquivalent: "")
        let presetsSub = NSMenu()
        for p in TimePreset.all {
            let mi = NSMenuItem(title: p.label, action: #selector(applyPreset(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = p.seconds
            mi.isEnabled = !manager.isRunning
            presetsSub.addItem(mi)
        }
        presets.submenu = presetsSub
        menu.addItem(presets)

        // Sessions
        if !manager.sessions.isEmpty {
            let sessionsItem = NSMenuItem(title: "Sessions", action: nil, keyEquivalent: "")
            let sessionsSub = NSMenu()
            for s in manager.sessions {
                let label = "\(s.name) (\(TimerManager.format(s.totalSeconds)))"
                let mi = NSMenuItem(title: label, action: #selector(selectSession(_:)), keyEquivalent: "")
                mi.target = self
                mi.representedObject = s.id.uuidString
                mi.state = (s.id == manager.activeSessionId) ? .on : .off
                mi.isEnabled = !manager.isRunning
                sessionsSub.addItem(mi)
            }
            sessionsItem.submenu = sessionsSub
            menu.addItem(sessionsItem)
        }

        menu.addItem(.separator())

        let hist = NSMenuItem(title: "History & Stats…", action: #selector(openHistory), keyEquivalent: "")
        hist.target = self
        menu.addItem(hist)

        menu.addItem(.separator())

        let show = NSMenuItem(
            title: manager.windowVisible ? "Hide Window" : "Show Window",
            action: #selector(toggleWindow),
            keyEquivalent: ""
        )
        show.target = self
        menu.addItem(show)

        let compact = NSMenuItem(
            title: manager.isCompact ? "Expand Window" : "Compact Window",
            action: #selector(toggleCompact),
            keyEquivalent: ""
        )
        compact.target = self
        menu.addItem(compact)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit Mac Timer", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem?.menu = menu
    }

    @objc private func toggleTimer() {
        manager.toggleStartPause()
        rebuildMenu()
    }

    @objc private func resetTimer() {
        manager.resetTimer()
        rebuildMenu()
    }

    @objc private func applyPreset(_ sender: NSMenuItem) {
        guard let seconds = sender.representedObject as? Int else { return }
        manager.applyPreset(seconds)
        rebuildMenu()
    }

    @objc private func selectSession(_ sender: NSMenuItem) {
        guard let idString = sender.representedObject as? String,
              let id = UUID(uuidString: idString),
              let session = manager.sessions.first(where: { $0.id == id }) else { return }
        manager.selectSession(session)
        rebuildMenu()
    }

    @objc private func toggleWindow() {
        manager.toggleMainWindow()
        rebuildMenu()
    }

    @objc private func toggleCompact() {
        manager.isCompact.toggle()
        manager.resizeWindow(compact: manager.isCompact)
        manager.showMainWindow()
        rebuildMenu()
    }

    @objc private func toggleMode() {
        manager.setStopwatchMode(!manager.isStopwatch)
        rebuildMenu()
    }

    @objc private func openHistory() {
        manager.showMainWindow()
        manager.showHistory = true
    }

    @objc private func quitApp() {
        manager.persistSettings()
        NSApp.terminate(nil)
    }
}

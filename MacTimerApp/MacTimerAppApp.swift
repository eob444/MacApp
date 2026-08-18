import SwiftUI
import AppKit
import UserNotifications

@main
struct MacTimerAppApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(TimerManager.shared)
                .frame(minWidth: 160, minHeight: 44)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) { }

            CommandMenu("Timer") {
                Button("Start / Pause") {
                    TimerManager.shared.toggleStartPause()
                }
                .keyboardShortcut(.space, modifiers: [])

                Button("Reset") {
                    TimerManager.shared.resetTimer()
                }
                .keyboardShortcut("r", modifiers: [])

                Button("Toggle Compact") {
                    let m = TimerManager.shared
                    m.isCompact.toggle()
                    m.resizeWindow(compact: m.isCompact)
                }
                .keyboardShortcut("m", modifiers: [])

                Divider()

                Button("Show / Hide Window") {
                    TimerManager.shared.toggleMainWindow()
                }
                .keyboardShortcut("h", modifiers: [.command])

                Divider()

                ForEach(Array(TimePreset.all.enumerated()), id: \.element.id) { index, preset in
                    Button(preset.label) {
                        TimerManager.shared.applyPreset(preset.seconds)
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(min(index + 1, 9))")), modifiers: [.command])
                    .disabled(TimerManager.shared.isRunning)
                }
            }
        }
    }
}

// MARK: - AppDelegate
class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var localMonitor: Any?
    private var globalMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self

        let m = TimerManager.shared
        m.requestNotificationPermission()
        m.setupDockTile()

        MenuBarController.shared.setup()

        DispatchQueue.main.async {
            if let window = NSApplication.shared.windows.first {
                window.level = m.isFloating ? .floating : .normal
                window.isOpaque = !m.isTransparent
                window.backgroundColor = m.isTransparent ? .clear : NSColor.windowBackgroundColor
                window.hasShadow = true
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                window.styleMask.insert(.fullSizeContentView)
                window.isMovableByWindowBackground = true
                m.applyAppearance()
                m.restoreWindowFrame()
                if m.isCompact {
                    m.resizeWindow(compact: true)
                }
                m.updateDockTile()
            }
        }

        installKeyMonitors()
    }

    func applicationWillTerminate(_ notification: Notification) {
        TimerManager.shared.persistSettings()
        if let localMonitor = localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
        if let globalMonitor = globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        TimerManager.shared.showMainWindow()
        return true
    }

    // Show notifications even when app is frontmost
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if #available(macOS 11.0, *) {
            completionHandler([.banner, .sound])
        } else {
            completionHandler([.alert, .sound])
        }
    }

    // MARK: - Keyboard shortcuts (local + global when Accessibility granted)

    private func installKeyMonitors() {
        // Local: works when app is key
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if self?.handleHotKey(event) == true {
                return nil // consume
            }
            return event
        }

        // Global: works system-wide (requires Accessibility permission in System Preferences)
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            _ = self?.handleHotKey(event)
        }
    }

    /// Returns true if the event was handled as a timer hotkey.
    @discardableResult
    private func handleHotKey(_ event: NSEvent) -> Bool {
        // Ignore if user is typing in a text field
        if let first = NSApp.keyWindow?.firstResponder,
           first is NSTextView || first is NSTextField {
            return false
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let m = TimerManager.shared
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // Space → start/pause (no modifiers)
        if event.keyCode == 49 && flags.isEmpty {
            m.toggleStartPause()
            return true
        }

        // R → reset
        if chars == "r" && flags.isEmpty {
            m.resetTimer()
            return true
        }

        // M → compact toggle
        if chars == "m" && flags.isEmpty {
            m.isCompact.toggle()
            m.resizeWindow(compact: m.isCompact)
            m.showMainWindow()
            return true
        }

        // ⌘H → show/hide (also in menu; keep for global)
        if chars == "h" && flags == .command {
            m.toggleMainWindow()
            return true
        }

        // ⌘1 … ⌘8 → presets
        if flags == .command, let ch = chars.first, let n = Int(String(ch)), (1...8).contains(n) {
            let presets = TimePreset.all
            if n - 1 < presets.count {
                m.applyPreset(presets[n - 1].seconds)
                return true
            }
        }

        return false
    }
}

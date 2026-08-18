import SwiftUI
import Combine
import AppKit

struct ContentView: View {
    @EnvironmentObject private var tm: TimerManager

    @State private var showAddSession = false
    @State private var newSessionName = ""
    @State private var newSessionMinutes = 25

    var body: some View {
        ZStack {
            background

            if tm.isCompact {
                CompactTimerView(
                    remainingSeconds: tm.displaySeconds,
                    isRunning: tm.isRunning,
                    isFinished: tm.isFinished,
                    pulse: tm.pulse,
                    onStartPause: { tm.toggleStartPause() },
                    onReset: { tm.resetTimer() },
                    onExpand: {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                            tm.isCompact = false
                        }
                    },
                    onScrollDelta: { tm.adjustByScroll(delta: $0) }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                fullMode
            }
        }
        .preferredColorScheme(tm.appearance.colorScheme)
        .tint(tm.accent == .system ? Color.accentColor : tm.accent.color)
        .onAppear {
            tm.applyFloating(tm.isFloating)
            tm.applyTransparency(tm.isTransparent)
            tm.applyAppearance()
            if tm.isCompact {
                tm.resizeWindow(compact: true)
            }
            tm.updateDockTile()
        }
        .onChange(of: tm.isCompact) { compact in
            tm.resizeWindow(compact: compact)
            tm.persistSettings()
        }
        .onChange(of: tm.isFloating) { v in
            tm.applyFloating(v)
            tm.persistSettings()
        }
        .onChange(of: tm.isTransparent) { v in
            tm.applyTransparency(v)
            tm.persistSettings()
        }
        .onChange(of: tm.opacity) { _ in
            tm.applyTransparency(tm.isTransparent)
            tm.persistSettings()
        }
        .alert("Time's Up!", isPresented: Binding(
            get: { tm.isFinished },
            set: { if !$0 { tm.dismissFinished() } }
        )) {
            Button("OK", role: .cancel) { tm.dismissFinished() }
            Button("Reset") { tm.resetTimer() }
        } message: {
            Text("Your timer has finished.")
        }
        .sheet(isPresented: $showAddSession) {
            addSessionSheet
        }
        .sheet(isPresented: $tm.showHistory) {
            HistoryView()
                .environmentObject(tm)
        }
    }

    private var background: some View {
        Group {
            if tm.isTransparent {
                VisualEffectBlur()
                    .opacity(tm.opacity)
                    .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: [
                        Color(nsColor: .windowBackgroundColor),
                        Color.accentColor.opacity(0.10)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }
        }
    }

    private var fullMode: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                sessionsRow

                if tm.todayCompletedCount > 0 {
                    todayStatsBanner
                }

                modeToggle

                AnalogTimerView(
                    remaining: tm.isStopwatch ? tm.elapsedSeconds : tm.remainingSeconds,
                    total: max(tm.isStopwatch ? max(tm.elapsedSeconds, 1) : tm.totalSeconds, 1),
                    isRunning: tm.isRunning,
                    isFinished: tm.isFinished,
                    isStopwatch: tm.isStopwatch
                )
                .frame(width: 220, height: 220)

                DigitalDisplay(
                    remainingSeconds: tm.displaySeconds,
                    isFinished: tm.isFinished,
                    pulse: tm.pulse
                )

                if !tm.isRunning && !tm.isStopwatch {
                    presetsRow
                }

                if !tm.isRunning && !tm.isStopwatch {
                    TimePickerView(
                        hours: $tm.selectedHours,
                        minutes: $tm.selectedMinutes,
                        seconds: $tm.selectedSeconds
                    )
                    .onChange(of: tm.selectedHours) { _ in tm.updateTotalFromPickers() }
                    .onChange(of: tm.selectedMinutes) { _ in tm.updateTotalFromPickers() }
                    .onChange(of: tm.selectedSeconds) { _ in tm.updateTotalFromPickers() }
                }

                ControlButtons(
                    isRunning: tm.isRunning,
                    remainingSeconds: tm.remainingSeconds,
                    onStartPause: { tm.toggleStartPause() },
                    onReset: { tm.resetTimer() }
                )

                Text("Space start/pause · R reset · M compact · ⌘1–8 presets")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if tm.showSettings {
                    SettingsPanel(
                        isFloating: $tm.isFloating,
                        isTransparent: $tm.isTransparent,
                        opacity: $tm.opacity,
                        repeatAlert: $tm.repeatAlert,
                        appearance: $tm.appearance,
                        accent: $tm.accent
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                Spacer(minLength: 8)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
    }

    private var header: some View {
        HStack {
            Text("Timer")
                .font(.system(size: 22, weight: .semibold, design: .rounded))
            Spacer()

            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                    tm.isCompact = true
                }
            } label: {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(7)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("Minimize to digital only (M)")

            Button {
                tm.showHistory = true
            } label: {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(7)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("History & stats")

            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    tm.showSettings.toggle()
                }
            } label: {
                Image(systemName: tm.showSettings ? "gearshape.fill" : "gearshape")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(7)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("Settings")
        }
    }

    private var sessionsRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Sessions")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    newSessionName = ""
                    newSessionMinutes = max(1, tm.totalSeconds / 60)
                    showAddSession = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .help("Add session")
                .disabled(tm.isRunning)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(tm.sessions) { session in
                        SessionChip(
                            session: session,
                            isActive: session.id == tm.activeSessionId,
                            disabled: tm.isRunning,
                            onSelect: { tm.selectSession(session) },
                            onDelete: { tm.deleteSession(session) }
                        )
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }

    private var addSessionSheet: some View {
        VStack(spacing: 16) {
            Text("New Session")
                .font(.headline)

            TextField("Name (e.g. Focus)", text: $newSessionName)
                .textFieldStyle(.roundedBorder)

            HStack {
                Text("Minutes:")
                Stepper(value: $newSessionMinutes, in: 1...180) {
                    Text("\(newSessionMinutes) min")
                        .monospacedDigit()
                }
            }

            HStack {
                Button("Cancel") { showAddSession = false }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Add") {
                    tm.addSession(name: newSessionName, seconds: newSessionMinutes * 60)
                    showAddSession = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(newSessionMinutes < 1)
            }
        }
        .padding(24)
        .frame(width: 320)
    }

    private var presetsRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Presets")
                .font(.caption)
                .foregroundStyle(.secondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(TimePreset.all) { preset in
                    Button {
                        tm.applyPreset(preset.seconds)
                    } label: {
                        Text(preset.label)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(tm.totalSeconds == preset.seconds
                                          ? Color.accentColor.opacity(0.25)
                                          : Color.primary.opacity(0.08))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var todayStatsBanner: some View {
        Button {
            tm.showHistory = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today: \(tm.todayCompletedCount) session\(tm.todayCompletedCount == 1 ? "" : "s") · \(TimerManager.format(tm.todayTotalSeconds))")
                        .font(.system(size: 12, weight: .medium))
                    if let top = tm.todaySummaryByName.first {
                        Text("\(top.count)× \(top.name)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.orange.opacity(0.12))
            )
        }
        .buttonStyle(.plain)
    }

    private var modeToggle: some View {
        Picker("Mode", selection: Binding(
            get: { tm.isStopwatch },
            set: { tm.setStopwatchMode($0) }
        )) {
            Text("Countdown").tag(false)
            Text("Stopwatch").tag(true)
        }
        .pickerStyle(.segmented)
        .disabled(tm.isRunning)
        .help("Switch between countdown timer and stopwatch")
    }
}

struct SessionChip: View {
    let session: TimerSession
    let isActive: Bool
    let disabled: Bool
    let onSelect: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onSelect) {
                VStack(spacing: 2) {
                    Text(session.name)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    Text(TimerManager.format(session.totalSeconds))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isActive ? Color.accentColor.opacity(0.3) : Color.primary.opacity(0.08))
                )
            }
            .buttonStyle(.plain)
            .disabled(disabled)

            Button(action: onDelete) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .disabled(disabled)
            .help("Delete session")
        }
    }
}

struct CompactTimerView: View {
    let remainingSeconds: Int
    let isRunning: Bool
    let isFinished: Bool
    let pulse: Bool
    let onStartPause: () -> Void
    let onReset: () -> Void
    let onExpand: () -> Void
    let onScrollDelta: (CGFloat) -> Void

    private var timeString: String {
        TimerManager.format(remainingSeconds)
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onExpand) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("Expand (M)")

            Text(timeString)
                .font(.system(size: 18, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(isFinished ? Color.red : Color.primary)
                .scaleEffect(pulse ? 1.06 : 1.0)
                .animation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true), value: pulse)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)

            Button(action: onReset) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("Reset (R)")
            .disabled(isRunning && remainingSeconds > 0)

            Button(action: onStartPause) {
                Image(systemName: isRunning ? "pause.fill" : "play.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(isRunning ? Color.orange : Color.accentColor))
            }
            .buttonStyle(.plain)
            .help(isRunning ? "Pause (Space)" : "Start (Space)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ScrollWheelCatcher(onScroll: onScrollDelta))
    }
}

struct ScrollWheelCatcher: NSViewRepresentable {
    let onScroll: (CGFloat) -> Void

    func makeNSView(context: Context) -> ScrollWheelNSView {
        let view = ScrollWheelNSView()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ nsView: ScrollWheelNSView, context: Context) {
        nsView.onScroll = onScroll
    }

    final class ScrollWheelNSView: NSView {
        var onScroll: ((CGFloat) -> Void)?
        override var acceptsFirstResponder: Bool { true }

        override func scrollWheel(with event: NSEvent) {
            let dy: CGFloat
            if event.hasPreciseScrollingDeltas {
                dy = event.scrollingDeltaY
            } else {
                dy = event.scrollingDeltaY * 10
            }
            if abs(dy) >= 1 { onScroll?(dy) }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
        }
    }
}

struct VisualEffectBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct DigitalDisplay: View {
    let remainingSeconds: Int
    let isFinished: Bool
    let pulse: Bool

    var body: some View {
        Text(TimerManager.format(remainingSeconds))
            .font(.system(size: 48, weight: .light, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(isFinished ? Color.red : Color.primary)
            .scaleEffect(pulse ? 1.05 : 1.0)
            .animation(
                pulse
                    ? .easeInOut(duration: 0.55).repeatForever(autoreverses: true)
                    : .default,
                value: pulse
            )
            .padding(.vertical, 2)
    }
}

struct TimePickerView: View {
    @Binding var hours: Int
    @Binding var minutes: Int
    @Binding var seconds: Int

    var body: some View {
        HStack(spacing: 14) {
            pickerColumn(title: "Hours", value: $hours, range: 0...23)
            pickerColumn(title: "Minutes", value: $minutes, range: 0...59)
            pickerColumn(title: "Seconds", value: $seconds, range: 0...59)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.07))
        )
    }

    private func pickerColumn(title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)

            HStack(spacing: 4) {
                NumberTextField(value: value, range: range)
                    .frame(width: 44, height: 28)

                VStack(spacing: 2) {
                    Button {
                        if value.wrappedValue < range.upperBound { value.wrappedValue += 1 }
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 9, weight: .bold))
                            .frame(width: 20, height: 14)
                    }
                    .buttonStyle(.borderless)

                    Button {
                        if value.wrappedValue > range.lowerBound { value.wrappedValue -= 1 }
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .frame(width: 20, height: 14)
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
    }
}

struct NumberTextField: NSViewRepresentable {
    @Binding var value: Int
    let range: ClosedRange<Int>

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: String(format: "%02d", value))
        field.alignment = .center
        field.font = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        field.isBordered = true
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.delegate = context.coordinator
        field.focusRingType = .default
        field.placeholderString = "00"
        let formatter = NumberFormatter()
        formatter.allowsFloats = false
        formatter.minimum = NSNumber(value: range.lowerBound)
        formatter.maximum = NSNumber(value: range.upperBound)
        field.formatter = formatter
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        let formatted = String(format: "%02d", value)
        if nsView.stringValue != formatted && nsView.currentEditor() == nil {
            nsView.stringValue = formatted
        }
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NumberTextField
        init(_ parent: NumberTextField) { self.parent = parent }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            let digits = field.stringValue.filter(\.isNumber)
            if let n = Int(digits) {
                parent.value = min(max(n, parent.range.lowerBound), parent.range.upperBound)
            } else if digits.isEmpty {
                parent.value = parent.range.lowerBound
            }
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            field.stringValue = String(format: "%02d", parent.value)
        }
    }
}

struct ControlButtons: View {
    let isRunning: Bool
    let remainingSeconds: Int
    let onStartPause: () -> Void
    let onReset: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button(action: onReset) {
                Label("Reset", systemImage: "arrow.counterclockwise")
                    .font(.system(size: 15, weight: .medium))
                    .frame(minWidth: 100)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(isRunning && remainingSeconds > 0)

            Button(action: onStartPause) {
                Label(
                    isRunning ? "Pause" : (remainingSeconds == 0 ? "Restart" : "Start"),
                    systemImage: isRunning ? "pause.fill" : "play.fill"
                )
                .font(.system(size: 15, weight: .semibold))
                .frame(minWidth: 100)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(isRunning ? .orange : .accentColor)
        }
    }
}

struct SettingsPanel: View {
    @Binding var isFloating: Bool
    @Binding var isTransparent: Bool
    @Binding var opacity: Double
    @Binding var repeatAlert: Bool
    @Binding var appearance: AppAppearance
    @Binding var accent: AccentChoice

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Settings")
                .font(.headline)

            Toggle("Always on Top (Floating)", isOn: $isFloating)
            Toggle("Transparent / Glass Window", isOn: $isTransparent)
            Toggle("Repeat alert until dismissed", isOn: $repeatAlert)

            if isTransparent {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Opacity: \(Int(opacity * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(value: $opacity, in: 0.5...1.0, step: 0.05)
                }
            }

            Divider()

            Text("Appearance")
                .font(.subheadline.weight(.semibold))

            Picker("Theme", selection: $appearance) {
                ForEach(AppAppearance.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: appearance) { _ in
                TimerManager.shared.applyAppearance()
                TimerManager.shared.persistSettings()
            }

            Text("Accent color")
                .font(.caption)
                .foregroundStyle(.secondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 8) {
                ForEach(AccentChoice.allCases) { choice in
                    Button {
                        accent = choice
                        TimerManager.shared.updateDockTile()
                        TimerManager.shared.persistSettings()
                    } label: {
                        Circle()
                            .fill(choice == .system ? Color.accentColor : choice.color)
                            .frame(width: 24, height: 24)
                            .overlay(
                                Circle()
                                    .stroke(Color.primary, lineWidth: accent == choice ? 2 : 0)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(choice.label)
                }
            }

            Text("Global shortcuts need Accessibility access:\nSystem Settings → Privacy & Security → Accessibility")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.08))
        )
    }
}

struct AnalogTimerView: View {
    let remaining: Int
    let total: Int
    let isRunning: Bool
    let isFinished: Bool
    var isStopwatch: Bool = false

    private var progress: Double {
        if isStopwatch {
            // Sweep hand based on seconds mod 60
            return Double(remaining % 60) / 60.0
        }
        guard total > 0 else { return 0 }
        return Double(remaining) / Double(total)
    }

    private var handAngle: Angle {
        if isStopwatch {
            return .degrees(Double(remaining % 60) / 60.0 * 360)
        }
        return .degrees((1.0 - progress) * 360)
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2 - 8

            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 12)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [
                                isFinished ? .red : Color.accentColor.opacity(0.85),
                                isFinished ? .orange : Color.accentColor
                            ]),
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.95), value: remaining)

                ForEach(0..<60) { i in
                    let isMajor = i % 5 == 0
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.primary.opacity(isMajor ? 0.5 : 0.22))
                        .frame(width: isMajor ? 2.5 : 1.2, height: isMajor ? 11 : 6)
                        .offset(y: -(radius - 18))
                        .rotationEffect(.degrees(Double(i) * 6))
                }

                Circle()
                    .fill(Color.primary.opacity(0.75))
                    .frame(width: 10, height: 10)

                Capsule()
                    .fill(isFinished ? Color.red : Color.accentColor)
                    .frame(width: 3.5, height: radius - 28)
                    .offset(y: -(radius - 28) / 2)
                    .rotationEffect(handAngle)
                    .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
                    .animation(isRunning ? .linear(duration: 1) : .default, value: remaining)

                Circle()
                    .fill(isFinished ? Color.red : Color.accentColor)
                    .frame(width: 7, height: 7)
                    .offset(y: -(radius - 28))
                    .rotationEffect(handAngle)
                    .animation(isRunning ? .linear(duration: 1) : .default, value: remaining)
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

// MARK: - History & Stats

struct HistoryView: View {
    @EnvironmentObject private var tm: TimerManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("History & Stats")
                    .font(.headline)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    statsCards

                    if !tm.todaySummaryByName.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Today by session")
                                .font(.subheadline.weight(.semibold))
                            ForEach(tm.todaySummaryByName, id: \.name) { item in
                                HStack {
                                    Text("\(item.count)× \(item.name)")
                                    Spacer()
                                    Text(TimerManager.format(item.seconds))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                                .font(.system(size: 13))
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Recent")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            if !tm.history.isEmpty {
                                Button("Clear All", role: .destructive) {
                                    tm.clearHistory()
                                }
                                .font(.caption)
                            }
                        }

                        if tm.history.isEmpty {
                            Text("No completed timers yet.\nFinish a countdown or reset a stopwatch to log it.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 24)
                        } else {
                            ForEach(tm.history.prefix(50)) { entry in
                                HistoryRow(entry: entry)
                            }
                        }
                    }
                }
                .padding()
            }
        }
        .frame(minWidth: 360, minHeight: 420)
    }

    private var statsCards: some View {
        HStack(spacing: 10) {
            StatCard(title: "Today", value: "\(tm.todayCompletedCount)", subtitle: TimerManager.format(tm.todayTotalSeconds))
            StatCard(title: "7 days", value: "\(tm.weekEntries.count)", subtitle: TimerManager.format(tm.weekTotalSeconds))
            StatCard(title: "All time", value: "\(tm.history.count)", subtitle: TimerManager.format(tm.allTimeTotalSeconds))
        }
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
            Text(subtitle)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.accentColor.opacity(0.12))
        )
    }
}

struct HistoryRow: View {
    let entry: HistoryEntry

    private var dateLabel: String {
        let f = DateFormatter()
        if Calendar.current.isDateInToday(entry.date) {
            f.dateFormat = "HH:mm"
            return "Today " + f.string(from: entry.date)
        }
        if Calendar.current.isDateInYesterday(entry.date) {
            f.dateFormat = "HH:mm"
            return "Yesterday " + f.string(from: entry.date)
        }
        f.dateFormat = "MMM d, HH:mm"
        return f.string(from: entry.date)
    }

    var body: some View {
        HStack {
            Image(systemName: entry.wasStopwatch ? "stopwatch" : "timer")
                .foregroundStyle(entry.wasStopwatch ? .orange : Color.accentColor)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.sessionName ?? (entry.wasStopwatch ? "Stopwatch" : "Timer"))
                    .font(.system(size: 13, weight: .medium))
                Text(dateLabel)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(entry.durationLabel)
                .font(.system(size: 13, design: .monospaced))
                .monospacedDigit()
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
    }
}

#Preview {
    ContentView()
        .environmentObject(TimerManager.shared)
        .frame(width: 440, height: 720)
}

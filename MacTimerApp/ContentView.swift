import SwiftUI
import Combine
import AppKit

struct ContentView: View {
    // MARK: - Timer State
    @State private var totalSeconds: Int = 5 * 60
    @State private var remainingSeconds: Int = 5 * 60
    @State private var isRunning = false
    @State private var isFinished = false
    @State private var pulse = false

    // Time pickers
    @State private var selectedHours: Int = 0
    @State private var selectedMinutes: Int = 5
    @State private var selectedSeconds: Int = 0

    // UI modes
    @State private var isCompact = false
    @State private var showSettings = false
    @State private var isFloating = true
    @State private var isTransparent = true
    @State private var opacity: Double = 0.92

    // Timer
    @State private var timerCancellable: AnyCancellable?

    var body: some View {
        ZStack {
            // Background
            if isTransparent {
                VisualEffectBlur()
                    .opacity(opacity)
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

            if isCompact {
                // ── Compact Mode: tiny floating bar ──
                CompactTimerView(
                    remainingSeconds: remainingSeconds,
                    isRunning: isRunning,
                    isFinished: isFinished,
                    pulse: pulse,
                    onStartPause: toggleStartPause,
                    onReset: resetTimer,
                    onExpand: {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                            isCompact = false
                        }
                    },
                    onScrollDelta: { delta in
                        // Scroll only adjusts time when not running
                        guard !isRunning else { return }
                        adjustTimeByScroll(delta: delta)
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // ── Full Mode ──
                VStack(spacing: 18) {
                    // Header
                    HStack {
                        Text("Timer")
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                        Spacer()

                        // Compact button
                        Button {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                                isCompact = true
                            }
                        } label: {
                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(7)
                                .background(Circle().fill(Color.primary.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                        .help("Minimize to digital only")

                        // Settings button
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                showSettings.toggle()
                            }
                        } label: {
                            Image(systemName: showSettings ? "gearshape.fill" : "gearshape")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(7)
                                .background(Circle().fill(Color.primary.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                        .help("Settings")
                    }

                    // Analog
                    AnalogTimerView(
                        remaining: remainingSeconds,
                        total: max(totalSeconds, 1),
                        isRunning: isRunning,
                        isFinished: isFinished
                    )
                    .frame(width: 240, height: 240)

                    // Digital
                    DigitalDisplay(
                        remainingSeconds: remainingSeconds,
                        isFinished: isFinished,
                        pulse: pulse
                    )

                    // Time setters (keyboard + arrows)
                    if !isRunning {
                        TimePickerView(
                            hours: $selectedHours,
                            minutes: $selectedMinutes,
                            seconds: $selectedSeconds
                        )
                        .onChange(of: selectedHours) { _ in updateTotalFromPickers() }
                        .onChange(of: selectedMinutes) { _ in updateTotalFromPickers() }
                        .onChange(of: selectedSeconds) { _ in updateTotalFromPickers() }
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    // Buttons
                    ControlButtons(
                        isRunning: isRunning,
                        remainingSeconds: remainingSeconds,
                        onStartPause: toggleStartPause,
                        onReset: resetTimer
                    )

                    // Settings
                    if showSettings {
                        SettingsPanel(
                            isFloating: $isFloating,
                            isTransparent: $isTransparent,
                            opacity: $opacity
                        )
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .onChange(of: isFloating) { newValue in
                            applyFloating(newValue)
                        }
                        .onChange(of: isTransparent) { newValue in
                            applyTransparency(newValue)
                        }
                        .onChange(of: opacity) { _ in
                            applyTransparency(isTransparent)
                        }
                    }

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
        }
        .onAppear {
            selectedHours = totalSeconds / 3600
            selectedMinutes = (totalSeconds % 3600) / 60
            selectedSeconds = totalSeconds % 60
            remainingSeconds = totalSeconds
            applyFloating(isFloating)
            applyTransparency(isTransparent)
            resizeWindow(compact: isCompact)
        }
        .onChange(of: isCompact) { compact in
            resizeWindow(compact: compact)
        }
        .alert("Time's Up!", isPresented: $isFinished) {
            Button("OK", role: .cancel) {
                isFinished = false
                pulse = false
            }
            Button("Reset") { resetTimer() }
        } message: {
            Text("Your timer has finished.")
        }
    }

    // MARK: - Logic

    private func updateTotalFromPickers() {
        totalSeconds = selectedHours * 3600 + selectedMinutes * 60 + selectedSeconds
        remainingSeconds = totalSeconds
    }

    /// Scroll up = add time, scroll down = subtract (1 second per notch by default)
    private func adjustTimeByScroll(delta: CGFloat) {
        // Positive delta (scroll up) increases time
        let step = delta > 0 ? 1 : -1
        var newTotal = totalSeconds + step
        newTotal = max(0, min(newTotal, 23 * 3600 + 59 * 60 + 59))
        totalSeconds = newTotal
        remainingSeconds = newTotal
        selectedHours = newTotal / 3600
        selectedMinutes = (newTotal % 3600) / 60
        selectedSeconds = newTotal % 60
    }

    private func toggleStartPause() {
        if isRunning {
            stopTimer()
        } else {
            if remainingSeconds <= 0 {
                remainingSeconds = totalSeconds
            }
            startTimer()
        }
    }

    private func startTimer() {
        guard remainingSeconds > 0 else { return }
        isRunning = true
        isFinished = false
        pulse = false
        timerCancellable?.cancel()

        timerCancellable = Timer.publish(every: 1.0, on: .main, in: .common)
            .autoconnect()
            .sink { _ in
                tick()
            }
    }

    private func stopTimer() {
        isRunning = false
        timerCancellable?.cancel()
        timerCancellable = nil
    }

    private func tick() {
        if remainingSeconds > 0 {
            remainingSeconds -= 1
            if remainingSeconds == 0 {
                finishTimer()
            }
        }
    }

    private func finishTimer() {
        stopTimer()
        isFinished = true
        withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
            pulse = true
        }
        NSSound(named: "Glass")?.play()
    }

    private func resetTimer() {
        stopTimer()
        remainingSeconds = totalSeconds
        isFinished = false
        pulse = false
        selectedHours = totalSeconds / 3600
        selectedMinutes = (totalSeconds % 3600) / 60
        selectedSeconds = totalSeconds % 60
    }

    private func applyFloating(_ floating: Bool) {
        DispatchQueue.main.async {
            if let window = NSApplication.shared.windows.first {
                window.level = floating ? .floating : .normal
            }
        }
    }

    private func applyTransparency(_ transparent: Bool) {
        DispatchQueue.main.async {
            if let window = NSApplication.shared.windows.first {
                window.isOpaque = !transparent
                window.backgroundColor = transparent ? .clear : NSColor.windowBackgroundColor
            }
        }
    }

    /// Shrink to a tiny floating bar when compact; restore full size when expanded.
    private func resizeWindow(compact: Bool) {
        DispatchQueue.main.async {
            guard let window = NSApplication.shared.windows.first else { return }

            let compactSize = NSSize(width: 220, height: 48)
            let fullSize = NSSize(width: 440, height: 640)

            if compact {
                window.minSize = compactSize
                window.maxSize = NSSize(width: 400, height: 80)
                let frame = window.frame
                let newOrigin = NSPoint(
                    x: frame.origin.x,
                    y: frame.origin.y + frame.size.height - compactSize.height
                )
                window.setFrame(
                    NSRect(origin: newOrigin, size: compactSize),
                    display: true,
                    animate: true
                )
            } else {
                window.minSize = NSSize(width: 380, height: 520)
                window.maxSize = NSSize(width: 10000, height: 10000)
                let frame = window.frame
                let newOrigin = NSPoint(
                    x: frame.origin.x,
                    y: frame.origin.y + frame.size.height - fullSize.height
                )
                window.setFrame(
                    NSRect(origin: newOrigin, size: fullSize),
                    display: true,
                    animate: true
                )
            }
        }
    }
}

// MARK: - Compact Timer View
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
        let h = remainingSeconds / 3600
        let m = (remainingSeconds % 3600) / 60
        let s = remainingSeconds % 60
        if h > 0 {
            return String(format: "%02d:%02d:%02d", h, m, s)
        } else {
            return String(format: "%02d:%02d", m, s)
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            // Expand button (left)
            Button(action: onExpand) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("Expand to full view")

            // Digital countdown — centered in remaining space
            Text(timeString)
                .font(.system(size: 18, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(isFinished ? Color.red : Color.primary)
                .scaleEffect(pulse ? 1.06 : 1.0)
                .animation(.easeInOut(duration: 0.55), value: pulse)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)

            // Reset
            Button(action: onReset) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("Reset")
            .disabled(isRunning && remainingSeconds > 0)

            // Start / Pause
            Button(action: onStartPause) {
                Image(systemName: isRunning ? "pause.fill" : "play.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(isRunning ? Color.orange : Color.accentColor))
            }
            .buttonStyle(.plain)
            .help(isRunning ? "Pause" : "Start")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Scroll wheel / trackpad: adjust time when not running
        .background(
            ScrollWheelCatcher(onScroll: onScrollDelta)
        )
    }
}

// MARK: - Catch macOS scroll wheel / trackpad in the compact window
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
            // Use precise deltas when available (trackpad), else line-based
            let dy: CGFloat
            if event.hasPreciseScrollingDeltas {
                dy = event.scrollingDeltaY
            } else {
                dy = event.scrollingDeltaY * 10
            }
            // Threshold so tiny trackpad noise doesn't fire constantly
            if abs(dy) >= 1 {
                onScroll?(dy)
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // Ensure we can receive scroll events
            window?.makeFirstResponder(self)
        }
    }
}

// MARK: - Visual Effect Blur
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

// MARK: - Digital Display
struct DigitalDisplay: View {
    let remainingSeconds: Int
    let isFinished: Bool
    let pulse: Bool

    private var timeString: String {
        let h = remainingSeconds / 3600
        let m = (remainingSeconds % 3600) / 60
        let s = remainingSeconds % 60
        if h > 0 {
            return String(format: "%02d:%02d:%02d", h, m, s)
        } else {
            return String(format: "%02d:%02d", m, s)
        }
    }

    var body: some View {
        Text(timeString)
            .font(.system(size: 52, weight: .light, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(isFinished ? Color.red : Color.primary)
            .scaleEffect(pulse ? 1.05 : 1.0)
            .animation(.easeInOut(duration: 0.55), value: pulse)
            .padding(.vertical, 2)
    }
}

// MARK: - Time Picker (keyboard numbers + stepper arrows)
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
                // Typeable field (keyboard numbers)
                NumberTextField(value: value, range: range)
                    .frame(width: 44, height: 28)

                // Arrow steppers
                VStack(spacing: 2) {
                    Button {
                        if value.wrappedValue < range.upperBound {
                            value.wrappedValue += 1
                        }
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 9, weight: .bold))
                            .frame(width: 20, height: 14)
                    }
                    .buttonStyle(.borderless)

                    Button {
                        if value.wrappedValue > range.lowerBound {
                            value.wrappedValue -= 1
                        }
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

// MARK: - Number-only text field that accepts keyboard digits
struct NumberTextField: NSViewRepresentable {
    @Binding var value: Int
    let range: ClosedRange<Int>

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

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
        // Restrict to digits via formatter
        let formatter = NumberFormatter()
        formatter.allowsFloats = false
        formatter.minimum = NSNumber(value: range.lowerBound)
        formatter.maximum = NSNumber(value: range.upperBound)
        field.formatter = formatter
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        let formatted = String(format: "%02d", value)
        // Only update if different so we don't fight the user while typing
        if nsView.stringValue != formatted && nsView.currentEditor() == nil {
            nsView.stringValue = formatted
        }
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NumberTextField

        init(_ parent: NumberTextField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            let digits = field.stringValue.filter(\.isNumber)
            if let n = Int(digits) {
                let clamped = min(max(n, parent.range.lowerBound), parent.range.upperBound)
                parent.value = clamped
            } else if digits.isEmpty {
                parent.value = parent.range.lowerBound
            }
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            // Normalize display to two digits when user leaves the field
            field.stringValue = String(format: "%02d", parent.value)
        }
    }
}

// MARK: - Control Buttons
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

// MARK: - Settings Panel
struct SettingsPanel: View {
    @Binding var isFloating: Bool
    @Binding var isTransparent: Bool
    @Binding var opacity: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Settings")
                .font(.headline)

            Toggle("Always on Top (Floating)", isOn: $isFloating)
            Toggle("Transparent / Glass Window", isOn: $isTransparent)

            if isTransparent {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Opacity: \(Int(opacity * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(value: $opacity, in: 0.5...1.0, step: 0.05)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.08))
        )
    }
}

// MARK: - Analog Timer
struct AnalogTimerView: View {
    let remaining: Int
    let total: Int
    let isRunning: Bool
    let isFinished: Bool

    private var progress: Double {
        guard total > 0 else { return 0 }
        return Double(remaining) / Double(total)
    }

    private var handAngle: Angle {
        let fraction = 1.0 - progress
        return .degrees(fraction * 360)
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

#Preview {
    ContentView()
        .frame(width: 440, height: 640)
}

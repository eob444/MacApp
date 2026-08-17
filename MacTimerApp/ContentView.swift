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

                    // Time setters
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
                // Allow tiny size
                window.minSize = compactSize
                window.maxSize = NSSize(width: 400, height: 80)
                // Keep top-left corner roughly in place so it doesn't jump around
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
        HStack(spacing: 8) {
            // Expand button
            Button(action: onExpand) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("Expand to full view")

            // Digital countdown
            Text(timeString)
                .font(.system(size: 18, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(isFinished ? Color.red : Color.primary)
                .scaleEffect(pulse ? 1.06 : 1.0)
                .animation(.easeInOut(duration: 0.55), value: pulse)
                .frame(minWidth: 54)

            Spacer(minLength: 2)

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
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

// MARK: - Time Picker
struct TimePickerView: View {
    @Binding var hours: Int
    @Binding var minutes: Int
    @Binding var seconds: Int

    var body: some View {
        HStack(spacing: 18) {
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
        VStack(spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Stepper(value: value, in: range) {
                Text(String(format: "%02d", value.wrappedValue))
                    .font(.title3.monospacedDigit().weight(.medium))
                    .frame(minWidth: 36)
            }
            .labelsHidden()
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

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

    // Settings
    @State private var showSettings = false
    @State private var isFloating = true
    @State private var isTransparent = true
    @State private var opacity: Double = 0.92

    // Timer
    @State private var timerCancellable: AnyCancellable?

    var body: some View {
        ZStack {
            // Background – transparent or solid
            if isTransparent {
                VisualEffectBlur()
                    .opacity(opacity)
                    .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: [
                        Color(nsColor: .windowBackgroundColor),
                        Color.accentColor.opacity(0.12)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }

            VStack(spacing: 20) {
                // Header with settings button
                HStack {
                    Text("Timer")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            showSettings.toggle()
                        }
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(8)
                            .background(Circle().fill(Color.primary.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 4)

                // Analog Timer
                AnalogTimerView(
                    remaining: remainingSeconds,
                    total: max(totalSeconds, 1),
                    isRunning: isRunning,
                    isFinished: isFinished
                )
                .frame(width: 240, height: 240)
                .padding(.vertical, 4)

                // Digital Display
                DigitalDisplay(
                    remainingSeconds: remainingSeconds,
                    isFinished: isFinished,
                    pulse: pulse
                )

                // Time setters (only when not running)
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

                // Control Buttons
                ControlButtons(
                    isRunning: isRunning,
                    remainingSeconds: remainingSeconds,
                    onStartPause: toggleStartPause,
                    onReset: resetTimer
                )

                // Settings Panel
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

                Spacer(minLength: 8)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
        }
        .onAppear {
            selectedHours = totalSeconds / 3600
            selectedMinutes = (totalSeconds % 3600) / 60
            selectedSeconds = totalSeconds % 60
            remainingSeconds = totalSeconds
            applyFloating(isFloating)
            applyTransparency(isTransparent)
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

    // MARK: - Window helpers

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
                window.hasShadow = true
            }
        }
    }
}

// MARK: - Visual Effect (blur / glass)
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

// MARK: - Time Picker (Hours + Minutes + Seconds)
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

// MARK: - Analog Timer View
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
                // Outer ring
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 12)

                // Progress arc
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

                // Tick marks
                ForEach(0..<60) { i in
                    let isMajor = i % 5 == 0
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.primary.opacity(isMajor ? 0.5 : 0.22))
                        .frame(width: isMajor ? 2.5 : 1.2, height: isMajor ? 11 : 6)
                        .offset(y: -(radius - 18))
                        .rotationEffect(.degrees(Double(i) * 6))
                }

                // Center hub
                Circle()
                    .fill(Color.primary.opacity(0.75))
                    .frame(width: 10, height: 10)

                // Hand
                Capsule()
                    .fill(isFinished ? Color.red : Color.accentColor)
                    .frame(width: 3.5, height: radius - 28)
                    .offset(y: -(radius - 28) / 2)
                    .rotationEffect(handAngle)
                    .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
                    .animation(isRunning ? .linear(duration: 1) : .default, value: remaining)

                // Tip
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

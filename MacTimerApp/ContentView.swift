import SwiftUI
import Combine
import AppKit

struct ContentView: View {
    // MARK: - State
    @State private var totalSeconds: Int = 5 * 60          // default 5 minutes
    @State private var remainingSeconds: Int = 5 * 60
    @State private var isRunning = false
    @State private var isFinished = false
    @State private var selectedMinutes: Int = 5
    @State private var selectedSeconds: Int = 0
    
    // Timer publisher – only active while running
    @State private var timerCancellable: AnyCancellable?
    
    // For subtle pulse when finished
    @State private var pulse = false
    
    private let timerInterval: TimeInterval = 1.0
    
    var body: some View {
        ZStack {
            // Soft gradient background
            LinearGradient(
                colors: [
                    Color(nsColor: .windowBackgroundColor),
                    Color.accentColor.opacity(0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            VStack(spacing: 28) {
                // Title
                Text("Timer")
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .padding(.top, 8)
                
                // Analog Timer
                AnalogTimerView(
                    remaining: remainingSeconds,
                    total: max(totalSeconds, 1),
                    isRunning: isRunning,
                    isFinished: isFinished
                )
                .frame(width: 280, height: 280)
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
                        minutes: $selectedMinutes,
                        seconds: $selectedSeconds
                    )
                    .onChange(of: selectedMinutes) { _ in
                        updateTotalFromPickers()
                    }
                    .onChange(of: selectedSeconds) { _ in
                        updateTotalFromPickers()
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                
                // Control Buttons
                ControlButtons(
                    isRunning: isRunning,
                    remainingSeconds: remainingSeconds,
                    onStartPause: toggleStartPause,
                    onReset: resetTimer
                )
                
                Spacer(minLength: 12)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 20)
        }
        .onAppear {
            // Keep pickers in sync on launch
            selectedMinutes = totalSeconds / 60
            selectedSeconds = totalSeconds % 60
            remainingSeconds = totalSeconds
        }
        .alert("Time's Up!", isPresented: $isFinished) {
            Button("OK", role: .cancel) {
                isFinished = false
                pulse = false
            }
            Button("Reset") {
                resetTimer()
            }
        } message: {
            Text("Your timer has finished.")
        }
    }
    
    // MARK: - Logic
    
    private func updateTotalFromPickers() {
        totalSeconds = selectedMinutes * 60 + selectedSeconds
        remainingSeconds = totalSeconds
    }
    
    private func toggleStartPause() {
        if isRunning {
            stopTimer()
        } else {
            // If finished or zero, restart from current total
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
        
        // Cancel any previous
        timerCancellable?.cancel()
        
        timerCancellable = Timer.publish(every: timerInterval, on: .main, in: .common)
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
        // Gentle pulse animation
        withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) {
            pulse = true
        }
        // Play system sound
        NSSound(named: "Glass")?.play()
    }
    
    private func resetTimer() {
        stopTimer()
        remainingSeconds = totalSeconds
        isFinished = false
        pulse = false
        selectedMinutes = totalSeconds / 60
        selectedSeconds = totalSeconds % 60
    }
}

// MARK: - Digital Display

struct DigitalDisplay: View {
    let remainingSeconds: Int
    let isFinished: Bool
    let pulse: Bool
    
    private var timeString: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }
    
    var body: some View {
        Text(timeString)
            .font(.system(size: 64, weight: .light, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(isFinished ? Color.red : Color.primary)
            .scaleEffect(pulse ? 1.06 : 1.0)
            .animation(.easeInOut(duration: 0.6), value: pulse)
            .padding(.vertical, 4)
    }
}

// MARK: - Time Picker

struct TimePickerView: View {
    @Binding var minutes: Int
    @Binding var seconds: Int
    
    var body: some View {
        HStack(spacing: 32) {
            VStack(spacing: 6) {
                Text("Minutes")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Stepper(value: $minutes, in: 0...99) {
                    Text("\(minutes)")
                        .font(.title2.monospacedDigit())
                        .frame(minWidth: 40)
                }
                .labelsHidden()
            }
            
            VStack(spacing: 6) {
                Text("Seconds")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Stepper(value: $seconds, in: 0...59) {
                    Text(String(format: "%02d", seconds))
                        .font(.title2.monospacedDigit())
                        .frame(minWidth: 40)
                }
                .labelsHidden()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.7))
        )
    }
}

// MARK: - Control Buttons

struct ControlButtons: View {
    let isRunning: Bool
    let remainingSeconds: Int
    let onStartPause: () -> Void
    let onReset: () -> Void
    
    var body: some View {
        HStack(spacing: 20) {
            // Reset
            Button(action: onReset) {
                Label("Reset", systemImage: "arrow.counterclockwise")
                    .font(.system(size: 16, weight: .medium))
                    .frame(minWidth: 110)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(isRunning && remainingSeconds > 0)
            
            // Start / Pause
            Button(action: onStartPause) {
                Label(
                    isRunning ? "Pause" : (remainingSeconds == 0 ? "Restart" : "Start"),
                    systemImage: isRunning ? "pause.fill" : "play.fill"
                )
                .font(.system(size: 16, weight: .semibold))
                .frame(minWidth: 110)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(isRunning ? .orange : .accentColor)
        }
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
    
    // Angle for the hand (0 at top, clockwise)
    private var handAngle: Angle {
        // Full circle = total seconds
        let fraction = 1.0 - progress
        return .degrees(fraction * 360)
    }
    
    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: size / 2, y: size / 2)
            let radius = size / 2 - 8
            
            ZStack {
                // Outer ring background
                Circle()
                    .stroke(
                        Color.primary.opacity(0.08),
                        lineWidth: 14
                    )
                
                // Progress arc (remaining time)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [
                                isFinished ? .red : Color.accentColor.opacity(0.9),
                                isFinished ? .orange : Color.accentColor
                            ]),
                            center: .center,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(270)
                        ),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90)) // start from top
                    .animation(.linear(duration: 0.9), value: remaining)
                
                // Tick marks
                ForEach(0..<60) { i in
                    let isMajor = i % 5 == 0
                    TickMark(isMajor: isMajor)
                        .frame(width: isMajor ? 3 : 1.5, height: isMajor ? 14 : 8)
                        .offset(y: -(radius - 22))
                        .rotationEffect(.degrees(Double(i) * 6))
                }
                
                // Numbers (every 5 minutes worth, but since it's a timer we show 0-55 style)
                ForEach(0..<12) { i in
                    let value = i * 5
                    Text("\(value)")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .offset(y: -(radius - 42))
                        .rotationEffect(.degrees(Double(i) * 30))
                        .rotationEffect(.degrees(-Double(i) * 30)) // keep upright
                }
                
                // Center hub
                Circle()
                    .fill(Color.primary.opacity(0.8))
                    .frame(width: 12, height: 12)
                
                // Sweeping hand
                HandShape()
                    .fill(isFinished ? Color.red : Color.accentColor)
                    .frame(width: 4, height: radius - 30)
                    .offset(y: -(radius - 30) / 2)
                    .rotationEffect(handAngle)
                    .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
                    .animation(isRunning ? .linear(duration: 1) : .default, value: remaining)
                
                // Small tip circle on hand
                Circle()
                    .fill(isFinished ? Color.red : Color.accentColor)
                    .frame(width: 8, height: 8)
                    .offset(y: -(radius - 30))
                    .rotationEffect(handAngle)
                    .animation(isRunning ? .linear(duration: 1) : .default, value: remaining)
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

// Simple tick
struct TickMark: View {
    let isMajor: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(Color.primary.opacity(isMajor ? 0.55 : 0.25))
    }
}

// Hand shape – slightly tapered
struct HandShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        
        path.move(to: CGPoint(x: width / 2, y: 0))
        path.addLine(to: CGPoint(x: width, y: height * 0.15))
        path.addLine(to: CGPoint(x: width * 0.7, y: height))
        path.addLine(to: CGPoint(x: width * 0.3, y: height))
        path.addLine(to: CGPoint(x: 0, y: height * 0.15))
        path.closeSubpath()
        return path
    }
}

// MARK: - Preview

#Preview {
    ContentView()
        .frame(width: 480, height: 680)
}

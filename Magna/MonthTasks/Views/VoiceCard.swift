import SwiftUI

/// One thing the voice filled in, shown as a chip under what was heard.
struct VoiceFill: Identifiable, Equatable {
    let id: String
    let symbol: String
    let text: String
}

/// The "Say it" card at the top of the new-quest form: a mic to tap, live bars and words while
/// listening, then what was heard with a chip for each field it filled.
struct VoiceCard: View {
    let listener: SpeechListener
    let filled: [VoiceFill]
    var onMic: () -> Void

    private let examples = [
        "Gym every weekday at 7, remind me 15 minutes before",
        "Pay rent on the 1st of every month, it's important",
        "Call mom tomorrow at 6 in the evening",
        "Water the plants every 3 days",
        "Dentist on Friday at 4:30, remind me a day before",
    ]
    @State private var example = 0

    var body: some View {
        Group {
            switch listener.status {
            case .listening: listening
            case .blocked(let message): blocked(message)
            case .idle: listener.transcript.isEmpty ? AnyView(prompt) : AnyView(heard)
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: listener.status)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: filled)
    }

    // MARK: Idle

    private var prompt: some View {
        Button(action: onMic) {
            HStack(spacing: 14) {
                MicBadge(active: false, level: 0)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Say it instead")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text("\u{201C}\(examples[example])\u{201D}")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .id(example)
                        .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                                removal: .move(edge: .top).combined(with: .opacity)))
                }
                .clipped()
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Say it instead")
        .accessibilityHint("Speak the quest, its day, time, reminder and how often it repeats")
        .task {
            // Rotate through example phrasings so people see what it understands.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3.2))
                withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                    example = (example + 1) % examples.count
                }
            }
        }
    }

    // MARK: Listening

    private var listening: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                MicBadge(active: true, level: listener.level)
                VoiceBars(level: listener.level)
                Spacer(minLength: 0)
                Button(action: onMic) {
                    Text("Done")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(Theme.lime, in: Capsule())
                }
                .buttonStyle(PressableStyle())
            }
            Text(listener.transcript.isEmpty ? "Listening…" : listener.transcript)
                .font(.title3.weight(.semibold))
                .foregroundStyle(listener.transcript.isEmpty ? Color.white.opacity(0.5) : .white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.interpolate)
                .animation(.easeOut(duration: 0.2), value: listener.transcript)
            chips(dark: true)
        }
        .padding(18)
        .card(Theme.ink2)
        .transition(.scale(scale: 0.96).combined(with: .opacity))
    }

    // MARK: After listening

    private var heard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "waveform")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.blue)
                    .padding(.top, 2)
                Text("\u{201C}\(listener.transcript)\u{201D}")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onMic) {
                    Image(systemName: "mic.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 36, height: 36)
                        .background(Theme.lime, in: Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Say it again")
            }
            if filled.isEmpty {
                Text("Didn't catch any details. Try saying a day, a time or how often.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            } else {
                chips(dark: false)
            }
        }
        .padding(16)
        .card()
        .transition(.scale(scale: 0.96).combined(with: .opacity))
    }

    private func blocked(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "mic.slash.fill")
                .foregroundStyle(Quest.boss.fg)
            Text(message)
                .font(.footnote)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Try again", action: onMic)
                .font(.footnote.weight(.semibold))
        }
        .padding(16)
        .card()
    }

    /// One chip per filled field; each pops in as it's understood.
    private func chips(dark: Bool) -> some View {
        FlowLayout(spacing: 6) {
            ForEach(filled) { fill in
                Tag(text: fill.text, symbol: fill.symbol,
                    fg: dark ? Theme.ink : Theme.ink,
                    bg: dark ? Theme.lime : Theme.chipOnBg)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
    }
}

/// The round mic; rings ripple out with your voice while listening.
private struct MicBadge: View {
    let active: Bool
    let level: Float

    var body: some View {
        ZStack {
            if active {
                Circle()
                    .fill(Theme.lime.opacity(0.25))
                    .scaleEffect(1 + CGFloat(level) * 0.55)
                    .animation(.spring(response: 0.18, dampingFraction: 0.6), value: level)
                Circle()
                    .stroke(Theme.lime.opacity(0.5), lineWidth: 1.5)
                    .phaseAnimator([false, true]) { ring, grow in
                        ring.scaleEffect(grow ? 1.6 : 1).opacity(grow ? 0 : 1)
                    } animation: { grow in grow ? .easeOut(duration: 1.2) : .linear(duration: 0) }
            }
            Circle()
                .fill(Theme.lime)
            Image(systemName: "mic.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.ink)
                .symbolEffect(.bounce, value: active)
        }
        .frame(width: 44, height: 44)
    }
}

/// A short row of bars that dance with the microphone level.
private struct VoiceBars: View {
    let level: Float
    private let weights: [CGFloat] = [0.45, 0.8, 1, 0.7, 0.95, 0.55, 0.75]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(weights.indices, id: \.self) { i in
                    let wobble = (sin(t * 9 + Double(i) * 1.3) + 1) / 2
                    let height = 6 + CGFloat(level) * 26 * weights[i] * (0.55 + 0.45 * wobble)
                    Capsule()
                        .fill(Theme.lime)
                        .frame(width: 4, height: height)
                }
            }
            .frame(height: 34)
        }
        .accessibilityHidden(true)
    }
}

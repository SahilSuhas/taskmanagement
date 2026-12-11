import SwiftUI

/// Press and hold to finish a quest, like confirming a payment:
/// a ring fills with rising haptics, then the button flips like a coin into a check.
/// Tap a finished one to reopen it.
struct HoldToCompleteButton: View {
    let isDone: Bool
    let tint: Color
    var onComplete: (CGPoint) -> Void
    var onUndo: () -> Void

    @State private var progress: CGFloat = 0
    @State private var pressing = false
    @State private var justDone = false
    @State private var center: CGPoint = .zero
    @State private var ticks: Task<Void, Never>?

    private let holdTime = 0.7

    var body: some View {
        let showDone = isDone || justDone
        ZStack {
            Circle().fill(showDone ? Theme.lime : Theme.ink2)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(4)
                .opacity(showDone ? 0 : 1)
            if showDone {
                Image(systemName: "checkmark")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
            } else {
                Text(pressing ? "hold…" : "hold")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 76, height: 76)
        .scaleEffect(pressing ? 0.9 : 1)
        .rotation3DEffect(.degrees(showDone ? 360 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { center = CGPoint(x: geo.frame(in: .global).midX, y: geo.frame(in: .global).midY) }
                    .onChange(of: geo.frame(in: .global)) { _, frame in
                        center = CGPoint(x: frame.midX, y: frame.midY)
                    }
            }
        )
        .contentShape(Circle())
        .onLongPressGesture(minimumDuration: holdTime, maximumDistance: 40) {
            finish()
        } onPressingChanged: { isPressing in
            guard !(isDone || justDone) else { return }
            if isPressing {
                withAnimation(.spring(response: 0.25)) { pressing = true }
                withAnimation(.linear(duration: holdTime)) { progress = 1 }
                startTicks()
            } else {
                ticks?.cancel()
                withAnimation(.spring(response: 0.3)) {
                    pressing = false
                    progress = 0
                }
            }
        }
        .simultaneousGesture(TapGesture().onEnded {
            Haptics.tap()
            if isDone {
                onUndo()
            } else if !pressing && !justDone {
                // A quick tap only teases the ring, hinting that it needs a hold.
                withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { progress = 0.15 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    if !pressing { withAnimation(.spring(response: 0.3)) { progress = 0 } }
                }
            }
        })
        .onChange(of: isDone) { _, done in
            if !done {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) {
                    justDone = false
                    progress = 0
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(showDone ? "Done. Double-tap to reopen" : "Hold to complete")
        .accessibilityAction {
            if isDone { onUndo() } else { finish() }
        }
    }

    private func startTicks() {
        ticks?.cancel()
        ticks = Task { @MainActor in
            for step in 1...7 {
                try? await Task.sleep(for: .milliseconds(100))
                if Task.isCancelled { return }
                Haptics.tick(CGFloat(step) / 7)
            }
        }
    }

    private func finish() {
        guard !isDone, !justDone else { return }
        ticks?.cancel()
        withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) {
            pressing = false
            justDone = true
        }
        let point = center
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            onComplete(point)
        }
    }
}

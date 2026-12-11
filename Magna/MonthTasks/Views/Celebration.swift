import SwiftUI
import UIKit
import Observation

/// Shared "something good happened" state: confetti bursts, the metal reward card
/// that flies into the XP chip, and the full-screen moments (level up, day cleared).
@Observable
final class Celebration {
    struct Burst: Identifiable {
        let id = UUID()
        let point: CGPoint
        /// 0 hides the "+XP" pop (the reward card shows it instead).
        let xp: Int
        let colors: [Color]
        let start = Date()
        var count = 70
    }

    enum Moment: Equatable {
        case boss(xp: Int)
        case dayCleared(count: Int)
        case levelUp(level: Int)
    }

    struct Reward: Identifiable, Equatable {
        let id = UUID()
        let quest: Quest
        let title: String
        let xp: Int
        let line: String
        /// Set when this quest pushed the streak up.
        let streak: Int?
        let origin: CGPoint
    }

    enum RewardPhase { case rising, shown, landing }

    var bursts: [Burst] = []
    var moment: Moment?

    var reward: Reward?
    var rewardPhase: RewardPhase = .rising
    /// XP already earned but still riding on the card; the chip adds it when the card lands.
    var pendingXP = 0
    /// The XP chip's frame while it is on screen (Today tab).
    var chipFrame: CGRect?
    /// Fallback landing spot when the chip is not showing.
    var journeyTabFrame: CGRect = .zero
    var chipPulse = 0
    /// The pill's mini card wears the colours of the last card that landed on it.
    var lastQuest: Quest = .main
    var streakPulse = 0
    var tabPulse = 0

    private var queue: [Moment] = []
    private var dwell: DispatchWorkItem?

    var landingTarget: CGRect {
        if let chipFrame, chipFrame.minY > 30 { return chipFrame }
        return journeyTabFrame
    }

    func burst(at point: CGPoint, quest: Quest, count: Int = 70, showXP: Bool = true) {
        var burst = Burst(point: point, xp: showXP ? quest.xp : 0, colors: quest.confetti)
        burst.count = count
        bursts.append(burst)
        let id = burst.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            self?.bursts.removeAll { $0.id == id }
        }
    }

    // MARK: Reward card

    /// Card rises from `origin`, hangs for a beat, then flies into the XP chip.
    func reward(for task: TaskItem, from origin: CGPoint, streak: Int?, then moments: [Moment]) {
        if let current = reward { settle(current) }          // a second finish lands the first card at once
        queue.append(contentsOf: moments)
        let card = Reward(quest: task.quest, title: task.title, xp: task.quest.xp,
                          line: RewardLines.pick(for: task.quest), streak: streak, origin: origin)
        pendingXP += card.xp
        rewardPhase = .rising
        reward = card
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, self.reward?.id == card.id else { return }
            Haptics.heavy()
            withAnimation(.spring(response: 0.62, dampingFraction: 0.68)) { self.rewardPhase = .shown }
        }
        let work = DispatchWorkItem { [weak self] in self?.land() }
        dwell = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
    }

    /// Fly the card into the chip now (tap, flick, or timer).
    func land() {
        guard let card = reward, rewardPhase != .landing else { return }
        dwell?.cancel()
        withAnimation(.spring(response: 0.48, dampingFraction: 0.92)) { rewardPhase = .landing }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            guard let self, self.reward?.id == card.id else { return }
            self.settle(card)
            Haptics.tick(0.9)
            self.nextMoment(after: 0.35)
        }
    }

    private func settle(_ card: Reward) {
        dwell?.cancel()
        withAnimation(.snappy) {
            pendingXP = max(0, pendingXP - card.xp)
            lastQuest = card.quest
            if chipFrame != nil && landingTarget == chipFrame { chipPulse += 1 } else { tabPulse += 1 }
            if card.streak != nil { streakPulse += 1 }
        }
        reward = nil
    }

    // MARK: Moments

    func show(_ moment: Moment) {
        queue.append(moment)
        if reward == nil && self.moment == nil { nextMoment(after: 0.55) }
    }

    func dismissMoment() {
        withAnimation(.easeOut(duration: 0.25)) { moment = nil }
        nextMoment(after: 0.35)
    }

    private func nextMoment(after delay: Double) {
        guard !queue.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.moment == nil, self.reward == nil, !self.queue.isEmpty else { return }
            let moment = self.queue.removeFirst()
            Haptics.heavy()
            withAnimation(.spring(response: 0.55, dampingFraction: 0.7)) { self.moment = moment }
            let screen = UIScreen.main.bounds
            let quest: Quest = { if case .levelUp = moment { return .main }; if case .boss = moment { return .boss }; return .side }()
            self.burst(at: CGPoint(x: screen.midX, y: screen.midY - 120), quest: quest, count: 120, showXP: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in
                guard let self, self.moment == moment else { return }
                self.dismissMoment()
            }
        }
    }
}

struct CelebrationLayer: View {
    @Environment(Celebration.self) private var celebration

    var body: some View {
        ZStack {
            if let reward = celebration.reward {
                RewardStage(reward: reward,
                            phase: celebration.rewardPhase,
                            target: celebration.landingTarget,
                            onLand: { celebration.land() })
                    // It has shrunk onto the pill's mini card by now, so it just hands over.
                    .transition(.identity)
            }
            if let moment = celebration.moment {
                MomentCard(moment: moment)
                    .transition(.opacity)
                    .onTapGesture { celebration.dismissMoment() }
            }
            ForEach(celebration.bursts) { burst in
                ConfettiBurst(burst: burst)
                if burst.xp > 0 {
                    XPPop(xp: burst.xp)
                        .position(x: burst.point.x, y: burst.point.y - 24)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(celebration.moment != nil || celebration.reward != nil)
    }
}

/// Paper confetti: each piece flips (scaled on one axis) as it falls, which reads as 3D.
struct ConfettiBurst: View {
    let burst: Celebration.Burst

    private struct Piece {
        var angle: Double
        var speed: Double
        var spin: Double
        var flip: Double
        var size: CGSize
        var color: Color
        var shape: Int
    }

    @State private var pieces: [Piece] = []

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, _ in
                let t = timeline.date.timeIntervalSince(burst.start)
                guard t < 1.9 else { return }
                let drag = 1 - min(t, 1.2) * 0.4
                for piece in pieces {
                    let x = burst.point.x + cos(piece.angle) * piece.speed * t * drag
                    let y = burst.point.y + sin(piece.angle) * piece.speed * t * drag + 0.5 * 1150 * t * t
                    var ctx = context
                    ctx.opacity = max(0, 1 - max(0, t - 1.1) / 0.8)
                    ctx.translateBy(x: x, y: y)
                    ctx.rotate(by: .radians(piece.spin * t))
                    ctx.scaleBy(x: cos(piece.flip * t * 6), y: 1)
                    let rect = CGRect(x: -piece.size.width / 2, y: -piece.size.height / 2,
                                      width: piece.size.width, height: piece.size.height)
                    let path: Path
                    switch piece.shape {
                    case 0: path = Path(roundedRect: rect, cornerRadius: 2)
                    case 1: path = Path(ellipseIn: rect)
                    default: path = Path(roundedRect: rect, cornerRadius: rect.width / 2)
                    }
                    ctx.fill(path, with: .color(piece.color))
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            pieces = (0..<burst.count).map { _ in
                Piece(angle: Double.random(in: (-Double.pi * 0.95)...(-Double.pi * 0.05)),
                      speed: Double.random(in: 320...860),
                      spin: Double.random(in: -10...10),
                      flip: Double.random(in: 0.6...1.6),
                      size: CGSize(width: Double.random(in: 6...11), height: Double.random(in: 9...16)),
                      color: burst.colors.randomElement() ?? Theme.blue,
                      shape: Int.random(in: 0...2))
            }
        }
    }
}

/// "+30 XP" that pops, then floats up and fades.
struct XPPop: View {
    let xp: Int
    @State private var popped = false
    @State private var risen = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "bolt.fill")
            Text("+\(xp) XP")
        }
        .font(.system(size: 20, weight: .heavy, design: .rounded))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Theme.lime, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
        .scaleEffect(popped ? 1 : 0.3)
        .offset(y: risen ? -110 : -30)
        .opacity(risen ? 0 : (popped ? 1 : 0))
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { popped = true }
            withAnimation(.easeIn(duration: 0.8).delay(0.75)) { risen = true }
        }
    }
}

/// Full-screen card that swings in on the X axis.
struct MomentCard: View {
    let moment: Celebration.Moment
    @State private var shown = false

    private var symbol: String {
        switch moment {
        case .boss: return "flame.fill"
        case .dayCleared: return "checkmark.seal.fill"
        case .levelUp: return "arrow.up.circle.fill"
        }
    }

    private var title: String {
        switch moment {
        case .boss: return "Boss defeated"
        case .dayCleared: return "Day cleared"
        case .levelUp(let level): return "Level \(level)"
        }
    }

    private var subtitle: String {
        switch moment {
        case .boss(let xp): return "That was the big one. +\(xp) XP"
        case .dayCleared(let count): return "All \(count) quests done. Go enjoy the rest of it."
        case .levelUp(let level): return "You're a \(Stats.rank(level: level)) now. \(Stats.xpPerLevel) XP to the next one."
        }
    }

    private var badgeFill: Color {
        switch moment {
        case .boss: return Quest.boss.soft
        case .levelUp: return Theme.blue
        case .dayCleared: return Theme.lime
        }
    }

    private var badgeInk: Color {
        switch moment {
        case .boss: return Quest.boss.tint
        case .levelUp: return .white
        case .dayCleared: return Theme.ink
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.35 : 0).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(badgeInk)
                    .symbolEffect(.bounce, value: shown)
                    .frame(width: 120, height: 120)
                    .background(badgeFill, in: Circle())
                Text(title)
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.body)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                Text("Tap to continue")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted.opacity(0.7))
                    .padding(.top, 4)
            }
            .padding(32)
            .frame(maxWidth: 320)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
            .rotation3DEffect(.degrees(shown ? 0 : 75), axis: (x: 1, y: 0, z: 0), perspective: 0.7)
            .scaleEffect(shown ? 1 : 0.6)
            .opacity(shown ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.62)) { shown = true }
        }
    }
}

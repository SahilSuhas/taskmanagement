import SwiftUI

/// Moves the gift card: rises from the hold button, floats and tilts in the
/// middle of the screen, then shrinks into the XP chip. Tap or flick it up to send it early.
struct RewardStage: View {
    let reward: Celebration.Reward
    let phase: Celebration.RewardPhase
    let target: CGRect
    var onLand: () -> Void

    @State private var drag: CGSize = .zero
    @State private var shownAt = Date()

    var body: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2 + drag.width * 0.25,
                                 y: geo.size.height * 0.42 + drag.height * 0.25)
            let position: CGPoint = {
                switch phase {
                case .rising: return reward.origin
                case .shown: return center
                case .landing: return CGPoint(x: target.midX, y: target.midY)
                }
            }()
            let scale: CGFloat = {
                switch phase {
                case .rising: return 0.2
                case .shown: return 1
                case .landing: return max(0.04, target.width / GiftCard.size.width)
                }
            }()

            ZStack {
                Color.black
                    .opacity(phase == .shown ? 0.22 : 0)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onLand)

                TimelineView(.animation(minimumInterval: nil, paused: phase != .shown)) { timeline in
                    let t = timeline.date.timeIntervalSince(shownAt)
                    // Ease the idle sway in so the card doesn't jump when it arrives.
                    let ramp = phase == .shown ? min(1, max(0, t / 0.9)) : 0
                    let tiltY = sin(t * 1.7) * 8 * ramp + Double(drag.width) / 6
                    let tiltX = cos(t * 1.3) * 4 * ramp - Double(drag.height) / 9
                    GiftCard(reward: reward, tilt: tiltY)
                        .rotation3DEffect(.degrees(tiltY), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                        .rotation3DEffect(.degrees(tiltX), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
                }
                .rotation3DEffect(.degrees(phase == .rising ? 70 : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
                .scaleEffect(scale)
                .opacity(phase == .rising ? 0 : 1)
                .position(position)
                .gesture(
                    DragGesture()
                        .onChanged { drag = $0.translation }
                        .onEnded { value in
                            if value.translation.height < -90 || value.predictedEndTranslation.height < -240 {
                                onLand()
                            } else {
                                withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { drag = .zero }
                            }
                        }
                )
                .onTapGesture(perform: onLand)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(reward.quest == .boss ? "Boss defeated" : "Quest complete"). Plus \(reward.xp) XP. \(reward.line)")
                .accessibilityAction { onLand() }
            }
        }
        .onChange(of: phase) { _, new in
            if new == .shown { shownAt = Date() }
        }
    }
}

/// Colours for a quest's gift card: the card itself and a contrasting satin ribbon.
struct GiftStyle {
    let stops: [Color]
    let ink: Color
    let ribbon: [Color]   // dark, light, mid
    let shadow: Color

    init(_ quest: Quest) {
        switch quest {
        case .boss:     // coral, gold ribbon
            stops = [0xE8431F, 0xFF6A40, 0xFFB08A, 0xFF7A52, 0xD9411E].map { Color(hex: $0) }
            ink = .white
            ribbon = [0xA87622, 0xFFEBB0, 0xE2B653].map { Color(hex: $0) }
            shadow = Quest.boss.tint
        case .main:     // electric blue, lime ribbon
            stops = [0x2449B8, 0x3D6EF5, 0x8FB0FF, 0x4F7BF7, 0x2449B8].map { Color(hex: $0) }
            ink = .white
            ribbon = [0x7F9628, 0xF6FFD2, 0xCFE57A].map { Color(hex: $0) }
            shadow = Theme.blue
        case .side:     // lime, blue ribbon
            stops = [0xB9D150, 0xE4F59D, 0xF8FFE0, 0xD8EC85, 0xA9C240].map { Color(hex: $0) }
            ink = Theme.ink
            ribbon = [0x1F3E9E, 0xAFC3FF, 0x3D6EF5].map { Color(hex: $0) }
            shadow = Color(hex: 0x8EA632)
        case .breather: // pearl, coral ribbon
            stops = [0xCDD1DA, 0xF1F2F6, 0xFFFFFF, 0xE7E3F1, 0xC3C8D2].map { Color(hex: $0) }
            ink = Theme.ink
            ribbon = [0xC23A18, 0xFFC7AE, 0xFF7A52].map { Color(hex: $0) }
            shadow = .black
        }
    }

    var fill: LinearGradient {
        LinearGradient(colors: stops, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Light falls across the middle of the satin, like a real ribbon.
    var satin: LinearGradient {
        LinearGradient(colors: [ribbon[0], ribbon[2], ribbon[1], ribbon[2], ribbon[0]],
                       startPoint: .leading, endPoint: .trailing)
    }
}

/// The reward: a glossy gift card wrapped in a satin ribbon with a bow and a tag.
struct GiftCard: View {
    static let size = CGSize(width: 320, height: 202)
    private static let ribbonX: CGFloat = 246

    let reward: Celebration.Reward
    /// Degrees of sideways tilt; the foil sheen follows it.
    var tilt: Double = 0

    @State private var sweep: CGFloat = -1.4

    var body: some View {
        let style = GiftStyle(reward.quest)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        ZStack(alignment: .topLeading) {
            shape.fill(style.fill)
            SymbolPattern(symbol: reward.quest.symbol)
                .foregroundStyle(style.ink.opacity(0.09))
            // Holographic foil that shifts colour as the card tilts.
            LinearGradient(colors: [Color.pink, .yellow, .mint, .cyan, .purple, .pink].map { $0.opacity(0.28) },
                           startPoint: UnitPoint(x: -0.2 + tilt / 25, y: 0),
                           endPoint: UnitPoint(x: 1.2 + tilt / 25, y: 1))
                .blendMode(.softLight)

            content(style)
                .frame(width: Self.ribbonX - 26, alignment: .leading)

            // Ribbon running top to bottom
            Rectangle()
                .fill(style.satin)
                .frame(width: 30, height: Self.size.height)
                .overlay(
                    HStack {
                        Rectangle().frame(width: 0.8)
                        Spacer()
                        Rectangle().frame(width: 0.8)
                    }
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.horizontal, 3)
                )
                .shadow(color: .black.opacity(0.18), radius: 3, x: 0, y: 0)
                .position(x: Self.ribbonX, y: Self.size.height / 2)

            GiftTag(text: tagText, symbol: reward.streak != nil ? "flame.fill" : nil)
                .rotationEffect(.degrees(9), anchor: .top)
                .position(x: Self.ribbonX + 30, y: 128)
            Path { path in
                path.move(to: CGPoint(x: Self.ribbonX, y: 54))
                path.addQuadCurve(to: CGPoint(x: Self.ribbonX + 28, y: 108),
                                  control: CGPoint(x: Self.ribbonX + 26, y: 70))
            }
            .stroke(style.ribbon[0].opacity(0.8), lineWidth: 1.2)

            Bow(style: style)
                .frame(width: 92, height: 56)
                .scaleEffect(1.25)
                .position(x: Self.ribbonX, y: 46)

            // One glint across the whole card as it arrives.
            GeometryReader { geo in
                LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: geo.size.width * 0.3, height: geo.size.height * 2.4)
                    .rotationEffect(.degrees(22))
                    .offset(x: (sweep + CGFloat(tilt) / 22) * geo.size.width, y: -geo.size.height * 0.7)
                    .blendMode(.overlay)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.5), lineWidth: 1.2))
        .compositingGroup()
        .shadow(color: style.shadow.opacity(0.4), radius: 24, y: 16)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).delay(0.3)) { sweep = 1.5 }
        }
    }

    private var tagText: String {
        if let streak = reward.streak { return "\(streak) days" }
        return Date().formatted(.dateTime.day().month(.abbreviated))
    }

    private func content(_ style: GiftStyle) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(reward.quest == .boss ? "BOSS DEFEATED" : reward.quest.name.uppercased(),
                  systemImage: reward.quest.symbol)
                .font(.system(size: 11, weight: .heavy))
                .tracking(1.3)
                .opacity(0.9)
            Spacer(minLength: 4)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("+\(reward.xp)")
                    .font(.system(size: 54, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                Text("XP")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .opacity(0.85)
            }
            .shadow(color: .black.opacity(style.ink == .white ? 0.18 : 0), radius: 0, y: 1.5)
            Text(reward.line)
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            Text("for \(reward.title)")
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .opacity(0.8)
        }
        .foregroundStyle(style.ink)
        .padding(.leading, 20)
        .padding(.vertical, 18)
        .frame(height: Self.size.height, alignment: .topLeading)
    }
}

/// Satin bow: two loops, two tails, a knot.
private struct Bow: View {
    let style: GiftStyle

    var body: some View {
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { side in
                // tail
                RoundedRectangle(cornerRadius: 3)
                    .fill(style.satin)
                    .frame(width: 13, height: 30)
                    .rotationEffect(.degrees(side * 24), anchor: .top)
                    .offset(x: side * 6, y: 18)
                // loop
                Ellipse()
                    .fill(style.satin)
                    .overlay(Ellipse().inset(by: 7).fill(style.ribbon[0].opacity(0.55)))
                    .frame(width: 40, height: 26)
                    .rotationEffect(.degrees(side * -22))
                    .offset(x: side * 19, y: -2)
                    .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            }
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(style.satin)
                .frame(width: 15, height: 17)
                .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
        }
    }
}

/// Little paper tag hanging off the bow.
private struct GiftTag: View {
    let text: String
    var symbol: String?

    var body: some View {
        VStack(spacing: 3) {
            Circle()
                .strokeBorder(Theme.ink.opacity(0.35), lineWidth: 1)
                .frame(width: 6, height: 6)
            HStack(spacing: 3) {
                if let symbol {
                    Image(systemName: symbol).foregroundStyle(Quest.boss.tint)
                }
                Text(text)
            }
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 7)
        .padding(.top, 4)
        .padding(.bottom, 5)
        .background(Color(hex: 0xFFFDF6), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 2, y: 1.5)
    }
}

/// The quest's symbol tiled on a slant, like gift-wrap print.
private struct SymbolPattern: View {
    let symbol: String

    var body: some View {
        Canvas { context, size in
            guard let mark = context.resolveSymbol(id: 0) else { return }
            let step: CGFloat = 34
            var row = 0
            var y: CGFloat = 10
            while y < size.height + step {
                var x: CGFloat = row % 2 == 0 ? 8 : 8 + step / 2
                while x < size.width + step {
                    context.draw(mark, at: CGPoint(x: x, y: y))
                    x += step
                }
                y += step * 0.8
                row += 1
            }
        } symbols: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .tag(0)
        }
        .allowsHitTesting(false)
    }
}

/// Tiny gift card that lives in the XP pill; the big card lands on it.
struct MiniGiftCard: View {
    let quest: Quest

    var body: some View {
        let style = GiftStyle(quest)
        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
            .fill(style.fill)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(style.satin)
                    .frame(width: 3.5)
                    .offset(x: 22 * 246 / 320 - 1.75)   // same spot as the big card's ribbon
            }
            .overlay(RoundedRectangle(cornerRadius: 3.5, style: .continuous).strokeBorder(.white.opacity(0.5), lineWidth: 0.6))
            .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
            .frame(width: 22, height: 14)
            .shadow(color: style.shadow.opacity(0.35), radius: 2, y: 1)
    }
}

/// Short lines for the card, picked fresh each time.
enum RewardLines {
    static func pick(for quest: Quest, now: Date = Date()) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        if Int.random(in: 0..<10) < 3 {
            if hour < 9, let line = early.randomElement() { return line }
            if hour >= 22, let line = late.randomElement() { return line }
        }
        return pool(for: quest).randomElement() ?? "Nicely done."
    }

    private static func pool(for quest: Quest) -> [String] {
        switch quest {
        case .boss: return [
            "The hard one's down. Everything else is downhill.",
            "You faced the big one and won.",
            "That was the one you kept dodging. Not anymore.",
            "Boss down. Take a breath, you earned it.",
            "Heaviest thing on the list, lifted.",
        ]
        case .main: return [
            "One step closer to the month you planned.",
            "Moved the needle. Keep it moving.",
            "Real progress, not busywork.",
            "The month just got a little lighter.",
            "Solid. That one mattered.",
        ]
        case .side: return [
            "Small win, still a win.",
            "Off the list and out of your head.",
            "Side quest cleared. Loot collected.",
            "Little things add up. This one did.",
            "Tidy work.",
        ]
        case .breather: return [
            "Easy XP. Enjoy the breather.",
            "Light lift, clean finish.",
            "Done and dusted.",
            "A small yes to yourself.",
        ]
        }
    }

    private static let early = ["Up early and already winning.", "Before most people's coffee. Nice."]
    private static let late = ["Late finish, still counts. Sleep well.", "Closing the day strong."]
}

/// A one-off glint across text when `trigger` turns true.
struct ShineSweep: ViewModifier {
    let trigger: Bool
    var color: Color = Theme.blue

    @State private var x: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { geo in
                    LinearGradient(colors: [.clear, color.opacity(0.9), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: geo.size.width * 0.45)
                        .offset(x: x * geo.size.width)
                }
                .mask(content)
                .allowsHitTesting(false)
            }
            .onChange(of: trigger) { _, on in
                guard on else { return }
                x = -0.5
                withAnimation(.easeInOut(duration: 0.9).delay(0.2)) { x = 1.1 }
            }
            .onAppear { x = -1 }
    }
}

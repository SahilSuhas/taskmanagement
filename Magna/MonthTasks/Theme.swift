import SwiftUI
import UIKit

/// Visual language from the references: soft grey ground, white rounded cards,
/// electric blue + lime, a near-black pill for the tab bar, big light numerals.
enum Theme {
    static let bg = Color(hex: 0xECEDF1)
    static let chipOnBg = Color(hex: 0xF6F7F9)
    static let card = Color.white
    static let chip = Color(hex: 0xE7E8EC)
    static let ink = Color(hex: 0x1E1F24)
    static let ink2 = Color(hex: 0x26282E)
    static let muted = Color(hex: 0x8B8E97)
    static let blue = Color(hex: 0x3D6EF5)
    static let lime = Color(hex: 0xE4F59D)
    static let mint = Color(hex: 0xD5F3E4)
    static let greenText = Color(hex: 0x16794F)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

extension View {
    func card(_ color: Color = Theme.card, radius: CGFloat = 28) -> some View {
        background(color, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Small rounded tag, as in the "very important · 50 min" chips.
struct Tag: View {
    let text: String
    var symbol: String? = nil
    var fg: Color = Theme.ink
    var bg: Color = Theme.chipOnBg

    var body: some View {
        HStack(spacing: 5) {
            if let symbol {
                Image(systemName: symbol).font(.caption2.weight(.bold))
            }
            if !text.isEmpty {
                Text(text)
            }
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(fg)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Wraps tags onto a new line when they run out of room.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, width: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            width = max(width, x - spacing)
        }
        return CGSize(width: min(width, maxWidth), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Page-turn used when the calendar changes month.
struct FlipEffect: ViewModifier {
    let angle: Double
    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle),
                              axis: (x: 0, y: 1, z: 0),
                              anchor: angle >= 0 ? .leading : .trailing,
                              perspective: 0.5)
            .opacity(1 - abs(angle) / 90)
    }
}

extension AnyTransition {
    static func flip(_ direction: Double) -> AnyTransition {
        .modifier(active: FlipEffect(angle: 90 * direction), identity: FlipEffect(angle: 0))
    }
}

/// Cards that act as buttons sink a little while pressed.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// "today" capsule that appears once you have moved away from today.
struct TodayPill: View {
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.caption.weight(.bold))
                Text("Today")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Theme.blue)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Color.white, in: Capsule())
        }
        .buttonStyle(PressableStyle())
        .transition(.scale(scale: 0.6).combined(with: .opacity))
        .accessibilityLabel("Back to today")
    }
}

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    /// Rising ticks while a quest is being held.
    static func tick(_ intensity: CGFloat) {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: max(0.2, min(1, intensity)))
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func heavy() {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }
}

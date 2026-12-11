import SwiftUI

/// Tracking across months: level, streak, monthly bars, must-dos vs nice-to-dos, badges.
struct JourneyView: View {
    let tasks: [TaskItem]
    private let cal = Calendar.current

    private var xp: Int { Stats.xp(tasks) }
    private var level: Int { Stats.level(xp: xp) }
    private var thisMonth: [TaskItem] {
        tasks.filter { cal.isDate($0.dueDate, equalTo: Date(), toGranularity: .month) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Your journey")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    Text("Level \(level) · \(Stats.rank(level: level))")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                }
                .padding(.top, 8)

                LevelCard(xp: xp)

                HStack(spacing: 12) {
                    BigTile(title: "Streak",
                            value: Stats.streak(tasks),
                            caption: "days in a row",
                            symbol: "flame.fill",
                            fill: Theme.lime)
                    BigTile(title: "Quests done",
                            value: tasks.filter(\.isDone).count,
                            caption: "all time",
                            symbol: "checkmark.seal.fill",
                            fill: Color.white)
                }

                MonthsChart(tasks: tasks)
                MustVsNiceCard(tasks: thisMonth)
                QuestBreakdown(tasks: thisMonth)
                Badges(tasks: tasks)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
    }
}

/// Blue hero card (reference 1's "Manage your task"), as an XP balance.
struct LevelCard: View {
    let xp: Int
    @State private var shown = false

    var body: some View {
        let level = Stats.level(xp: xp)
        let progress = Stats.levelProgress(xp: xp)
        let toNext = Stats.xpPerLevel - xp % Stats.xpPerLevel
        ZStack(alignment: .topLeading) {
            HStack(alignment: .top, spacing: 22) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 34, height: 90)
                        .offset(y: shown ? CGFloat([40, 70, 10][index]) : 160)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 20)

            VStack(alignment: .leading, spacing: 10) {
                Text("XP balance")
                    .font(.title3.weight(.medium))
                Text("\(xp)")
                    .font(.system(size: 64, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(xp)))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.25))
                    Capsule().fill(Theme.lime)
                        .frame(width: max(8, 220 * (shown ? progress : 0)))
                }
                .frame(width: 220, height: 8)
                Text("\(toNext) XP to Level \(level + 1)")
                    .font(.footnote)
                    .opacity(0.85)
            }
            .padding(22)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
        .background(Theme.blue, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.7).delay(0.1)) { shown = true }
        }
    }
}

struct BigTile: View {
    let title: String
    let value: Int
    let caption: String
    let symbol: String
    let fill: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                Image(systemName: symbol)
                    .foregroundStyle(symbol == "flame.fill" ? Quest.boss.tint : Theme.blue)
            }
            Text("\(value)")
                .font(.system(size: 44, weight: .semibold))
                .monospacedDigit()
            Text(caption)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .card(fill, radius: 26)
    }
}

/// Reference 1's monthly bars, as quests finished in each of the last six months.
struct MonthsChart: View {
    let tasks: [TaskItem]
    @State private var grow = false

    private var data: [(month: Date, count: Int)] {
        let cal = Calendar.current
        let start = cal.startOfMonth(for: Date())
        return (0..<6).reversed().compactMap { back -> (month: Date, count: Int)? in
            guard let month = cal.date(byAdding: .month, value: -back, to: start) else { return nil }
            let count = tasks.filter { $0.isDone && cal.isDate($0.dueDate, equalTo: month, toGranularity: .month) }.count
            return (month: month, count: count)
        }
    }

    var body: some View {
        let points = data
        let peak = max(points.map { $0.count }.max() ?? 1, 1)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Quests done per month")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(points.last?.count ?? 0)")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                    let isNow = index == points.count - 1
                    VStack(spacing: 6) {
                        if isNow {
                            Text("\(point.count) done")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Theme.ink)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Theme.lime, in: Capsule())
                                .fixedSize()
                        }
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isNow ? Theme.blue : Theme.chip)
                            .frame(height: grow ? max(12, 140 * CGFloat(point.count) / CGFloat(peak)) : 12)
                        Text(point.month.formatted(.dateTime.month(.abbreviated)))
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 200, alignment: .bottom)
        }
        .padding(20)
        .card()
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.72).delay(0.1)) { grow = true }
        }
    }
}

/// Needs-vs-wants split, borrowed from spend tracking: Boss + Main vs Side + Breather.
struct MustVsNiceCard: View {
    let tasks: [TaskItem]

    var body: some View {
        let must = tasks.filter { $0.quest.isMustDo }
        let nice = tasks.filter { !$0.quest.isMustDo }
        let total = max(tasks.count, 1)
        VStack(alignment: .leading, spacing: 14) {
            Text("This month: must-dos vs nice-to-dos")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            GeometryReader { geo in
                HStack(spacing: 4) {
                    Capsule().fill(Theme.blue)
                        .frame(width: max(8, (geo.size.width - 4) * CGFloat(must.count) / CGFloat(total)))
                    Capsule().fill(Theme.lime)
                }
            }
            .frame(height: 14)
            HStack(alignment: .top) {
                splitLabel("Must-dos", color: Theme.blue, items: must)
                Spacer()
                splitLabel("Nice-to-dos", color: Theme.lime, items: nice)
            }
        }
        .padding(20)
        .card()
    }

    private func splitLabel(_ title: String, color: Color, items: [TaskItem]) -> some View {
        let done = items.filter(\.isDone).count
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 10, height: 10)
                Text(title).font(.subheadline.weight(.semibold))
            }
            Text(items.isEmpty ? "none yet" : "\(done) of \(items.count) done")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.ink)
    }
}

struct QuestBreakdown: View {
    let tasks: [TaskItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Quest levels this month")
                .font(.headline)
                .foregroundStyle(Theme.ink)
                .padding(.bottom, 8)
            ForEach(Quest.allCases) { quest in
                let items = tasks.filter { $0.quest == quest }
                let done = items.filter(\.isDone).count
                HStack(spacing: 12) {
                    Image(systemName: quest.symbol)
                        .font(.headline)
                        .foregroundStyle(quest.fg)
                        .frame(width: 40, height: 40)
                        .background(quest.soft, in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(quest.name).font(.subheadline.weight(.semibold))
                        Text("\(quest.xp) XP each").font(.caption).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(done)/\(items.count)").font(.subheadline.weight(.semibold)).monospacedDigit()
                        Text("+\(done * quest.xp) XP").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(.vertical, 6)
            }
        }
        .padding(20)
        .card()
    }
}

struct Badges: View {
    let tasks: [TaskItem]

    private struct Badge: Identifiable {
        let id: String
        let symbol: String
        let unlocked: Bool
        let hint: String
    }

    private var badges: [Badge] {
        let cal = Calendar.current
        let done = tasks.filter(\.isDone)
        let streak = Stats.streak(tasks)
        let level = Stats.level(xp: Stats.xp(tasks))
        let months = Dictionary(grouping: tasks) { cal.startOfMonth(for: $0.dueDate) }
        let clearedMonth = months.values.contains { $0.count >= 5 && $0.allSatisfy(\.isDone) }
        return [
            Badge(id: "Boss slayer", symbol: "flame.fill", unlocked: done.contains { $0.quest == .boss }, hint: "Beat a Boss Fight"),
            Badge(id: "On fire", symbol: "bolt.heart.fill", unlocked: streak >= 3, hint: "3-day streak"),
            Badge(id: "Week warrior", symbol: "star.fill", unlocked: streak >= 7, hint: "7-day streak"),
            Badge(id: "Month cleared", symbol: "crown.fill", unlocked: clearedMonth, hint: "Finish a 5+ quest month"),
            Badge(id: "Centurion", symbol: "medal.fill", unlocked: done.count >= 100, hint: "100 quests done"),
            Badge(id: "Machine", symbol: "sparkles", unlocked: level >= 5, hint: "Reach Level 5"),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Badges")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(badges) { badge in
                    VStack(spacing: 8) {
                        BadgeMedal(symbol: badge.symbol, unlocked: badge.unlocked)
                        Text(badge.id)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(badge.unlocked ? Theme.ink : Theme.muted)
                        Text(badge.hint)
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                            .lineLimit(2, reservesSpace: true)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
            }
        }
        .padding(20)
        .card()
    }
}

/// Unlocked medals spin like a coin when tapped; locked ones shake their padlock.
private struct BadgeMedal: View {
    let symbol: String
    let unlocked: Bool

    @State private var flips = 0
    @State private var shakes = 0

    var body: some View {
        Image(systemName: unlocked ? symbol : "lock.fill")
            .font(.title2)
            .foregroundStyle(unlocked ? Theme.ink : Theme.muted.opacity(0.6))
            .frame(width: 56, height: 56)
            .background(unlocked ? Theme.lime : Theme.chipOnBg, in: Circle())
            .rotation3DEffect(.degrees(Double(flips) * 360), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .keyframeAnimator(initialValue: CGFloat(0), trigger: shakes) { view, x in
                view.offset(x: x)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(-6, duration: 0.06)
                    LinearKeyframe(6, duration: 0.08)
                    LinearKeyframe(-4, duration: 0.07)
                    LinearKeyframe(3, duration: 0.06)
                    SpringKeyframe(0, duration: 0.2)
                }
            }
            .contentShape(Circle())
            .onTapGesture {
                if unlocked {
                    Haptics.success()
                    withAnimation(.spring(response: 0.8, dampingFraction: 0.6)) { flips += 1 }
                } else {
                    Haptics.tap()
                    shakes += 1
                }
            }
            .accessibilityAddTraits(.isButton)
    }
}

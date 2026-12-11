import SwiftUI
import SwiftData

struct RootView: View {
    enum Tab: String, CaseIterable {
        case today = "Today"
        case calendar = "Calendar"
        case journey = "Journey"
    }

    @Query(sort: \TaskItem.dueDate) private var allTasks: [TaskItem]
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    @State private var tab: Tab = .today
    @State private var selectedDay = Calendar.current.startOfDay(for: Date())
    @State private var editing: TaskItem?
    @State private var showingNew = false
    @State private var newWithVoice = false
    @State private var celebration = Celebration()

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.bg.ignoresSafeArea()

            Group {
                switch tab {
                case .today:
                    TodayView(tasks: allTasks,
                              selectedDay: $selectedDay,
                              onEdit: { editing = $0 },
                              onAdd: { showingNew = true },
                              openJourney: { withAnimation(.snappy) { tab = .journey } })
                case .calendar:
                    CalendarView(tasks: allTasks,
                                 selectedDay: $selectedDay,
                                 onEdit: { editing = $0 },
                                 onAdd: { showingNew = true },
                                 openDay: { withAnimation(.snappy) { tab = .today } })
                case .journey:
                    JourneyView(tasks: allTasks)
                }
            }
            .transition(.opacity)

            TabBar(tab: $tab, onReselect: { item in
                // Tapping the tab you are on brings you back to today, like scroll-to-top.
                guard item != .journey else { return }
                withAnimation(.snappy) { selectedDay = Calendar.current.startOfDay(for: Date()) }
            }, onAdd: {
                Haptics.tap()
                newWithVoice = false
                showingNew = true
            }, onVoice: {
                // Press and hold + : open the form already listening.
                Haptics.heavy()
                newWithVoice = true
                showingNew = true
            })
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
        .overlay {
            CelebrationLayer().ignoresSafeArea()
        }
        .environment(celebration)
        .sheet(isPresented: $showingNew) {
            TaskEditorView(task: nil, defaultDate: selectedDay, startListening: newWithVoice, onSaved: follow)
        }
        .sheet(item: $editing) { task in
            TaskEditorView(task: task, defaultDate: task.dueDate, onSaved: follow)
        }
        .task {
            await ReminderService.shared.requestPermission()
            refreshRepeats()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshRepeats() }
        }
        .preferredColorScheme(.light)
    }

    /// Keep repeating quests filled in ahead, and the soonest reminders scheduled.
    private func refreshRepeats() {
        RepeatPlanner.fill(context)
        ReminderService.shared.rescheduleAll()
    }

    /// After a save, show the day the quest landed on.
    private func follow(_ task: TaskItem) {
        withAnimation(.snappy) {
            selectedDay = Calendar.current.startOfDay(for: task.dueDate)
            if tab == .journey { tab = .today }
        }
    }
}

/// Dark floating pill (reference 2's bottom panel) with a lime add button.
struct TabBar: View {
    @Binding var tab: RootView.Tab
    var onReselect: (RootView.Tab) -> Void = { _ in }
    var onAdd: () -> Void
    var onVoice: () -> Void = {}
    @Namespace private var namespace
    @Environment(Celebration.self) private var celebration
    @State private var spin = 0.0
    @State private var holding = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(RootView.Tab.allCases, id: \.self) { item in
                Button {
                    Haptics.tap()
                    if tab == item {
                        onReselect(item)
                    } else {
                        withAnimation(.snappy) { tab = item }
                    }
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(tab == item ? Theme.ink : Color.white.opacity(0.55))
                        // A little hop when a tab is picked.
                        .keyframeAnimator(initialValue: CGFloat(1), trigger: tab == item) { view, scale in
                            view.scaleEffect(tab == item ? scale : 1)
                        } keyframes: { _ in
                            SpringKeyframe(0.88, duration: 0.08)
                            SpringKeyframe(1, spring: .bouncy)
                        }
                        // The Journey tab catches the reward card when the XP chip is off screen.
                        .keyframeAnimator(initialValue: CGFloat(1), trigger: item == .journey ? celebration.tabPulse : 0) { view, scale in
                            view.scaleEffect(scale)
                        } keyframes: { _ in
                            SpringKeyframe(1.25, duration: 0.14)
                            SpringKeyframe(1, spring: .bouncy)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .background {
                            if tab == item {
                                Capsule()
                                    .fill(Color.white)
                                    .matchedGeometryEffect(id: "tab", in: namespace)
                            }
                        }
                }
                .buttonStyle(.plain)
                .background {
                    if item == .journey {
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { celebration.journeyTabFrame = geo.frame(in: .global) }
                                .onChange(of: geo.frame(in: .global)) { _, frame in celebration.journeyTabFrame = frame }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Theme.ink)
                .rotationEffect(.degrees(spin))
                .frame(width: 52, height: 52)
                .background(Theme.lime, in: Circle())
                .scaleEffect(holding ? 0.9 : 1)
                .contentShape(Circle())
                .onTapGesture {
                    // Half a turn with a springy overshoot, then the sheet.
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.5)) { spin += 180 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { onAdd() }
                }
                .onLongPressGesture(minimumDuration: 0.4) {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.5)) { spin += 180 }
                    onVoice()
                } onPressingChanged: { pressing in
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { holding = pressing }
                }
                .accessibilityElement()
                .accessibilityLabel("Add quest")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onAdd() }
                .accessibilityAction(named: "Add quest by voice") { onVoice() }
        }
        .padding(6)
        .background(Theme.ink2, in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
    }
}

/// Streak + XP "balance", like a wallet chip.
struct XPChip: View {
    let xp: Int
    let streak: Int

    @Environment(Celebration.self) private var celebration

    /// XP still flying on a reward card isn't counted until it lands here.
    private var shownXP: Int { max(0, xp - celebration.pendingXP) }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Image(systemName: "flame.fill").foregroundStyle(Quest.boss.tint)
                    .symbolEffect(.bounce.up, value: celebration.streakPulse)
                Text("\(streak)")
                    .contentTransition(.numericText(value: Double(streak)))
            }
            Rectangle().fill(Theme.chip).frame(width: 1, height: 18)
            HStack(spacing: 4) {
                MiniGiftCard(quest: celebration.lastQuest)
                    // The reward card shrinks exactly onto this spot.
                    .background {
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { celebration.chipFrame = geo.frame(in: .global) }
                                .onChange(of: geo.frame(in: .global)) { _, frame in celebration.chipFrame = frame }
                                .onDisappear { celebration.chipFrame = nil }
                        }
                    }
                    .keyframeAnimator(initialValue: CGFloat(0), trigger: celebration.chipPulse) { card, t in
                        // Settles in: a small press down, then a springy lift and tilt.
                        card.scaleEffect(1 + t * 0.35).rotationEffect(.degrees(Double(t) * -14))
                    } keyframes: { _ in
                        SpringKeyframe(-0.15, duration: 0.08)
                        SpringKeyframe(1, duration: 0.18, spring: .snappy)
                        SpringKeyframe(0, spring: .bouncy)
                    }
                Text("\(shownXP)")
                    .contentTransition(.numericText(value: Double(shownXP)))
                Text("XP").foregroundStyle(Theme.muted)
            }
        }
        .font(.subheadline.weight(.semibold))
        .monospacedDigit()
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Color.white, in: Capsule())
        .overlay {
            // Lime ring that flashes as the card lands.
            Capsule()
                .stroke(Theme.lime, lineWidth: 3)
                .keyframeAnimator(initialValue: 0.0, trigger: celebration.chipPulse) { ring, glow in
                    ring.opacity(glow).scaleEffect(1 + glow * 0.12)
                } keyframes: { _ in
                    LinearKeyframe(1, duration: 0.08)
                    CubicKeyframe(0, duration: 0.6)
                }
        }
        .keyframeAnimator(initialValue: CGFloat(1), trigger: celebration.chipPulse) { chip, scale in
            chip.scaleEffect(scale)
        } keyframes: { _ in
            SpringKeyframe(1.14, duration: 0.12)
            SpringKeyframe(1, spring: .bouncy)
        }
        .animation(.snappy, value: shownXP)
        .animation(.snappy, value: streak)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(shownXP) XP, \(streak) day streak")
    }
}

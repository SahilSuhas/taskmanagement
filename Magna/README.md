# Magna — monthly task list with reminders (iOS)

The app shows as **Magna** on the home screen. The Xcode project, target and bundle ID are still `MonthTasks`, so existing installs keep their quests.

SwiftUI + SwiftData, iOS 17+, iPhone. No server and no accounts: quests stay on the phone, reminders are local notifications, and voice runs through Apple's speech recognition.

**Needs:** a Mac with Xcode 16 or newer (free from the Mac App Store), an iPhone on iOS 17 or later, and a USB cable for the first install.

## Put it on GitHub
1. On github.com, create an empty repository (no README, no .gitignore, no licence, so the first push isn't rejected).
2. In Terminal, from this folder:
   ```bash
   git init
   git add .
   git commit -m "Magna: gamified monthly quests"
   git branch -M main
   git remote add origin https://github.com/YOUR-USERNAME/YOUR-REPO.git
   git push -u origin main
   ```
The `.gitignore` keeps Xcode's personal settings and build output out of the repository. No signing team or account ID is stored in the project, so it is safe to make public.

## Install it on your iPhone

### Option A: free, with your Apple ID (good for your own phone)
1. Open `MonthTasks.xcodeproj` in Xcode.
2. Xcode → Settings → Accounts → **+** → sign in with your Apple ID.
3. In the project, select the **MonthTasks** target → **Signing & Capabilities** → tick *Automatically manage signing* → Team: *your name (Personal Team)*.
   If Xcode says the bundle identifier isn't available, change `com.sahilramteke.monthtasks` to something unique, like `com.yourname.magna`. (Changing it later makes iOS treat it as a new app, without the old quests.)
4. Plug in the iPhone and unlock it. Tap **Trust** on the phone if asked.
5. On the iPhone: Settings → Privacy & Security → **Developer Mode** → on, then restart the phone when asked. (The option appears after the phone has been connected to Xcode once.)
6. In Xcode's toolbar, pick your iPhone as the run destination and press **Run** (⌘R).
7. First launch only: on the iPhone go to Settings → General → **VPN & Device Management** → your Apple ID → **Trust**. Then open Magna.
8. Allow notifications, and the microphone and speech recognition the first time you use voice.

With a free account the app stops opening after **7 days**. Plug in and press Run again to renew it; your quests stay. A free account can have 3 of your own apps on a phone at once.

### Option B: Apple Developer Program (USD 99 a year): TestFlight or the App Store
Builds last a year (TestFlight builds 90 days), install without a cable, and can go to other people.
1. Join at developer.apple.com/programs, then pick that team in **Signing & Capabilities**.
2. Set a bundle ID you own (for example `com.yourname.magna`) and register the app at appstoreconnect.apple.com → Apps → **+** → New App.
3. In Xcode choose *Any iOS Device (arm64)* as the destination, then Product → **Archive**.
4. In the Organizer window: **Distribute App** → *App Store Connect* → Upload.
5. In App Store Connect → your app → **TestFlight**: add yourself as a tester and install it with the TestFlight app on your iPhone.
6. For the App Store: add screenshots, a description, a privacy policy URL and the privacy answers (Magna collects no data), then **Submit for Review**.

Export compliance is already answered in the project (`ITSAppUsesNonExemptEncryption = NO`), because Magna has no encryption of its own.

### Just trying it?
Pick any iPhone simulator in Xcode and press Run. In the code, open `Views/Previews.swift` and press ⌥⌘↩ to see the screens in Xcode's canvas.

## What it does
- **Today**: day strip for the month, a big daily goal % with a dot per quest, and your quests as cards. Tap your avatar to change your name; tap the empty-day card to add a quest.
- **Hold to complete**: press and hold the dark button. A ring fills with rising haptics, the button flips like a coin into a check and confetti bursts. Tap a done one to reopen it. Tapping or long-pressing the quest's text edits it or opens Mark done / Edit / Delete.
- **Gift card reward**: every finished quest earns a gift card in its quest colour, with a satin ribbon, bow and tag, its XP as the value and a fresh line. It floats and tilts (drag to tilt, tap or flick up to send it early), then shrinks onto the mini gift card in the XP pill, which pops while the XP counts up.
- **Repeating quests**: Repeat → Every day, Weekdays (Mon–Fri), Every week / every N weeks, Every few days (every N days) or Every month, with a preview of the next dates. Each day gets its own copy, so you finish (and earn XP for) each one separately. Copies are kept three weeks ahead and topped up whenever the app opens; missed days aren't back-filled. Editing or deleting one asks "this quest only" or "this and upcoming". A repeat tag shows on the card.
- **Say it instead**: in a new quest, tap *Say it instead* (or press and hold the + in the tab bar to open the form already listening) and speak naturally, e.g. "gym every weekday at 7, remind me 15 minutes before, it's important". Name, date, time, reminder, repeat, quest level and duration fill in live as you talk, with a chip for each. It stops after a short pause; everything stays editable. Recognition runs on the device where the iPhone supports it, and the phrase understanding is local (no server).
- **Quest levels** instead of P0–P3: Boss Fight (50 XP), Main Quest (30), Side Quest (15), Breather (5).
- **Big moments**: Level up and Day cleared cards follow the gift card when you earn them.
- **Calendar**: lime month grid (swipe or arrows to page-turn months). Tap a date to see its quests right under the grid; tap it again to open the day in Today; press and hold for "New quest on this day" / "Open day". Month progress ruler and Boss Fights / Main Quests left below.
- **Back to today**: a Today pill appears once you move away from today; tapping the tab you're on also jumps back.
- **Journey**: XP balance and level, streak, quests done per month for the last 6 months, must-dos vs nice-to-dos, quest levels breakdown, badges (tap an unlocked one to spin it).
- **Reminders**: at time, 5/15/30 min, 1 hour or 1 day before. Mark done or Snooze 10 min from the notification itself. iOS allows 64 pending notifications per app, so the soonest 60 are scheduled and the rest follow as the app is opened.
- **Safety nets**: deleting asks first; Cancel asks before discarding unsaved edits.

## Files
- `Theme.swift`: colours, card style, tags, flow layout, pressable button style, Today pill, haptics
- `Models/TaskItem.swift`: task model, `Quest` levels, XP/level/streak maths
- `Services/ReminderService.swift`: notifications and their actions, capped scheduling
- `Services/RepeatPlanner.swift`: makes upcoming copies of repeating quests, series edits and deletes
- `Services/VoiceParser.swift`: turns a spoken sentence into quest fields (dates, times, reminders, repeats, level, duration)
- `Services/SpeechListener.swift`: microphone + speech recognition with live text and level
- `Views/`: `RootView` (tab bar, XP pill), `TodayView`, `CalendarView`, `JourneyView`, `QuestViews`, `HoldToCompleteButton`, `Celebration` (confetti, reward flow, moments), `RewardCard` (gift card, mini card, reward lines), `TaskEditorView` (form, repeat, voice), `VoiceCard` (mic, live words, filled chips)
- `Views/Previews.swift`: sample quests for Xcode's canvas (App, New quest, Gift cards); debug builds only, kept in memory

import Foundation

/// What a spoken sentence says about a quest. Fields are nil when it wasn't mentioned.
struct ParsedQuest: Equatable {
    var title = ""
    /// The day, plus the time when `hasTime`.
    var date: Date?
    var hasTime = false
    /// Minutes before the due time to remind. 0 = at the time.
    var reminderOffset: Int?
    /// `Repeat` raw value.
    var repeatRaw: Int?
    var repeatInterval = 1
    /// `Quest` raw value: 0 Boss Fight … 3 Breather.
    var questRaw: Int?
    var durationMinutes: Int?

    var isEmpty: Bool {
        title.isEmpty && date == nil && reminderOffset == nil && repeatRaw == nil && questRaw == nil && durationMinutes == nil
    }
}

/// Turns free speech like "gym every weekday at 7am, remind me 15 minutes before, it's important"
/// into quest fields, on the device and without a network. Phrases it recognises are taken out,
/// and whatever is left becomes the title.
enum VoiceParser {
    static func parse(_ spoken: String, now: Date = Date(), calendar: Calendar = .current) -> ParsedQuest {
        var text = Text(spoken)
        var result = ParsedQuest()
        let cal = calendar

        // MARK: Repeat
        let weekday = "(monday|tuesday|wednesday|thursday|friday|saturday|sunday)"
        let month = #"(jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*\.?"#
        if text.take(#"\bevery other day\b"#) != nil {
            result.repeatRaw = 4; result.repeatInterval = 2
        } else if let m = text.take(#"\b(?:every|each) (\#(num)) days?\b"#) {
            let n = Int(number(m[1]) ?? 1)
            result.repeatRaw = n <= 1 ? 1 : 4; result.repeatInterval = max(1, n)
        } else if text.take(#"\b(?:every other week|biweekly|fortnightly)\b"#) != nil {
            result.repeatRaw = 3; result.repeatInterval = 2
        } else if let m = text.take(#"\b(?:every|each) (\#(num)) weeks?\b"#) {
            result.repeatRaw = 3; result.repeatInterval = max(1, Int(number(m[1]) ?? 1))
        } else if text.take(#"\b(?:(?:every|each|on) (?:week ?days?|work ?days?)|weekdays|monday (?:to|through|thru|till|until) friday)\b"#) != nil {
            result.repeatRaw = 2
        } else if text.take(#"\b(?:every|each) (?=\#(weekday)s?\b)"#) != nil
                    || text.find(#"\bon \#(weekday)s\b"#) != nil {
            // Keep the weekday itself so the date finder lands on the next one.
            result.repeatRaw = 3
            _ = text.take(#"(?<=day)s\b"#)
        } else if text.take(#"\b(?:every|each) (?=(?:morning|afternoon|evening|night)\b)"#) != nil {
            result.repeatRaw = 1
        } else if text.take(#"\b(?:every ?day|each day|every single day|daily|once a day)\b"#) != nil {
            result.repeatRaw = 1
        } else if text.take(#"\b(?:every|each) week\b|\bweekly\b|\bonce a week\b"#) != nil {
            result.repeatRaw = 3
        } else if text.take(#"\b(?:every|each) month\b|\bmonthly\b|\bonce a month\b"#) != nil {
            result.repeatRaw = 5
        }

        // MARK: Reminder
        let unit = #"(minutes?|mins?|hours?|hrs?|days?)"#
        let lead = #"(?:(?:and |also )?(?:remind|notify|alert|ping|nudge|warn)(?: me)?(?: about it| of it| about this)?|(?:give|set|send)(?: me)?(?: a)? reminder|with a reminder|reminder)"#
        let early = #"(?:before(?: (?:it'?s due|it starts|the deadline|it|that|then))?|early|earlier|ahead|in advance|prior)"#
        if let m = text.take(#"\b\#(lead)\s+(\#(num))[\s-]*\#(unit)\s+\#(early)\b"#) {
            result.reminderOffset = minutes(m[1], m[2])
        } else if let m = text.take(#"\b(\#(num))[\s-]*\#(unit)\s+\#(early)\b"#) {
            result.reminderOffset = minutes(m[1], m[2])
            _ = text.take(#"\b\#(lead)\b"#)
        } else if let m = text.take(#"\b(?:a |give me a |set a )?(\#(num))[\s-]*\#(unit)\s+(?:early |advance )?(?:reminder|heads up|warning|notice)\b"#) {
            result.reminderOffset = minutes(m[1], m[2])
        } else if text.take(#"\b(?:(?:the|a) (?:day|night) before)\b"#) != nil {
            result.reminderOffset = 1440
            _ = text.take(#"\b\#(lead)\b"#)
        } else if text.take(#"\b\#(lead)\s+(?:me )?(?:at the time|on time|when it'?s due|when due|right then|at that time)\b"#) != nil {
            result.reminderOffset = 0
        } else if text.take(#"\b(?:remind me|reminder|notify me|alert me|ping me)\b"#) != nil {
            // Asked for a reminder without saying when: at the time.
            result.reminderOffset = 0
        }
        if result.reminderOffset != nil {
            // "…and at the time", "on time" said separately from "remind me".
            _ = text.take(#"\b(?:and )?(?:at (?:the )?time|on time|right on time|when it'?s due)\b"#)
        }

        // MARK: Duration
        let durUnit = #"(minutes?|mins?|hours?|hrs?)"#
        if let m = text.take(#"\b(?:it )?(?:takes?|taking|will take|it'?ll take|should take|lasts?|needs?)(?: (?:about|around|roughly|like|maybe|approximately|approx|up to))?\s+(\#(num))[\s-]*\#(durUnit)\b"#)
            ?? text.take(#"\bfor (?:about |around |roughly )?(\#(num))[\s-]*\#(durUnit)\b"#)
            ?? text.take(#"\b(\#(num))[\s-]*\#(durUnit)\s+long\b"#)
            ?? text.take(#"(?<!\bin )(?<!\bwithin )(?<!\bevery )(?<!\beach )\b(\d+(?:\.\d+)?|half an?|an?|one|two|three|four|five|ten|fifteen|twenty|thirty|forty five|ninety)[\s-]*(hours?|hrs?|minutes?|mins?)\b(?! (?:before|early|earlier|ahead|prior|from now|later))"#) {
            result.durationMinutes = minutes(m[1], m[2])
        } else if let m = text.take(#"\b(\#(num))[\s-]*(minute|min|hour|hr)(?=\s+(?:task|job|session|workout|run|walk|call|meeting|chat|review|read|study|practice)\b)"#) {
            result.durationMinutes = minutes(m[1], m[2])
        }

        // MARK: Quest level
        let framing = #"(?:(?:it'?s|its|it is|this is|that'?s|make it|mark it(?: as)?|set it(?: as| to)?|as)(?: an?| the)? )?"#
        // Softer phrases first, so "not urgent" and "low priority" aren't read as urgent / priority.
        // Every level phrase is taken out of the title; the first one found wins.
        let levels: [(Int, String)] = [
            (3, #"\b\#(framing)(?:breather|no rush|no hurry|whenever|low effort|easy one|light one|chill one|super easy|really easy)\b"#),
            (2, #"\b\#(framing)(?:side quest|low priority|minor|not (?:that |very |super |really )?urgent|not (?:that |very |super |really )?important|nice to have|optional|if i (?:have|get) (?:the )?time|small (?:task|thing))\b"#),
            (0, #"\b\#(framing)(?:super |very |really |extremely |most )?(?:urgent(?:ly)?|critical|asap|boss(?: fight| level)?|top priority|highest priority|very important|super important|really important|extremely important|must do|can'?t miss|cannot miss|do (?:it|this) first)\b"#),
            (1, #"\b\#(framing)(?:important|high priority|main quest|priority)\b"#),
        ]
        for (raw, pattern) in levels where text.take(pattern) != nil {
            if result.questRaw == nil { result.questRaw = raw }
        }

        // MARK: Date and time
        let today = cal.startOfDay(for: now)
        var day: Date?
        var time: (h: Int, m: Int)?

        if let m = text.take(#"\bin (\#(num)) (days?|weeks?|months?)\b"#), let n = number(m[1]) {
            let comp: Calendar.Component = m[2].hasPrefix("day") ? .day : m[2].hasPrefix("week") ? .weekOfYear : .month
            day = cal.date(byAdding: comp, value: Int(n), to: today)
        } else if let m = text.take(#"\bin (\#(num)) (minutes?|mins?|hours?|hrs?)\b"#) {
            let later = now.addingTimeInterval(Double(minutes(m[1], m[2])) * 60)
            day = cal.startOfDay(for: later)
            time = (cal.component(.hour, from: later), cal.component(.minute, from: later))
        } else if text.take(#"\b(?:the )?day after tomorrow\b"#) != nil {
            day = cal.date(byAdding: .day, value: 2, to: today)
        } else if text.take(#"\b(?:by |at |before )?(?:the )?end of (?:the |this )?month\b"#) != nil {
            let start = cal.date(from: cal.dateComponents([.year, .month], from: today)) ?? today
            day = cal.date(byAdding: DateComponents(month: 1, day: -1), to: start)
        } else if text.take(#"\b(?:by |at |before )?(?:the )?end of (?:the |this )?week\b"#) != nil {
            day = nextWeekday(6, from: today, cal: cal, allowToday: true)      // Friday
        } else if text.take(#"\b(?:this |on the )?weekend\b"#) != nil {
            day = nextWeekday(7, from: today, cal: cal, allowToday: true)      // Saturday
        } else if text.take(#"\b(?:by |on |for |due |until |till )?(?:tomorrow|tmrw|tmr)\b"#) != nil {
            day = cal.date(byAdding: .day, value: 1, to: today)
        } else if text.take(#"\b(?:by |for |due |until |till )?(?:later )?today\b"#) != nil {
            day = today
        } else if let m = text.take(#"\b(?:(?:on|by|due|until|till|before|for) )?(?:the )?(\d{1,2})(?:st|nd|rd|th)?(?: of)? \#(month)(?:,? (\d{4}))?\b"#)
                    ?? text.take(#"\b(?:(?:on|by|due|until|till|before|for) )?\#(month) (?:the )?(\d{1,2})(?:st|nd|rd|th)?(?:,? (\d{4}))?\b"#) {
            // "18 December" / "December 18th": this year, or next year if it has passed.
            let dayFirst = m[1].first?.isNumber == true
            let dayNum = Int(dayFirst ? m[1] : m[2]) ?? 0
            let monthName = String((dayFirst ? m[2] : m[1]).prefix(3))
            let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
            if let mi = months.firstIndex(of: monthName), (1...31).contains(dayNum) {
                var comps = DateComponents(year: Int(m[3]) ?? cal.component(.year, from: today), month: mi + 1, day: dayNum)
                if var d = cal.date(from: comps) {
                    if m[3].isEmpty && d < today {
                        comps.year = (comps.year ?? 0) + 1
                        d = cal.date(from: comps) ?? d
                    }
                    day = d
                }
            }
        } else if let m = text.take(#"\b(?:(?:on|by|due|until|till|before|this|next|coming|the) )*\#(weekday)(?!'s)\b"#) {
            // Spoken weekdays mean the next one after today ("Monday's meeting" stays in the title).
            let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
            if let i = names.firstIndex(of: m[1]) {
                // A repeating "every Friday" said on a Friday starts today.
                day = nextWeekday(i + 1, from: today, cal: cal, allowToday: result.repeatRaw != nil)
            }
        } else if let m = text.take(#"\b(?:(?:on|by|due|until|till|before) )?(?:the )?(\d{1,2})(?:st|nd|rd|th)(?! (?:of )?(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec))(?: of(?: the| this| every| each)?(?: month)?)?\b"#),
                  let n = Int(m[1]), (1...31).contains(n) {
            // "on the 1st", "by 25th": that day this month, or next month if it has passed.
            let start = cal.date(from: cal.dateComponents([.year, .month], from: today)) ?? today
            for add in 0..<3 {
                guard let month = cal.date(byAdding: .month, value: add, to: start),
                      let range = cal.range(of: .day, in: .month, for: month),
                      let d = cal.date(byAdding: .day, value: min(n, range.count) - 1, to: month) else { continue }
                if d >= today { day = d; break }
            }
        } else if text.take(#"\bnext week\b"#) != nil {
            day = nextWeekday(cal.firstWeekday == 1 ? 2 : cal.firstWeekday, from: today, cal: cal, allowToday: false)
        }

        // Parts of the day, used when no clock time is said.
        var dayPart: (h: Int, m: Int)?
        if text.take(#"\btonight\b"#) != nil { dayPart = (20, 0); if day == nil { day = today } }
        else if text.take(#"\b(?:this |in the |tomorrow )?morning\b"#) != nil { dayPart = (9, 0) }
        else if text.take(#"\b(?:this |in the )?afternoon\b"#) != nil { dayPart = (15, 0) }
        else if text.take(#"\b(?:this |in the )?evening\b"#) != nil { dayPart = (18, 0) }
        else if text.take(#"\b(?:at |around )?(?:noon|midday|lunch ?time|lunch)\b"#) != nil { dayPart = (12, 0) }
        else if text.take(#"\b(?:at |around )?midnight\b"#) != nil { dayPart = (23, 59) }
        else if text.take(#"\b(?:by |before )?(?:the )?end of (?:the )?day\b|\beod\b"#) != nil { dayPart = (17, 0) }
        else if text.take(#"\b(?:at )?night\b"#) != nil { dayPart = (21, 0) }
        // "tomorrow morning" leaves "tomorrow" for the date finder below.

        // Clock times: "at 5", "5:30 pm", "17:00", "at 7 in the evening".
        if let m = text.take(#"\b(?:at |by |around |@)?(\d{1,2})(?::|\.)(\d{2})\s*(a\.?m\.?|p\.?m\.?)?(?=\W|$)"#) {
            time = clock(Int(m[1]) ?? 0, Int(m[2]) ?? 0, m[3], hint: dayPart)
        } else if let m = text.take(#"\b(?:at |by |around |@)?(\d{1,2})\s*(a\.?m\.?|p\.?m\.?|o'?clock)(?=\W|$)"#) {
            time = clock(Int(m[1]) ?? 0, 0, m[2], hint: dayPart)
        } else if let m = text.take(#"\b(?:at|by|around) (\#(clockWord))(?: (thirty|fifteen|forty five|forty-five|45|30|15))?(?=\W|$)"#) {
            let mins = m.count > 2 ? Int(number(m[2]) ?? 0) : 0
            time = clock(Int(number(m[1]) ?? 0), mins, "", hint: dayPart)
        }
        if time == nil, let part = dayPart { time = part }

        // Anything else date-like ("tomorrow", "friday", "15 december", "next monday") via Foundation.
        if day == nil, let found = text.takeDate() {
            day = cal.startOfDay(for: found)
        }
        if day == nil, time != nil {
            // A time with no day: today, or tomorrow if that time has already gone.
            day = today
            if let t = time, let at = cal.date(bySettingHour: t.h, minute: t.m, second: 0, of: today), at < now {
                day = cal.date(byAdding: .day, value: 1, to: today)
            }
        }
        if result.repeatRaw == 2, !Repeat.isWorkday(day ?? today, cal) {
            let d = day ?? today
            day = nextWeekday(2, from: d, cal: cal, allowToday: false)          // Monday
        }
        if let d = day {
            if let t = time {
                result.date = cal.date(bySettingHour: t.h, minute: t.m, second: 0, of: d)
                result.hasTime = true
            } else {
                result.date = d
            }
        }

        result.title = text.leftoverTitle()
        return result
    }

    // MARK: Numbers

    /// Digits or spoken number words, including "a", "an", "half an", "a couple of", "a few".
    static let num = #"\d+(?:\.\d+)?|an?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty|twenty five|thirty|forty|forty five|fifty|sixty|ninety|half an?|half|a couple(?: of)?|couple(?: of)?|a few|few"#
    static let clockWord = #"one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|\d{1,2}"#

    static func number(_ word: String) -> Double? {
        let w = word.trimmingCharacters(in: .whitespaces).lowercased()
        if let d = Double(w) { return d }
        let words: [String: Double] = [
            "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7,
            "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "fifteen": 15, "twenty": 20,
            "twenty five": 25, "thirty": 30, "forty": 40, "forty five": 45, "forty-five": 45, "fifty": 50,
            "sixty": 60, "ninety": 90, "half": 0.5, "half a": 0.5, "half an": 0.5,
            "a couple": 2, "a couple of": 2, "couple": 2, "couple of": 2, "a few": 3, "few": 3,
        ]
        return words[w]
    }

    static func minutes(_ amount: String, _ unit: String) -> Int {
        let n = number(amount) ?? 1
        let u = unit.lowercased()
        if u.hasPrefix("h") { return Int((n * 60).rounded()) }
        if u.hasPrefix("d") { return Int((n * 1440).rounded()) }
        return Int(n.rounded())
    }

    /// 12-hour guesswork: "at 5" for a task means 5 PM unless morning was said.
    static func clock(_ hour: Int, _ minute: Int, _ suffix: String, hint: (h: Int, m: Int)?) -> (h: Int, m: Int) {
        var h = hour % 24
        let s = suffix.lowercased().replacingOccurrences(of: ".", with: "")
        if s.hasPrefix("p"), h < 12 { h += 12 }
        else if s.hasPrefix("a"), h == 12 { h = 0 }
        else if !s.hasPrefix("a") && !s.hasPrefix("p") && h >= 1 && h <= 11 {
            if let hint, hint.h >= 12, h < 12 { h += 12 }          // "at 7 in the evening"
            else if hint == nil && h <= 7 { h += 12 }               // "at 5" → 5 PM
        }
        return (h, min(59, max(0, minute)))
    }

    static func nextWeekday(_ weekday: Int, from day: Date, cal: Calendar, allowToday: Bool) -> Date? {
        if allowToday && cal.component(.weekday, from: day) == weekday { return day }
        return cal.nextDate(after: day, matching: DateComponents(weekday: weekday), matchingPolicy: .nextTime)
    }

    // MARK: Working text

    /// The sentence being picked apart. Matches are blanked out (same length), so what's
    /// left keeps its original capitals for the title.
    struct Text {
        private var original: NSMutableString
        private var lower: NSMutableString

        init(_ s: String) {
            let cleaned = s.replacingOccurrences(of: "\u{2019}", with: "'")
            original = NSMutableString(string: cleaned)
            let low = cleaned.lowercased()
            // Lowercasing can change length for a few scripts; fall back to lowercase titles then.
            lower = NSMutableString(string: (low as NSString).length == (cleaned as NSString).length ? low : cleaned.lowercased())
            if lower.length != original.length { original = NSMutableString(string: low) }
        }

        func find(_ pattern: String) -> NSTextCheckingResult? {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
            return re.firstMatch(in: lower as String, range: NSRange(location: 0, length: lower.length))
        }

        /// Removes the first match and returns its groups ([0] = whole match, missing groups = "").
        mutating func take(_ pattern: String) -> [String]? {
            guard let match = find(pattern) else { return nil }
            var groups: [String] = []
            for i in 0..<match.numberOfRanges {
                let r = match.range(at: i)
                groups.append(r.location == NSNotFound ? "" : lower.substring(with: r))
            }
            blank(match.range)
            return groups
        }

        /// Foundation's date finder, for "tomorrow", weekdays, "15 December", "next Monday"…
        mutating func takeDate() -> Date? {
            guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
            let s = original as String
            guard let match = detector.firstMatch(in: s, range: NSRange(location: 0, length: original.length)),
                  let date = match.date else { return nil }
            var range = match.range
            // Take a leading "on"/"by"/"due"/"this"/"for" with it.
            let before = lower.substring(to: range.location)
            if let lead = before.range(of: #"(?:\b(?:on|by|due|this|for|before|until|till|coming)\s+)+$"#, options: .regularExpression) {
                let len = (String(before[lead.lowerBound...]) as NSString).length
                range = NSRange(location: range.location - len, length: range.length + len)
            }
            blank(range)
            return date
        }

        private mutating func blank(_ range: NSRange) {
            let spaces = String(repeating: " ", count: range.length)
            original.replaceCharacters(in: range, with: spaces)
            lower.replaceCharacters(in: range, with: spaces)
        }

        /// What's left after the recognised phrases, tidied into a title.
        func leftoverTitle() -> String {
            var s = (original as String).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            let lead = #"^(?:\s|[,.:;!-])*(?:(?:hey|hi|ok|okay|so|um+|uh+|er+|hmm+|please|pls|alright|right|and|also|then|now|like|just|basically|actually|maybe|kindly|claude|siri|magna)\b[\s,.:;!-]*|(?:can|could|would|will) you\b\s*|i (?:want|wanna|need|have|got|gotta|should|must|would like|'d like)(?: you)?(?: to)?\b\s*|i'?(?:ve| have) got to\b\s*|i gotta\b\s*|let'?s\b\s*|(?:please )?(?:remember|remind me|don'?t (?:let me )?forget|make sure)(?: to| that i| i)?\b\s*|(?:add|create|make|set(?: up)?|schedule|put|new)(?: me)?(?: an?| the| new)*(?: new)? ?(?:task|quest|reminder|to-?do|item|event|entry)?(?: (?:to|for|called|named|that says|saying|about))?\b[\s:,-]*|(?:a )?(?:task|quest|to-?do)(?: (?:is|to|for|called|named))?\b[\s:,-]*|to\b\s+)"#
            let trail = #"(?:[\s,.;:!-])*(?:\b(?:and|on|at|by|for|with|from|in|the|a|an|to|of|it|it'?s|its|is|this is|which is|that is|also|please|thanks|thank you|then|due|starting|every|each|set|me)\b(?:[\s,.;:!-])*)*$"#
            for _ in 0..<6 {
                let before = s
                s = s.replacingOccurrences(of: lead, with: "", options: [.regularExpression, .caseInsensitive])
                s = s.replacingOccurrences(of: trail, with: "", options: [.regularExpression, .caseInsensitive])
                if s == before { break }
            }
            // Dangling joiners left in the middle by removed phrases: "call mom , and" etc.
            s = s.replacingOccurrences(of: #"\s+([,.;:!?])"#, with: "$1", options: .regularExpression)
            s = s.replacingOccurrences(of: #"(?:,\s*)+(?:and\s+)?(?=,|$)"#, with: "", options: .regularExpression)
            s = s.replacingOccurrences(of: #"\s*,\s*(?:and|also)\s*,?\s*"#, with: ", ", options: [.regularExpression, .caseInsensitive])
            s = s.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!-"))
            guard let first = s.first else { return "" }
            return first.uppercased() + s.dropFirst()
        }
    }
}

import Foundation

// MARK: - Schedule

enum ReminderSchedule: String, CaseIterable, Identifiable {
    case none
    case daily
    case weekly
    case monthly
    case yearly
    case interval

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "One-off"
        case .daily: "Daily"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        case .yearly: "Yearly"
        case .interval: "Interval"
        }
    }
}

// MARK: - Reminder

struct Reminder: Identifiable, Equatable {
    var id: String
    var title: String
    var list: String?
    var pinned: Bool
    var streak: Int
    var schedule: ReminderSchedule
    var time: String?            // "HH:mm", nil = all-day (v2)
    var weekdays: [String]       // mon..sun, for weekly
    var dayOfMonth: Int?         // for monthly
    var interval: Int            // for interval
    var intervalUnit: String      // days | weeks | months
    var startDate: Date?
    var endDate: Date?
    var enabled: Bool
    var notify: Bool
    var snoozeUntil: Date?
    var lastCompleted: Date?

    init(
        id: String = "",
        title: String = "New reminder",
        list: String? = nil,
        pinned: Bool = false,
        streak: Int = 0,
        schedule: ReminderSchedule = .daily,
        time: String? = "09:00",
        weekdays: [String] = [],
        dayOfMonth: Int? = nil,
        interval: Int = 1,
        intervalUnit: String = "days",
        startDate: Date? = nil,
        endDate: Date? = nil,
        enabled: Bool = true,
        notify: Bool = true,
        snoozeUntil: Date? = nil,
        lastCompleted: Date? = nil
    ) {
        self.id = id.isEmpty ? Reminder.slug(from: title) : id
        self.title = title
        self.list = list
        self.pinned = pinned
        self.streak = streak
        self.schedule = schedule
        self.time = time
        self.weekdays = weekdays
        self.dayOfMonth = dayOfMonth
        self.interval = max(1, interval)
        self.intervalUnit = intervalUnit
        self.startDate = startDate
        self.endDate = endDate
        self.enabled = enabled
        self.notify = notify
        self.snoozeUntil = snoozeUntil
        self.lastCompleted = lastCompleted
    }

    static func slug(from title: String) -> String {
        let base = title.lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return base.isEmpty ? UUID().uuidString : base
    }

    // MARK: - Natural language

    static func fromNatural(_ text: String) -> Reminder {
        var title = text
        let lower = text.lowercased()
        var schedule: ReminderSchedule = .daily
        var weekdays: [String] = []
        var interval = 1
        var intervalUnit = "days"
        var startDate: Date? = nil
        var time: String? = nil

        // time: "at 9", "at 9am", "at 9:30 pm"
        if let m = text.range(of: "at\\s+\\d{1,2}(:\\d{2})?\\s*(am|pm)?", options: .regularExpression) {
            let chunk = String(text[m])
            let digits = chunk.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            if let hStr = digits.first, let h = Int(hStr) {
                var hour = h
                let minute = digits.count > 1 ? (Int(digits[1]) ?? 0) : 0
                let low = chunk.lowercased()
                if low.contains("pm") && hour < 12 { hour += 12 }
                if low.contains("am") && hour == 12 { hour = 0 }
                time = String(format: "%02d:%02d", hour, minute)
            }
        }

        // schedule keywords
        if lower.contains("every day") || lower.contains("daily") {
            schedule = .daily
        } else if lower.contains("weekly") || lower.contains("every week") {
            schedule = .weekly
        } else if lower.contains("monthly") || lower.contains("every month") {
            schedule = .monthly
        } else if lower.contains("yearly") || lower.contains("every year") {
            schedule = .yearly
        }
        // weekdays
        let dayNames = ["monday","tuesday","wednesday","thursday","friday","saturday","sunday"]
        let short = ["mon","tue","wed","thu","fri","sat","sun"]
        for (i, name) in dayNames.enumerated() {
            if lower.contains(name) || lower.contains(short[i]) {
                weekdays.append(short[i])
                schedule = .weekly
            }
        }
        // interval
        if let m = lower.range(of: "every\\s+(\\d+)\\s+(day|days|week|weeks|month|months)", options: .regularExpression) {
            let chunk = String(lower[m])
            let nums = chunk.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            if let n = nums.first.flatMap(Int.init) { interval = n }
            if chunk.contains("week") { intervalUnit = "weeks" }
            else if chunk.contains("month") { intervalUnit = "months" }
            else { intervalUnit = "days" }
            schedule = .interval
        }
        // one-off "in N days/weeks"
        if let m = lower.range(of: "in\\s+(\\d+)\\s+(day|days|week|weeks)", options: .regularExpression) {
            let chunk = String(lower[m])
            let nums = chunk.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            if let n = nums.first.flatMap(Int.init) {
                let cal = Calendar.current
                let unit: Calendar.Component = chunk.contains("week") ? .weekOfYear : .day
                startDate = cal.date(byAdding: unit, value: n, to: Date())
                schedule = .none
            }
        }

        // Clean the title by removing the parsed schedule/time phrases.
        var cleaned = title
        let patterns = [
            "at\\s+\\d{1,2}(:\\d{2})?\\s*(am|pm)?",
            "every\\s+\\d+\\s+(day|days|week|weeks|month|months)",
            "every\\s+(day|week|month|year|monday|tuesday|wednesday|thursday|friday|saturday|sunday|mon|tue|wed|thu|fri|sat|sun)",
            "daily|weekly|monthly|yearly",
            "in\\s+\\d+\\s+(day|days|week|weeks)",
        ]
        for p in patterns {
            if let r = cleaned.range(of: p, options: .regularExpression) {
                cleaned.removeSubrange(r)
            }
        }
        cleaned = cleaned.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if cleaned.isEmpty { cleaned = title }
        return Reminder(title: cleaned, list: nil, schedule: schedule, time: time,
                        weekdays: weekdays, interval: interval, intervalUnit: intervalUnit,
                        startDate: startDate, lastCompleted: nil)
    }

    // MARK: - Parsing

    static func parse(_ block: String) -> [Reminder] {
        // Split the block into list items. An item starts at a line whose
        // trimmed form begins with "- ".
        var items: [[String]] = []
        var current: [String]? = nil
        for raw in block.components(separatedBy: "\n") {
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { continue }
            if t.hasPrefix("- ") {
                if let c = current { items.append(c) }
                current = [String(t.dropFirst(2))]
            } else if current != nil {
                current!.append(raw)
            }
        }
        if let c = current { items.append(c) }

        return items.compactMap { lines in
            var dict: [String: Any] = [:]
            // First line may be "key: value" (inline) after the "- ".
            // Subsequent lines are "key: value" indented.
            var allLines = lines
            // If the first line is just a scalar (unlikely), skip.
            for line in allLines {
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.isEmpty { continue }
                if let colon = t.firstIndex(of: ":") {
                    let key = String(t[..<colon]).trimmingCharacters(in: .whitespaces)
                    let rawVal = String(t[t.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                    dict[key] = Self.parseValue(rawVal)
                }
            }
            return Self.from(dict: dict)
        }
    }

    private static func parseValue(_ raw: String) -> Any {
        if raw.isEmpty { return "" }
        if raw == "null" || raw == "~" { return NSNull() }
        if raw == "true" { return true }
        if raw == "false" { return false }
        if raw.hasPrefix("\"") && raw.hasSuffix("\"") && raw.count >= 2 {
            return String(raw.dropFirst().dropLast())
        }
        if raw.hasPrefix("'") && raw.hasSuffix("'") && raw.count >= 2 {
            return String(raw.dropFirst().dropLast())
        }
        if raw.hasPrefix("[") && raw.hasSuffix("]") {
            let inner = String(raw.dropFirst().dropLast())
            return inner.split(separator: ",").map { v in
                v.trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            }.filter { !$0.isEmpty }
        }
        if let n = Int(raw) { return n }
        if let d = Double(raw) { return d }
        return raw
    }

    private static func from(dict: [String: Any]) -> Reminder? {
        guard let title = dict["title"] as? String, !title.isEmpty else {
            // allow id-only items
            if let id = dict["id"] as? String, !id.isEmpty {
                return Reminder(id: id, title: id)
            }
            return nil
        }
        let id = (dict["id"] as? String) ?? ""
        let list = dict["list"] as? String
        let pinned = (dict["pinned"] as? Bool) ?? false
        let streak = (dict["streak"] as? Int) ?? 0
        let scheduleRaw = (dict["schedule"] as? String) ?? "daily"
        let schedule = ReminderSchedule(rawValue: scheduleRaw) ?? .daily
        let time = dict["time"].flatMap { $0 is NSNull ? nil : ($0 as? String) }
        let weekdays = (dict["weekdays"] as? [String]) ?? []
        let dayOfMonth = dict["dayOfMonth"] as? Int
        let interval = (dict["interval"] as? Int) ?? 1
        let intervalUnit = (dict["intervalUnit"] as? String) ?? "days"
        let startDate = parseDate(dict["startDate"])
        let endDate = parseDate(dict["endDate"])
        let enabled = (dict["enabled"] as? Bool) ?? true
        let notify = (dict["notify"] as? Bool) ?? true
        let snoozeUntil = parseDate(dict["snoozeUntil"])
        let lastCompleted = parseDate(dict["lastCompleted"])
        return Reminder(
            id: id, title: title, list: list, pinned: pinned, streak: streak, schedule: schedule, time: time,
            weekdays: weekdays, dayOfMonth: dayOfMonth, interval: interval,
            intervalUnit: intervalUnit, startDate: startDate, endDate: endDate,
            enabled: enabled, notify: notify, snoozeUntil: snoozeUntil,
            lastCompleted: lastCompleted
        )
    }

    private static func parseDate(_ any: Any?) -> Date? {
        guard let any, !(any is NSNull) else { return nil }
        if let s = any as? String {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = iso.date(from: s) { return d }
            iso.formatOptions = [.withInternetDateTime]
            if let d = iso.date(from: s) { return d }
            // date-only
            let df = DateFormatter()
            df.dateFormat = "yyyy-MM-dd"
            df.timeZone = .current
            return df.date(from: s)
        }
        return nil
    }

    // MARK: - Serialization

    func toDict() -> [String: Any] {
        var d: [String: Any] = [:]
        d["id"] = id
        d["title"] = title
        d["schedule"] = schedule.rawValue
        if let time { d["time"] = time } else { d["time"] = "null" }
        if !weekdays.isEmpty { d["weekdays"] = weekdays }
        if let dayOfMonth { d["dayOfMonth"] = dayOfMonth }
        if schedule == .interval {
            d["interval"] = interval
            d["intervalUnit"] = intervalUnit
        }
        if let startDate { d["startDate"] = formatDate(startDate, dateOnly: true) }
        if let endDate { d["endDate"] = formatDate(endDate, dateOnly: true) }
        d["enabled"] = enabled
        d["notify"] = notify
        if let snoozeUntil { d["snoozeUntil"] = formatDateTime(snoozeUntil) } else { /* omit */ }
        if let lastCompleted { d["lastCompleted"] = formatDateTime(lastCompleted) }
        return d
    }

    static func serialize(_ reminders: [Reminder]) -> String {
        // Produces the indented YAML block value (no trailing newline).
        var lines: [String] = []
        for r in reminders {
            lines.append("- id: \(r.id)")
            lines.append("  title: \(yamlString(r.title))")
            if let l = r.list { lines.append("  list: \(yamlString(l))") }
            if r.pinned { lines.append("  pinned: true") }
            if r.streak > 0 { lines.append("  streak: \(r.streak)") }
            lines.append("  schedule: \(r.schedule.rawValue)")
            if let t = r.time {
                lines.append("  time: \(yamlString(t))")
            } else {
                lines.append("  time: null")
            }
            if !r.weekdays.isEmpty {
                lines.append("  weekdays: [\(r.weekdays.map { yamlString($0) }.joined(separator: ", "))]")
            }
            if let d = r.dayOfMonth { lines.append("  dayOfMonth: \(d)") }
            if r.schedule == .interval {
                lines.append("  interval: \(r.interval)")
                lines.append("  intervalUnit: \(yamlString(r.intervalUnit))")
            }
            if let s = r.startDate { lines.append("  startDate: \(formatDateStatic(s, dateOnly: true))") }
            if let e = r.endDate { lines.append("  endDate: \(formatDateStatic(e, dateOnly: true))") }
            lines.append("  enabled: \(r.enabled)")
            lines.append("  notify: \(r.notify)")
            if let s = r.snoozeUntil { lines.append("  snoozeUntil: \(formatDateTimeStatic(s))") }
            if let l = r.lastCompleted { lines.append("  lastCompleted: \(formatDateTimeStatic(l))") }
            // blank line between items for readability
            lines.append("")
        }
        // remove trailing blank
        while lines.last == "" { lines.removeLast() }
        return lines.joined(separator: "\n")
    }

    private static func yamlString(_ s: String) -> String {
        // Quote if contains special chars.
        if s.contains(":") || s.contains("#") || s.contains("\"") || s.isEmpty {
            return "\"\(s.replacingOccurrences(of: "\"", with: "\\\""))\""
        }
        return s
    }

    private static func formatDateStatic(_ d: Date, dateOnly: Bool) -> String {
        let df = DateFormatter()
        df.dateFormat = dateOnly ? "yyyy-MM-dd" : "yyyy-MM-dd"
        df.timeZone = .current
        return df.string(from: d)
    }
    private static func formatDateTimeStatic(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: d)
    }

    private func formatDate(_ d: Date, dateOnly: Bool) -> String { Self.formatDateStatic(d, dateOnly: dateOnly) }
    private func formatDateTime(_ d: Date) -> String { Self.formatDateTimeStatic(d) }

    // MARK: - Recurrence

    var isSnoozed: Bool {
        guard let s = snoozeUntil else { return false }
        return s > Date()
    }

    func nextDue(now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard enabled else { return nil }
        if let end = endDate, now > end { return nil }
        if isSnoozed { return snoozeUntil }
        let start = startDate ?? (lastCompleted ?? now)
        // base date to advance from
        let base = lastCompleted ?? startDate ?? now
        switch schedule {
        case .none:
            // one-off: due once; if lastCompleted set, no more
            if lastCompleted != nil { return nil }
            return applyTime(to: max(base, startDate ?? base), calendar: calendar)
        case .daily:
            return nextDaily(base: base, now: now, calendar: calendar)
        case .weekly:
            return nextWeekly(base: base, now: now, calendar: calendar)
        case .monthly:
            return nextMonthly(base: base, now: now, calendar: calendar)
        case .yearly:
            return nextYearly(base: base, now: now, calendar: calendar)
        case .interval:
            return nextInterval(base: base, now: now, calendar: calendar)
        }
    }

    private func applyTime(to date: Date, calendar: Calendar) -> Date {
        guard let time else { return calendar.startOfDay(for: date) }
        let parts = time.split(separator: ":")
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]) else {
            return calendar.startOfDay(for: date)
        }
        var comps = calendar.dateComponents([.year, .month, .day], from: date)
        comps.hour = h
        comps.minute = m
        comps.second = 0
        return calendar.date(from: comps) ?? date
    }

    private func nextDaily(base: Date, now: Date, calendar: Calendar) -> Date? {
        var candidate = applyTime(to: base, calendar: calendar)
        if candidate < base { candidate = calendar.date(byAdding: .day, value: 1, to: candidate)! }
        while candidate < now {
            candidate = calendar.date(byAdding: .day, value: 1, to: candidate)!
        }
        if let end = endDate, candidate > end { return nil }
        return candidate
    }

    private func nextWeekly(base: Date, now: Date, calendar: Calendar) -> Date? {
        let days = weekdays.isEmpty ? [weekdayName(base, calendar: calendar)] : weekdays
        var candidate = applyTime(to: base, calendar: calendar)
        // advance candidate day by day until it lands on an allowed weekday and >= now
        // start from base's day
        var cur = base
        // ensure not before now
        if candidate < now {
            cur = now
            candidate = applyTime(to: now, calendar: calendar)
        }
        // iterate up to 14 days to find next allowed weekday
        for _ in 0..<14 {
            let name = weekdayName(candidate, calendar: calendar)
            if days.contains(name) && candidate >= now {
                if let end = endDate, candidate > end { return nil }
                return candidate
            }
            candidate = calendar.date(byAdding: .day, value: 1, to: candidate)!
            candidate = applyTime(to: candidate, calendar: calendar)
        }
        return nil
    }

    private func nextMonthly(base: Date, now: Date, calendar: Calendar) -> Date? {
        let dom = dayOfMonth ?? calendar.component(.day, from: base)
        var comps = calendar.dateComponents([.year, .month], from: now)
        comps.day = dom
        let t = time?.split(separator: ":")
        if let t, t.count >= 2 { comps.hour = Int(t[0]); comps.minute = Int(t[1]) }
        var candidate = calendar.date(from: comps) ?? now
        if candidate < now {
            comps.month = (comps.month ?? 1) + 1
            candidate = calendar.date(from: comps) ?? now
        }
        if let end = endDate, candidate > end { return nil }
        return candidate
    }

    private func nextYearly(base: Date, now: Date, calendar: Calendar) -> Date? {
        var comps = calendar.dateComponents([.month, .day], from: base)
        let yearNow = calendar.component(.year, from: now)
        comps.year = yearNow
        let t = time?.split(separator: ":")
        if let t, t.count >= 2 { comps.hour = Int(t[0]); comps.minute = Int(t[1]) }
        var candidate = calendar.date(from: comps) ?? now
        if candidate < now {
            comps.year = yearNow + 1
            candidate = calendar.date(from: comps) ?? now
        }
        if let end = endDate, candidate > end { return nil }
        return candidate
    }

    private func nextInterval(base: Date, now: Date, calendar: Calendar) -> Date? {
        let calComponent: Calendar.Component = intervalUnit == "weeks" ? .weekOfYear : (intervalUnit == "months" ? .month : .day)
        var candidate = applyTime(to: base, calendar: calendar)
        if candidate < base { candidate = calendar.date(byAdding: calComponent, value: interval, to: candidate)! }
        while candidate < now {
            candidate = calendar.date(byAdding: calComponent, value: interval, to: candidate)!
        }
        if let end = endDate, candidate > end { return nil }
        return candidate
    }

    private func weekdayName(_ date: Date, calendar: Calendar) -> String {
        let idx = calendar.component(.weekday, from: date) // 1=Sun
        let names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
        return names[(idx - 1) % 7]
    }

    /// Copies the reminder's time of day onto `comps`, when one is set.
    private func applyTimeComponents(_ comps: inout DateComponents) {
        guard let time else { return }
        let parts = time.split(separator: ":")
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return }
        comps.hour = h
        comps.minute = m
        comps.second = 0
    }

    /// The latest monthly occurrence at or before `now`. Two months are tried
    /// because the target day may already have passed in this one.
    private func monthlyOccurrence(now: Date, day: Int, calendar: Calendar) -> Date? {
        var month = now
        for _ in 0..<2 {
            if let range = calendar.range(of: .day, in: .month, for: month) {
                var comps = calendar.dateComponents([.year, .month], from: month)
                comps.day = min(day, range.count)
                applyTimeComponents(&comps)
                if let date = calendar.date(from: comps), date <= now { return date }
            }
            guard let previous = calendar.date(byAdding: .month, value: -1, to: month) else { return nil }
            month = previous
        }
        return nil
    }

    /// The latest yearly occurrence at or before `now`, anchored on the month
    /// and day of `base`.
    private func yearlyOccurrence(now: Date, base: Date, calendar: Calendar) -> Date? {
        let anchor = calendar.dateComponents([.month, .day], from: base)
        var year = calendar.component(.year, from: now)
        for _ in 0..<2 {
            var comps = DateComponents()
            comps.year = year
            comps.month = anchor.month
            comps.day = anchor.day
            applyTimeComponents(&comps)
            if let date = calendar.date(from: comps), date <= now { return date }
            year -= 1
        }
        return nil
    }

    /// The latest interval occurrence at or before `now`.
    private func intervalOccurrence(base: Date, now: Date, calendar: Calendar) -> Date? {
        let component: Calendar.Component =
            intervalUnit == "weeks" ? .weekOfYear : (intervalUnit == "months" ? .month : .day)
        var previous = applyTime(to: base, calendar: calendar)
        guard previous <= now else { return nil }
        // The counter bounds the walk for a base years in the past; hitting it
        // still leaves a valid past occurrence, which is all a due check needs.
        var steps = 0
        while steps < 5000,
              let next = calendar.date(byAdding: component, value: interval, to: previous),
              next <= now {
            previous = next
            steps += 1
        }
        return previous
    }

    /// The most recent occurrence at or before `now`, or nil when the schedule
    /// has none. `nextDue` is always in the future, so it can never answer
    /// "is this due now"; this can.
    func latestOccurrence(now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard enabled, !isSnoozed else { return nil }
        if let end = endDate, now > end { return nil }
        let base = lastCompleted ?? startDate ?? now
        var result: Date?
        switch schedule {
        case .none:
            guard lastCompleted == nil else { return nil }
            result = applyTime(to: startDate ?? now, calendar: calendar)
        case .daily:
            result = applyTime(to: now, calendar: calendar)
        case .weekly:
            let days = weekdays.isEmpty ? [weekdayName(base, calendar: calendar)] : weekdays
            var day = now
            for _ in 0..<8 {
                if days.contains(weekdayName(day, calendar: calendar)) {
                    result = applyTime(to: day, calendar: calendar)
                    break
                }
                day = calendar.date(byAdding: .day, value: -1, to: day)!
            }
        case .monthly:
            result = monthlyOccurrence(
                now: now,
                day: dayOfMonth ?? calendar.component(.day, from: base),
                calendar: calendar
            )
        case .yearly:
            result = yearlyOccurrence(now: now, base: base, calendar: calendar)
        case .interval:
            result = intervalOccurrence(base: base, now: now, calendar: calendar)
        }
        guard let result, result <= now else { return nil }
        if let end = endDate, result > end { return nil }
        return result
    }

    // MARK: - Mutation

    mutating func advance(now: Date = Date()) {
        let cal = Calendar.current
        if let prev = lastCompleted {
            if cal.isDate(prev, inSameDayAs: now) {
                // same day, keep streak
            } else if let yesterday = cal.date(byAdding: .day, value: -1, to: now),
                      cal.isDate(prev, inSameDayAs: yesterday) {
                streak += 1
            } else {
                streak = 1
            }
        } else {
            streak = 1
        }
        lastCompleted = now
        snoozeUntil = nil
    }

    /// Marks the most recent due occurrence as done (catch-up), so a late
    /// completion doesn't skip the next period.
    mutating func advanceCatchingUp(now: Date = Date(), calendar: Calendar = .current) {
        // `nextDue` is always in the future; completing it would skip the
        // occurrence the user actually missed.
        lastCompleted = latestOccurrence(now: now, calendar: calendar) ?? now
        snoozeUntil = nil
    }

    mutating func skip() {
        lastCompleted = Date()
        streak = 0
        snoozeUntil = nil
    }

    mutating func snooze(until: Date) {
        snoozeUntil = until
    }

    // MARK: - Display

    var scheduleSummary: String {
        switch schedule {
        case .none: return "One-off"
        case .daily: return "Daily" + (time.map { " \($0)" } ?? "")
        case .weekly:
            let days = weekdays.isEmpty ? "" : " " + weekdays.map { $0.capitalized }.joined(separator: ", ")
            return "Weekly" + days + (time.map { " \($0)" } ?? "")
        case .monthly:
            let d = dayOfMonth.map { " day \($0)" } ?? ""
            return "Monthly" + d + (time.map { " \($0)" } ?? "")
        case .yearly: return "Yearly" + (time.map { " \($0)" } ?? "")
        case .interval: return "Every \(interval) \(intervalUnit)" + (time.map { " \($0)" } ?? "")
        }
    }

    /// Whether the latest occurrence has passed and has not been completed.
    func isDue(at now: Date, calendar: Calendar = .current) -> Bool {
        guard enabled, !isSnoozed else { return false }
        guard let due = latestOccurrence(now: now, calendar: calendar) else { return false }
        if let last = lastCompleted, last >= due { return false }
        return true
    }

    var isDue: Bool { isDue(at: Date()) }
}

import Foundation

/// One time limit: during a daily window (it may cross midnight, e.g. 6 pm to 7 am) you may read for at most
/// `limitMinutes`. Time outside every rule is unlimited. `limitMinutes` 0 means no reading in that window.
/// A window whose start and end are equal covers the whole day.
public struct LimitRule: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    /// Minutes after midnight, 0...1439.
    public var start: Int
    public var end: Int
    /// Weekdays (Calendar numbering: 1 = Sunday ... 7 = Saturday) on which a window *starts*.
    /// A 6 pm–7 am rule on Saturday also covers Sunday's early morning.
    public var days: Set<Int>
    public var limitMinutes: Int

    public static let allDays: Set<Int> = Set(1...7)

    public init(id: String = UUID().uuidString, start: Int, end: Int, days: Set<Int> = LimitRule.allDays, limitMinutes: Int) {
        self.id = id; self.start = start; self.end = end; self.days = days; self.limitMinutes = limitMinutes
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        guard let s = c.lenient(Int.self, .start), let e = c.lenient(Int.self, .end), (0..<1440).contains(s), (0..<1440).contains(e) else {
            throw DecodingError.dataCorruptedError(forKey: .start, in: c, debugDescription: "not a time window")
        }
        id = c.lenient(String.self, .id) ?? UUID().uuidString
        start = s; end = e
        days = Set((c.lenient([Lossy<Int>].self, .days) ?? []).compactMap(\.value).filter { (1...7).contains($0) })
        limitMinutes = max(0, c.lenient(Int.self, .limitMinutes) ?? 30)
    }
}

/// A window on the calendar: one run of a rule, from `start` to `end`.
public struct LimitWindow: Hashable, Sendable {
    public var ruleID: String
    public var start: Date
    public var end: Date
    public var limit: TimeInterval
}

/// Seconds read inside one run of one rule. A run is identified by its rule and the day it started, so
/// editing a rule's times never hands back time already used.
public struct LimitUsage: Codable, Hashable, Sendable {
    public var ruleID: String
    public var windowStart: Date
    public var seconds: TimeInterval
    public init(ruleID: String, windowStart: Date, seconds: TimeInterval) { self.ruleID = ruleID; self.windowStart = windowStart; self.seconds = seconds }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        guard let r = c.lenient(String.self, .ruleID), let w = c.lenient(Date.self, .windowStart) else {
            throw DecodingError.dataCorruptedError(forKey: .ruleID, in: c, debugDescription: "incomplete")
        }
        ruleID = r; windowStart = w; seconds = max(0, c.lenient(Double.self, .seconds) ?? 0)
    }
}

/// Reading time limits (Settings › Time limits). Pure data and arithmetic: the app counts the time and enforces it.
public struct ReadingLimits: Codable, Equatable, Sendable {
    public var enabled = false
    public var rules: [LimitRule] = []
    /// Time used in recent windows (older ones are dropped as new time is recorded).
    public var usage: [LimitUsage] = []

    public init() {}
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        enabled = c.lenient(Bool.self, .enabled) ?? false
        rules = (c.lenient([Lossy<LimitRule>].self, .rules) ?? []).compactMap(\.value)
        usage = (c.lenient([Lossy<LimitUsage>].self, .usage) ?? []).compactMap(\.value)
    }

    /// The windows (of every rule) that contain `date`.
    public func activeWindows(at date: Date, calendar: Calendar = .current) -> [LimitWindow] {
        guard enabled else { return [] }
        let today = calendar.startOfDay(for: date)
        var out: [LimitWindow] = []
        for r in rules {
            for back in 0...1 {   // a window that began yesterday may still be running
                guard let day = calendar.date(byAdding: .day, value: -back, to: today),
                      r.days.contains(calendar.component(.weekday, from: day)),
                      let s = Self.time(r.start, on: day, calendar),
                      let e = Self.windowEnd(r, startDay: day, calendar),
                      s <= date, date < e else { continue }
                out.append(LimitWindow(ruleID: r.id, start: s, end: e, limit: TimeInterval(r.limitMinutes) * 60))
            }
        }
        return out
    }

    private static func time(_ minutes: Int, on day: Date, _ cal: Calendar) -> Date? {
        cal.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)
    }
    private static func windowEnd(_ r: LimitRule, startDay: Date, _ cal: Calendar) -> Date? {
        if r.start < r.end { return time(r.end, on: startDay, cal) }
        guard let next = cal.date(byAdding: .day, value: 1, to: startDay) else { return nil }
        return time(r.end, on: next, cal)            // crosses midnight; equal start and end = a full day
    }

    private func used(_ w: LimitWindow, _ cal: Calendar) -> TimeInterval {
        let day = cal.startOfDay(for: w.start)
        return usage.first { $0.ruleID == w.ruleID && $0.windowStart == day }?.seconds ?? 0
    }

    /// Seconds of reading left now. nil = unlimited. Where windows overlap the smaller allowance applies.
    public func remaining(at date: Date, calendar: Calendar = .current) -> TimeInterval? {
        activeWindows(at: date, calendar: calendar).map { max(0, $0.limit - used($0, calendar)) }.min()
    }

    /// Adds reading time to every window running at `date`, and forgets usage that can no longer matter.
    public mutating func record(_ seconds: TimeInterval, at date: Date, calendar: Calendar = .current) {
        guard enabled, seconds > 0 else { return }
        for w in activeWindows(at: date, calendar: calendar) {
            let day = calendar.startOfDay(for: w.start)
            if let i = usage.firstIndex(where: { $0.ruleID == w.ruleID && $0.windowStart == day }) { usage[i].seconds += seconds }
            else { usage.append(LimitUsage(ruleID: w.ruleID, windowStart: day, seconds: seconds)) }
        }
        let cutoff = date.addingTimeInterval(-4 * 86400)
        usage.removeAll { $0.windowStart < cutoff }
    }

    /// When reading is possible again, or nil if it already is.
    public func blockedUntil(at date: Date, calendar: Calendar = .current) -> Date? {
        guard remaining(at: date, calendar: calendar) == 0 else { return nil }
        var t = date
        for _ in 0..<16 {
            let blocking = activeWindows(at: t, calendar: calendar).filter { used($0, calendar) >= $0.limit }
            guard let end = blocking.map(\.end).max() else { return t }
            t = end
            if remaining(at: t, calendar: calendar) != 0 { return t }
        }
        return t
    }

    /// The window that decides the allowance right now (the one with the least left), for display.
    public func decidingWindow(at date: Date, calendar: Calendar = .current) -> LimitWindow? {
        activeWindows(at: date, calendar: calendar).min { max(0, $0.limit - used($0, calendar)) < max(0, $1.limit - used($1, calendar)) }
    }

    /// What is set, what is read and what is left in the window that decides right now. nil = nothing applies.
    public func status(at date: Date, calendar: Calendar = .current) -> (limit: TimeInterval, used: TimeInterval, left: TimeInterval, end: Date)? {
        guard let w = decidingWindow(at: date, calendar: calendar) else { return nil }
        let u = used(w, calendar)
        return (w.limit, u, max(0, w.limit - u), w.end)
    }

    /// True when `new` would let you read more right now than `self` does. While a window applies, edits may only
    /// make things stricter: no switching off, removing, raising, or moving the window away from now.
    public func isLoosening(to new: ReadingLimits, at date: Date, calendar: Calendar = .current) -> Bool {
        guard let old = remaining(at: date, calendar: calendar) else { return false }      // nothing applies: free to edit
        guard let now = new.remaining(at: date, calendar: calendar) else { return true }
        return now > old
    }
}

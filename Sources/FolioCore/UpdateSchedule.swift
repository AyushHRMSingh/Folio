import Foundation

/// How often a series gets new chapters, worked out from the upload dates of its chapters.
/// Several chapters on one day count once (a batch release isn't a faster schedule).
public struct UpdateSchedule: Equatable, Sendable {
    public enum Cadence: Equatable, Sendable {
        case daily, fewPerWeek, weekly, biweekly, monthly
        case everyDays(Int)
        case irregular
    }

    public var cadence: Cadence
    /// Typical days between release days (median of the recent gaps).
    public var intervalDays: Double
    /// 1 = Sunday … 7 = Saturday, when most recent releases landed on the same weekday.
    public var weekday: Int?
    public var lastRelease: Date
    /// Nil when the series is too irregular to guess.
    public var nextExpected: Date?
    /// Whole days past the expected date (0 while it's still on time).
    public var overdueDays: Int
    /// Silent for far longer than usual: probably paused.
    public var onBreak: Bool

    /// "Weekly · Saturdays", "Every ~10 days", "Irregular".
    public var label: String {
        var s: String
        switch cadence {
        case .daily: s = "Daily"
        case .fewPerWeek: s = "A few times a week"
        case .weekly: s = "Weekly"
        case .biweekly: s = "Every two weeks"
        case .monthly: s = "Monthly"
        case .everyDays(let n): s = "Every ~\(n) days"
        case .irregular: s = "Irregular"
        }
        if let w = weekday, cadence == .weekly || cadence == .biweekly {
            s += " · " + Calendar.current.weekdaySymbols[w - 1] + "s"
        }
        return s
    }

    /// One line for the series page: what to expect next.
    public func detail(now: Date = Date(), calendar: Calendar = .current) -> String {
        let since = Self.days(from: lastRelease, to: now, calendar)
        if onBreak {
            return since >= 60 ? "No new chapter in \(since / 30) months. It may be on a break." : "No new chapter in \(since) days. It may be on a break."
        }
        guard let next = nextExpected else { return "New chapters come at no fixed pace." }
        if overdueDays > 0 { return overdueDays == 1 ? "A day later than usual." : "\(overdueDays) days later than usual." }
        let away = Self.days(from: now, to: next, calendar)
        if away <= 0 { return "Next chapter expected today." }
        if away == 1 { return "Next chapter expected tomorrow." }
        return "Next chapter expected around " + next.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()) + "."
    }

    static func days(from a: Date, to b: Date, _ cal: Calendar) -> Int {
        cal.dateComponents([.day], from: cal.startOfDay(for: a), to: cal.startOfDay(for: b)).day ?? 0
    }

    /// Needs at least four distinct release days and an unfinished series; otherwise nil.
    public static func detect(dates: [Date], status: SeriesStatus, now: Date = Date(), calendar: Calendar = .current) -> UpdateSchedule? {
        guard !status.isFinished else { return nil }
        let uniqueDays = Set(dates.filter { $0 <= now }.map { calendar.startOfDay(for: $0) }).sorted()
        guard uniqueDays.count >= 4, let last = uniqueDays.last else { return nil }
        let recent = Array(uniqueDays.suffix(12))
        let gaps = zip(recent, recent.dropFirst()).map { Double(days(from: $0, to: $1, calendar)) }
        let m = median(gaps)
        guard m >= 1 else { return nil }
        let regularity = median(gaps.map { abs($0 - m) }) / m      // 0 = clockwork

        let cadence: Cadence
        if regularity > 0.4 { cadence = .irregular }
        else if m <= 1.5 { cadence = .daily }
        else if m < 5.5 { cadence = m <= 3.5 ? .fewPerWeek : .everyDays(Int(m.rounded())) }
        else if m <= 8.5 { cadence = .weekly }
        else if m >= 12 && m <= 16.5 { cadence = .biweekly }
        else if m >= 26 && m <= 34 { cadence = .monthly }
        else { cadence = .everyDays(Int(m.rounded())) }

        var weekday: Int?
        if cadence == .weekly || cadence == .biweekly {
            let counts = Dictionary(grouping: recent, by: { calendar.component(.weekday, from: $0) }).mapValues(\.count)
            if let top = counts.max(by: { $0.value < $1.value }), Double(top.value) / Double(recent.count) >= 0.6 { weekday = top.key }
        }

        var next: Date?
        if cadence != .irregular {
            var n = calendar.date(byAdding: .day, value: Int(m.rounded()), to: last) ?? last
            if let w = weekday {          // snap to the usual weekday, at most three days either way
                for off in [0, 1, -1, 2, -2, 3, -3] {
                    if let d = calendar.date(byAdding: .day, value: off, to: n), calendar.component(.weekday, from: d) == w { n = d; break }
                }
            }
            next = n
        }
        let slack = max(1.0, m * 0.25)
        let overdue = next.map { max(0, days(from: $0, to: now, calendar) - Int(slack.rounded(.up))) } ?? 0
        let since = Double(days(from: last, to: now, calendar))
        return UpdateSchedule(cadence: cadence, intervalDays: m, weekday: weekday, lastRelease: last,
                              nextExpected: next, overdueDays: overdue, onBreak: since > max(m * 3, 45))
    }

    static func median(_ xs: [Double]) -> Double {
        guard !xs.isEmpty else { return 0 }
        let s = xs.sorted(); let n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }
}

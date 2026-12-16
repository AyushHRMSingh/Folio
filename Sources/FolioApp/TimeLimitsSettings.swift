import FolioCore
import SwiftUI

/// Settings › Time limits: a switch, then any number of rules. Each rule is a daily window, the days it starts on,
/// and how long you may read inside it. Time outside every window is unlimited.
struct SettingsLimits: View {
    @ObservedObject var app: AppModel
    @ObservedObject var library: Library
    @ObservedObject var limits: LimitModel

    init(app: AppModel, library: Library) {
        self.app = app; self.library = library; self.limits = app.limits
    }

    private var on: Binding<Bool> {
        Binding(get: { library.settings.readingLimits.enabled }, set: { v in
            library.settings.readingLimits.enabled = v
            if v, library.settings.readingLimits.rules.isEmpty { library.settings.readingLimits.rules = [Self.newRule()] }
        })
    }

    static func newRule() -> LimitRule { LimitRule(start: 18 * 60, end: 7 * 60, limitMinutes: 30) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SetRow(label: "Reading time limits",
                   hint: "Set how long you may read during a part of the day. Only time with a chapter open counts. Outside every period there is no limit.") {
                MonoSwitch(isOn: on)
            }
            if library.settings.readingLimits.enabled {
                ForEach($library.settings.readingLimits.rules) { $rule in
                    LimitRuleRow(rule: $rule) { library.settings.readingLimits.rules.removeAll { $0.id == rule.id } }
                }
                HStack {
                    TextAction(title: "Add a limit") { library.settings.readingLimits.rules.append(Self.newRule()) }
                    Spacer()
                }
                .padding(.top, 16)
                LimitStatus(app: app, library: library, limits: limits)
            }
        }
        .onAppear { library.limitsNotice = nil }
    }

    /// One line for the Settings list.
    static func summary(_ l: ReadingLimits) -> String {
        guard l.enabled, !l.rules.isEmpty else { return "No limits" }
        if l.rules.count == 1, let r = l.rules.first { return "\(r.limitMinutes == 0 ? "No reading" : LimitModel.duration(TimeInterval(r.limitMinutes) * 60)) \u{00B7} \(clock(r.start)) \u{2013} \(clock(r.end))" }
        return "\(l.rules.count) limits"
    }
    static func clock(_ minutes: Int) -> String { LimitModel.clock(date(minutes)) }
    static func date(_ minutes: Int) -> Date { Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date() }
}

private struct LimitRuleRow: View {
    @Binding var rule: LimitRule
    let remove: () -> Void

    private func time(_ keyPath: WritableKeyPath<LimitRule, Int>) -> Binding<Date> {
        Binding(get: { SettingsLimits.date(rule[keyPath: keyPath]) }, set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            rule[keyPath: keyPath] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text("From").font(.folio(14)).foregroundStyle(Theme.dim)
                DatePicker("", selection: time(\.start), displayedComponents: .hourAndMinute).labelsHidden()
                Text("to").font(.folio(14)).foregroundStyle(Theme.dim)
                DatePicker("", selection: time(\.end), displayedComponents: .hourAndMinute).labelsHidden()
                Spacer()
                TextAction(title: "Remove", destructive: true, action: remove)
            }
            HStack(spacing: 8) {
                ForEach(Self.weekdayOrder, id: \.self) { d in
                    DayToggle(letter: Self.letters[d - 1], on: rule.days.contains(d)) {
                        if rule.days.contains(d) { rule.days.remove(d) } else { rule.days.insert(d) }
                    }
                }
                if rule.days.isEmpty { Text("Pick at least one day").font(.folioMeta).foregroundStyle(Theme.faint).padding(.leading, 6) }
            }
            HStack(spacing: 12) {
                Text("Read for at most").font(.folio(14)).foregroundStyle(Theme.dim)
                MinutesStep(minutes: $rule.limitMinutes)
                Text(rule.start == rule.end ? "in the whole day" : (rule.start > rule.end ? "overnight" : "in that period"))
                    .font(.folio(14)).foregroundStyle(Theme.dim)
            }
        }
        .padding(.vertical, 18)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    /// Weekdays in the order the Mac's calendar starts the week.
    static var weekdayOrder: [Int] {
        let f = Calendar.current.firstWeekday
        return (0..<7).map { (f - 1 + $0) % 7 + 1 }
    }
    static var letters: [String] { Calendar.current.veryShortWeekdaySymbols }
}

private struct DayToggle: View {
    let letter: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(letter).font(.folioMono(12.5, on ? .semibold : .regular))
                .foregroundStyle(on ? Theme.onInk : Theme.dim)
                .frame(width: 28, height: 28)
                .background(Circle().fill(on ? Theme.ink : .clear))
                .overlay(Circle().strokeBorder(on ? Theme.ink : Theme.dim.opacity(0.55), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}

/// Minutes in steps of 5 (0 = no reading at all in that period).
private struct MinutesStep: View {
    @Binding var minutes: Int
    var body: some View {
        HStack(spacing: 15) {
            Button { minutes = max(0, minutes - (minutes > 60 ? 15 : 5)) } label: { Text("\u{2212}") }.buttonStyle(.plain)
            Text(minutes == 0 ? "none" : LimitModel.duration(TimeInterval(minutes) * 60)).frame(minWidth: 62)
            Button { minutes = min(720, minutes + (minutes >= 60 ? 15 : 5)) } label: { Text("+") }.buttonStyle(.plain)
        }
        .font(.system(size: 14.5, weight: .medium, design: .monospaced)).foregroundStyle(Theme.ink)
    }
}

/// What applies right now. While a period is running this is also the rule: limits can only get stricter until it ends.
private struct LimitStatus: View {
    @ObservedObject var app: AppModel
    @ObservedObject var library: Library
    @ObservedObject var limits: LimitModel

    var body: some View {
        let lim = library.settings.readingLimits
        VStack(alignment: .leading, spacing: 8) {
            if let s = lim.status(at: Date()) {
                Text("You\u{2019}ve set \(LimitModel.duration(s.limit)). You\u{2019}ve read \(LimitModel.duration(s.used)). \(LimitModel.duration(s.left)) left until \(LimitModel.clock(s.end)).")
                    .font(.folio(14)).foregroundStyle(Theme.ink)
                Text("Until then limits can only be made stricter: you can\u{2019}t switch them off, remove one or raise it. A limit set below what you\u{2019}ve read locks Folio until \(LimitModel.clock(s.end)). Time already read is never reset.")
                    .font(.folioMeta).foregroundStyle(Theme.faint)
            } else {
                Text("No limit applies right now. When one does, it can only be made stricter until its period ends, and time read is never reset.")
                    .font(.folioMeta).foregroundStyle(Theme.faint)
            }
            if let n = library.limitsNotice {
                Text(n).font(.folioMeta).foregroundStyle(Theme.ink)
            }
        }
        .padding(.top, 18)
    }
}

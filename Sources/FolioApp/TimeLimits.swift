import AppKit
import FolioCore
import SwiftUI

/// Counts reading time and enforces the limits set in Settings › Time limits.
/// Time counts only while a chapter is open in the reader, Folio is in front and not locked. Browsing is free.
/// When the allowance for the current window is used up, a quiet screen covers Folio until the window ends.
@MainActor
final class LimitModel: ObservableObject {
    /// Set while reading is not allowed; the time it is allowed again.
    @Published private(set) var blockedUntil: Date?
    /// Seconds of reading left in the current window (nil = unlimited right now). Updates once a second.
    @Published private(set) var left: TimeInterval?

    private let library: Library
    weak var app: AppModel?
    private var timer: Timer?
    private var lastTick = Date()
    /// Reading time counted since the last write to the settings file.
    private var pending: TimeInterval = 0
    private var windowSignature: [String] = []
    private var warned: String?
    private var keyMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    #if FOLIO_QA
    /// The QA harness runs Folio in the background on purpose, so "in front" isn't required there.
    private let needsFront = ProcessInfo.processInfo.environment["FOLIO_DEBUG"] == nil
    #else
    private let needsFront = true
    #endif

    init(library: Library) {
        self.library = library
        tick()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        resignObserver = NotificationCenter.default.addObserver(forName: NSApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.flush() }
        }
    }

    var limits: ReadingLimits { library.settings.readingLimits }
    var blocked: Bool { blockedUntil != nil }

    /// Reading right now: a chapter is open, Folio is in front and not locked.
    private var isReading: Bool {
        guard let app, app.reader != nil, !app.lock.locked, !blocked else { return false }
        if needsFront {
            guard NSApp.isActive, let w = app.window, w.isVisible, !w.isMiniaturized, w.occlusionState.contains(.visible) else { return false }
        }
        return true
    }

    private func tick() {
        let now = Date()
        let dt = min(max(now.timeIntervalSince(lastTick), 0), 5)      // a sleeping Mac or a stalled run loop doesn't count
        defer { lastTick = now }
        let lim = limits
        guard lim.enabled, !lim.rules.isEmpty else {
            pending = 0; windowSignature = []
            if left != nil { left = nil }
            if blocked { unblock() }
            return
        }
        // A new window began (or one ended): settle the time counted so far against the old ones.
        let sig = lim.activeWindows(at: now).map { "\($0.ruleID)@\($0.start.timeIntervalSince1970)" }.sorted()
        if sig != windowSignature { flush(at: lastTick); windowSignature = sig }
        if blocked {
            if limits.remaining(at: now) != 0 { unblock() } else { if let u = limits.blockedUntil(at: now), u != blockedUntil { blockedUntil = u } }
        }
        if isReading { pending += dt }
        let rem = limits.remaining(at: now).map { max(0, $0 - pending) }
        if left != rem { left = rem }
        guard let r = rem else { return }
        if r <= 0 {
            flush(at: now)
            block(at: now)
        } else {
            if r <= 300, let w = limits.decidingWindow(at: now) {
                let key = "\(w.ruleID)@\(w.start.timeIntervalSince1970)"
                if warned != key, app?.reader != nil { warned = key; app?.status = "\(Int((r / 60).rounded(.up))) minutes of reading left until \(Self.clock(w.end))." }
            }
            if pending >= 15 { flush(at: now) }
        }
    }

    /// Writes the counted time into the settings (kept apart so the file isn't rewritten every second).
    func flush(at date: Date? = nil) {
        guard pending > 0 else { return }
        library.settings.readingLimits.record(pending, at: date ?? lastTick)
        pending = 0
    }

    private func block(at now: Date) {
        guard !blocked else { return }
        blockedUntil = limits.blockedUntil(at: now) ?? now.addingTimeInterval(60)
        if let r = app?.reader { r.autoScroll = false }
        app?.closeReader()
        installKeys()
    }

    private func unblock() {
        blockedUntil = nil
        warned = nil
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
    }

    /// While the screen is up, no key reaches what is underneath (⌘Q still quits).
    private func installKeys() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] e in
            MainActor.assumeIsolated {
                guard let self, self.blocked, !(self.app?.lock.locked ?? false) else { return e }
                if e.modifierFlags.intersection([.command, .control, .option]) == .command, e.charactersIgnoringModifiers == "q" { return e }
                return nil
            }
        }
    }

    // MARK: words

    static func clock(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }

    /// "Reading is available again at 7:00 AM" (with the day when it isn't today).
    static func again(_ d: Date, now: Date = Date()) -> String {
        if Calendar.current.isDate(d, inSameDayAs: now) { return clock(d) }
        if Calendar.current.isDateInTomorrow(d) { return "tomorrow at " + clock(d) }
        return d.formatted(.dateTime.weekday(.wide)) + " at " + clock(d)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let m = Int((seconds / 60).rounded(.up))
        if m < 60 { return "\(m) min" }
        return m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) min"
    }

    /// Dev only (QA harness): count `seconds` of reading in the current windows, as if it had been read.
    func debugUse(_ seconds: TimeInterval) { library.settings.readingLimits.record(seconds, at: Date()) }
}

/// Covers the whole window while the allowance is used up. Always in the view tree so it can watch the model.
struct LimitOverlay: View {
    @ObservedObject var model: LimitModel
    var body: some View {
        if let until = model.blockedUntil { LimitScreen(model: model, until: until).transition(.opacity) }
    }
}

private struct LimitScreen: View {
    @ObservedObject var model: LimitModel
    let until: Date
    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Image(systemName: "hourglass").font(.folio(44, .ultraLight)).foregroundStyle(Theme.dim)
            Text("That\u{2019}s enough for now").font(.folio(22, .medium)).foregroundStyle(Theme.ink).padding(.top, 22)
            Text("You\u{2019}ve used your reading time for this period.\nReading is available again \(LimitModel.again(until)).")
                .font(.folio(14)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).lineSpacing(3)
                .padding(.top, 12)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .contentShape(Rectangle())
        .onTapGesture {}                     // nothing under the screen can be clicked
    }
}

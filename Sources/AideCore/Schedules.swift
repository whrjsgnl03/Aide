import Foundation

/// 정해진 시간에 알려 주기(remind) 또는 일 시키기(task)
public struct ScheduledTask: Codable, Equatable, Identifiable, Sendable {
    public enum Repeat: String, Codable, CaseIterable, Sendable { case none, daily, weekdays, weekly }
    public enum Kind: String, Codable, Sendable { case remind, task }
    public var id: String
    public var at: Date
    public var repeats: Repeat
    public var kind: Kind
    public var text: String

    public init(id: String = Schedules.newId(), at: Date, repeats: Repeat = .none, kind: Kind, text: String) {
        self.id = id; self.at = at; self.repeats = repeats; self.kind = kind; self.text = text
    }
}

public enum Schedules {
    public static var defaultURL: URL { AideFiles.url("schedules") }
    /// 맥이 꺼져 있었거나 잠들어 놓친 '일'은 이만큼 늦었으면 하지 않는다 (알림은 늦게라도 알려 준다)
    public static let staleTask: TimeInterval = 3 * 3600

    public static func newId() -> String { String(UUID().uuidString.prefix(6)).lowercased() }

    public static func load(_ url: URL = defaultURL) -> [ScheduledTask] { AideFiles.load([ScheduledTask].self, from: url) ?? [] }
    public static func save(_ list: [ScheduledTask], to url: URL = defaultURL) throws { try AideFiles.save(list, to: url) }

    /// 반복이면 now 보다 뒤인 다음 시각
    public static func next(_ t: ScheduledTask, after now: Date, calendar: Calendar = .current) -> Date? {
        var d = t.at
        for _ in 0..<800 {
            switch t.repeats {
            case .none: return nil
            case .daily, .weekdays: d = calendar.date(byAdding: .day, value: 1, to: d)!
            case .weekly: d = calendar.date(byAdding: .day, value: 7, to: d)!
            }
            if t.repeats == .weekdays, calendar.isDateInWeekend(d) { continue }
            if d > now { return d }
        }
        return nil
    }

    public struct Due: Equatable {
        public var fire: [ScheduledTask]      // 지금 할 것 (late 는 늦은 것)
        public var late: Set<String>
        public var remaining: [ScheduledTask]
        public var changed: Bool
    }

    /// 때가 된 것을 꺼내고, 반복은 다음 시각으로 옮긴다
    public static func due(_ list: [ScheduledTask], now: Date, calendar: Calendar = .current) -> Due {
        var fire: [ScheduledTask] = [], late = Set<String>(), rest: [ScheduledTask] = [], changed = false
        for t in list {
            guard t.at <= now else { rest.append(t); continue }
            changed = true
            let lateBy = now.timeIntervalSince(t.at)
            if t.kind == .remind || lateBy < staleTask {
                fire.append(t)
                if lateBy > 120 { late.insert(t.id) }
            }
            if let n = next(t, after: now, calendar: calendar) { var u = t; u.at = n; rest.append(u) }
        }
        return Due(fire: fire, late: late, remaining: rest.sorted { $0.at < $1.at }, changed: changed)
    }

    /// AI 가 준 시각: "2026-12-07T23:00", "2026-12-07 23:00", "23:00"(오늘, 지났으면 내일) 또는 in_minutes
    public static func parseWhen(at: String?, inMinutes: Double?, now: Date, calendar: Calendar = .current) -> Date? {
        if let m = inMinutes, m > 0 { return now.addingTimeInterval(m * 60) }
        guard var s = at?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        if let iso = ISO8601DateFormatter().date(from: s) { return iso }   // 시간대까지 적힌 경우
        s = s.replacingOccurrences(of: "T", with: " ")
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = calendar; f.timeZone = calendar.timeZone
        for fmt in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm"] {
            f.dateFormat = fmt
            if let d = f.date(from: s) { return d }
        }
        f.dateFormat = "HH:mm"
        if let t = f.date(from: s) {
            let c = calendar.dateComponents([.hour, .minute], from: t)
            guard var d = calendar.date(bySettingHour: c.hour!, minute: c.minute!, second: 0, of: now) else { return nil }
            if d <= now { d = calendar.date(byAdding: .day, value: 1, to: d)! }
            return d
        }
        return nil
    }

    /// 사람이 읽는 시각 ("12월 7일 (월) 23:00", 매일이면 "매일 23:00")
    public static func describe(_ t: ScheduledTask, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.calendar = calendar; f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: AppLanguage.current == .ko ? "ko_KR" : "en_US")
        f.dateFormat = "HH:mm"
        let time = f.string(from: t.at)
        switch t.repeats {
        case .daily: return L("매일 \(time)", "every day \(time)")
        case .weekdays: return L("평일 \(time)", "weekdays \(time)")
        case .weekly:
            f.dateFormat = "EEEE"
            return L("매주 \(f.string(from: t.at)) \(time)", "every \(f.string(from: t.at)) \(time)")
        case .none:
            f.dateFormat = AppLanguage.current == .ko ? "M월 d일 (E) HH:mm" : "MMM d (E) HH:mm"
            return f.string(from: t.at)
        }
    }
}

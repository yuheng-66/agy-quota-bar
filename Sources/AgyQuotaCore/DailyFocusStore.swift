import Foundation

public struct FocusItem: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    public var title: String
    public var isDone: Bool

    public init(id: String = UUID().uuidString, title: String, isDone: Bool = false) {
        self.id = id
        self.title = title
        self.isDone = isDone
    }
}

public struct DailyFocusState: Equatable, Codable, Sendable {
    public static let maxItems = 3

    public var dateKey: String
    public var items: [FocusItem]

    public init(dateKey: String, items: [FocusItem] = []) {
        self.dateKey = dateKey
        self.items = Array(items.prefix(Self.maxItems))
    }

    public var completedCount: Int {
        items.filter(\.isDone).count
    }

    public var canAddMore: Bool {
        items.count < Self.maxItems
    }

    public static func key(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    /// Returns a fresh empty state when the calendar day has advanced past `dateKey`.
    public func normalized(for now: Date = Date(), calendar: Calendar = .current) -> DailyFocusState {
        let todayKey = Self.key(for: now, calendar: calendar)
        if dateKey == todayKey { return self }
        return DailyFocusState(dateKey: todayKey, items: [])
    }

    public mutating func add(_ rawTitle: String, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        self = normalized(for: now, calendar: calendar)
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, canAddMore else { return false }
        items.append(FocusItem(title: title))
        return true
    }

    public mutating func toggle(id: String) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isDone.toggle()
    }

    public mutating func remove(id: String) {
        items.removeAll { $0.id == id }
    }
}

public enum DailyFocusStore {
    private static let defaultsKey = "dailyFocusStateV1"

    public static func load(
        from defaults: UserDefaults = .standard,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> DailyFocusState {
        let todayKey = DailyFocusState.key(for: now, calendar: calendar)
        guard let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(DailyFocusState.self, from: data) else {
            return DailyFocusState(dateKey: todayKey, items: [])
        }
        let fresh = decoded.normalized(for: now, calendar: calendar)
        if fresh.dateKey != decoded.dateKey {
            save(fresh, to: defaults)
        }
        return fresh
    }

    public static func save(_ state: DailyFocusState, to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: defaultsKey)
        }
    }
}

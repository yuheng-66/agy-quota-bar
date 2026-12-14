public enum QuotaThresholds {
    public static func crossings(from previous: Int?, to remaining: Int) -> [Int] {
        guard let previous else { return [] }
        return [20, 5].filter { previous >= $0 && remaining < $0 }
    }
}

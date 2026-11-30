import Foundation
import GRDB

/// Storage is always kg, metres and seconds. These types convert at the edges (input and display).
enum WeightUnit: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case kg, lbs

    static let kgPerPound = 0.45359237

    func fromKg(_ kg: Double) -> Double { self == .kg ? kg : kg / Self.kgPerPound }
    func toKg(_ value: Double) -> Double { self == .kg ? value : value * Self.kgPerPound }
    var label: String { self == .kg ? "kg" : "lb" }
}

enum DistanceUnit: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case km, mi

    static let metresPerMile = 1609.344

    func fromMetres(_ m: Double) -> Double { self == .km ? m / 1000 : m / Self.metresPerMile }
    func toMetres(_ value: Double) -> Double { self == .km ? value * 1000 : value * Self.metresPerMile }
    var label: String { rawValue }
}

enum Format {
    /// "102.5", "100", "0.25". Uses the device's decimal separator, at most 2 decimals.
    static func number(_ value: Double, maxDecimals: Int = 2) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = maxDecimals
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// Accepts "102.5" and "102,5" whatever the device locale. Empty or invalid gives nil.
    static func parseNumber(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let v = Double(cleaned), v.isFinite else { return nil }
        return v
    }

    static func parseInt(_ text: String) -> Int? {
        let cleaned = text.trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty else { return nil }
        return Int(cleaned)
    }

    /// "1:30" -> 90, "1:01:40" -> 3700, "45" -> 45 seconds. Invalid gives nil.
    static func parseDuration(_ text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.count <= 3 else { return nil }
        var total = 0
        for (i, part) in parts.enumerated() {
            guard let n = Int(part), n >= 0 else { return nil }
            if i > 0 && n >= 60 { return nil }
            total = total * 60 + n
        }
        return total
    }

    /// 90 -> "1:30", 3700 -> "1:01:40".
    static func duration(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%d:%02d", m, sec)
    }

    /// 3700 -> "1h 1min", 300 -> "5min", 40 -> "40s". For workout lengths.
    static func workoutLength(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600, m = (s % 3600) / 60
        if h > 0 { return "\(h)h \(m)min" }
        if m > 0 { return "\(m)min" }
        return "\(s)s"
    }

    static func weight(_ kg: Double, unit: WeightUnit) -> String {
        "\(number(unit.fromKg(kg), maxDecimals: 1)) \(unit.label)"
    }

    /// Volume rounded to whole units with a thin grouping: "4 820 kg".
    static func volume(_ kg: Double, unit: WeightUnit) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return "\(f.string(from: NSNumber(value: unit.fromKg(kg).rounded())) ?? "0") \(unit.label)"
    }

    static func restLabel(_ seconds: Int?) -> String {
        guard let seconds, seconds > 0 else { return String(localized: "Rest off") }
        return String(localized: "Rest \(duration(seconds))")
    }
}

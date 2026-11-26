import Foundation

/// Money is always integer minor units (cents). ZAR only in v1 (D10/D20).
public enum TDMoney {
    /// "R7 532.80" — space thousands (SA style), point decimal. The separator is a
    /// non-breaking space so an amount never wraps mid-number.
    public static func zar(_ minor: Int64) -> String {
        let neg = minor < 0
        let abs = Swift.abs(minor)
        let whole = abs / 100
        let cents = abs % 100
        let grouped = group(String(whole))
        return (neg ? "\u{2212}" : "") + "R" + grouped + "." + String(format: "%02d", cents)
    }

    /// Signed display: "+R32,000.00" / "−R412.30". Zero → "R0.00".
    public static func zarSigned(_ minor: Int64, positivePrefix: String = "+") -> String {
        if minor > 0 { return positivePrefix + zar(minor) }
        return zar(minor)
    }

    /// Compact calendar-cell amount: "95", "1.2k". Drops decimals.
    public static func compact(_ minor: Int64) -> String {
        let whole = abs(minor) / 100
        if whole < 1000 { return String(whole) }
        let k = Double(whole) / 1000.0
        let s = k < 10 ? String(format: "%.1f", k) : String(format: "%.0f", k)
        return s.hasSuffix(".0") ? String(s.dropLast(2)) + "k" : s + "k"
    }

    /// Whole-rand amounts render without cents in lists of upcoming bills.
    public static func zarCompactWhole(_ minor: Int64) -> String {
        if minor % 100 == 0 { return "R" + group(String(minor / 100)) }
        return zar(minor)
    }

    /// Parse a keypad string ("45", "45.5", "45.50") to minor units. Nil if empty/invalid.
    public static func parseMinor(_ text: String) -> Int64? {
        let t = text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard !t.isEmpty, t.count <= 12 else { return nil }
        let parts = t.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        guard let whole = Int64(parts[0].isEmpty ? "0" : String(parts[0])) else { return nil }
        var cents: Int64 = 0
        if parts.count == 2 {
            let frac = String(parts[1])
            guard frac.count <= 2, frac.allSatisfy({ $0.isNumber }) else { return nil }
            cents = Int64(frac.isEmpty ? "0" : frac) ?? 0
            if frac.count == 1 { cents *= 10 }
        }
        return whole * 100 + cents
    }

    private static func group(_ digits: String) -> String {
        var out = ""
        for (i, ch) in digits.reversed().enumerated() {
            if i > 0 && i % 3 == 0 { out = "\u{00A0}" + out }
            out = String(ch) + out
        }
        return out
    }
}

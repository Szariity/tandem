import Foundation

/// Focus domain — adaptive Pomodoro (05-focus-pomodoro.md §4–5).
public enum TDSegmentKind: String, Equatable, Codable { case focus, shortBreak = "short_break", longBreak = "long_break" }

public struct TDSegment: Equatable, Codable {
    public var kind: TDSegmentKind
    public var seconds: Int
    public init(kind: TDSegmentKind, seconds: Int) { self.kind = kind; self.seconds = seconds }
}

public struct TDFocusProfile: Equatable, Codable {
    public var focusMin: Int        // F — preferred focus length, 15–50, default 25
    public var breakRatio: Double   // r — break seconds per focus second, default 0.20
    public var samples: Int
    public init(focusMin: Int = 25, breakRatio: Double = 0.20, samples: Int = 0) {
        self.focusMin = focusMin; self.breakRatio = breakRatio; self.samples = samples
    }
}

public enum FocusEngine {
    /// §4 — plans [focus, break, focus, …, focus]; always ends on focus; sums exactly to B.
    public static func planSession(budgetMin B: Int, profile p: TDFocusProfile = TDFocusProfile()) -> [TDSegment] {
        let F = min(50, max(15, p.focusMin))
        if B < 15 { return [TDSegment(kind: .focus, seconds: B * 60)] }
        if B <= F + 10 { return [TDSegment(kind: .focus, seconds: B * 60)] }

        let S = min(12, max(3, Int((Double(F) * p.breakRatio).rounded())))
        let longEvery = 4, longMin = 15

        var n = max(2, Int((Double(B + S) / Double(F + S)).rounded()))
        var longs = 0, shorts = 0, K = 0, f = 0
        var iter = 0
        while iter < 10 {
            iter += 1
            longs = (n - 1) / longEvery
            shorts = (n - 1) - longs
            K = shorts * S + longs * longMin
            f = (B - K) / n
            if f > 50 { n += 1; continue }
            if f < 15 && n > 1 { n -= 1; continue }
            break
        }
        // leftover minutes spread one at a time over earliest focus segments
        var focusLens = Array(repeating: f, count: n)
        var leftover = B - K - n * f
        var i = 0
        while leftover > 0 && i < n {
            focusLens[i] += 1; leftover -= 1; i += 1
        }
        var segs: [TDSegment] = []
        var focusSeen = 0
        for idx in 0..<n {
            segs.append(TDSegment(kind: .focus, seconds: focusLens[idx] * 60))
            focusSeen += 1
            if idx < n - 1 {
                let isLong = focusSeen % longEvery == 0
                segs.append(TDSegment(kind: isLong ? .longBreak : .shortBreak,
                                      seconds: (isLong ? longMin : S) * 60))
            }
        }
        return segs
    }

    /// §5 — adapt profile from a finished session's outcome.
    public static func updateProfile(_ p: inout TDFocusProfile,
                                     cleanFocus: Int, brokenFocus: Int,
                                     breaksSkipped: Int, breaksExtended: Int, breakCount: Int,
                                     rating: String?, alreadySteppedToday: Bool) {
        let total = cleanFocus + brokenFocus
        guard total > 0 else { return }
        p.samples += 1
        let halfBreaks = max(1, breakCount / 2)
        if breaksExtended >= halfBreaks && breakCount > 0 { p.breakRatio = min(0.30, p.breakRatio + 0.02) }
        if breaksSkipped >= halfBreaks && breakCount > 0 { p.breakRatio = max(0.12, p.breakRatio - 0.02) }
        guard !alreadySteppedToday else { return }
        if cleanFocus * 100 >= total * 80 && breaksSkipped >= halfBreaks && breakCount > 0 {
            p.focusMin = min(50, p.focusMin + 5)
        } else if brokenFocus == 0 && rating == "longer" {
            p.focusMin = min(50, p.focusMin + 5)
        } else if brokenFocus * 100 >= total * 50 || rating == "tooLong" {
            p.focusMin = max(15, p.focusMin - 5)
        }
    }
}

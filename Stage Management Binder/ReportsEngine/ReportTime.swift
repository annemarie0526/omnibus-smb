import Foundation

/// Reads the times and durations people type into reports, and formats run times.
nonisolated enum ReportTime {
    /// Seconds after midnight for a typed clock time: "3:04pm", "3:04 PM", "3:04:10 pm", "15:04", "~5:15 pm".
    /// Without am/pm, hours are read as 24-hour. Returns `nil` if it can't be read.
    static func clockSeconds(_ text: String) -> Int? {
        var value = text.lowercased().replacingOccurrences(of: "~", with: "").replacingOccurrences(of: " ", with: "")
        var meridiem: String?
        for suffix in ["am", "pm", "a", "p"] where value.hasSuffix(suffix) {
            meridiem = String(suffix.prefix(1))
            value.removeLast(suffix.count)
            break
        }
        guard var parts = numbers(value), (2...3).contains(parts.count) else { return nil }
        if parts.count == 2 { parts.append(0) }
        var (hour, minute, second) = (parts[0], parts[1], parts[2])
        guard minute < 60, second < 60 else { return nil }
        if let meridiem {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (meridiem == "p" ? 12 : 0)
        }
        guard hour < 24 else { return nil }
        return hour * 3600 + minute * 60 + second
    }

    /// Seconds in a typed duration: "34:11" (minutes:seconds) or "1:02:11" (hours:minutes:seconds).
    static func durationSeconds(_ text: String) -> Int? {
        guard let parts = numbers(text.replacingOccurrences(of: " ", with: "")) else { return nil }
        switch parts.count {
        case 2 where parts[1] < 60: return parts[0] * 60 + parts[1]
        case 3 where parts[1] < 60 && parts[2] < 60: return parts[0] * 3600 + parts[1] * 60 + parts[2]
        default: return nil
        }
    }

    /// Total runtime = show down − show start (Decision 33). A show that ends after midnight still works.
    static func runtime(start: String, down: String) -> Int? {
        guard let start = clockSeconds(start), let down = clockSeconds(down) else { return nil }
        return (down - start + 86_400) % 86_400
    }

    /// "2:12:21" for runs of an hour or more, "34:11" otherwise.
    static func format(_ seconds: Int) -> String {
        let (h, m, s) = (seconds / 3600, seconds % 3600 / 60, seconds % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// "3:55 pm", the way times are typed in reports.
    static func clockText(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let (hour, minute) = (parts.hour ?? 0, parts.minute ?? 0)
        return String(format: "%d:%02d %@", (hour + 11) % 12 + 1, minute, hour < 12 ? "am" : "pm")
    }

    /// "3:55–4:01 pm", or "11:58 am–12:04 pm" when am/pm differ.
    static func clockRange(_ start: Date, _ end: Date, calendar: Calendar = .current) -> String {
        let (from, to) = (clockText(start, calendar: calendar), clockText(end, calendar: calendar))
        if from.suffix(2) == to.suffix(2) { return "\(from.dropLast(3))–\(to)" }
        return "\(from)–\(to)"
    }

    /// Whole minutes, rounded: "55 min" under an hour, "1:10" from an hour up.
    static func minutesText(_ interval: TimeInterval) -> String {
        let minutes = Int((max(interval, 0) / 60).rounded())
        return minutes < 60 ? "\(minutes) min" : String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    private static func numbers(_ text: String) -> [Int]? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        let values = parts.compactMap { $0.allSatisfy(\.isNumber) && !$0.isEmpty ? Int($0) : nil }
        return values.count == parts.count ? values : nil
    }
}

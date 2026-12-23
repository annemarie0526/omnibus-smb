import Foundation

// The rules behind highlighting a line in the script (Decision 92): who is speaking, which printed lines a
// highlight covers, and which words. Plain text and geometry with no PDF or UI, so every rule is unit-tested.

/// Finds the character speaking a line, from the name printed at the start of the speech.
nonisolated enum ScriptSpeaker {
    /// A character name printed at the start of a line.
    struct Heading: Equatable {
        /// Position in the list of names searched; `nil` when the script names someone who isn't in it.
        let nameIndex: Int?
        /// The name as printed, e.g. "VALERE".
        let printed: String
        /// The rest of the line, without the name or the punctuation after it.
        let rest: String
    }

    /// The speaker of the last of `lines` (in reading order): the nearest name printed at or above it. A name that
    /// isn't in `names` still ends the search, so a line is never credited to whoever spoke before that person.
    static func find(in lines: [String], names: [String], showName: String) -> Heading? {
        for line in lines.reversed() {
            if let heading = heading(of: line, names: names, showName: showName) { return heading }
        }
        return nil
    }

    /// The name at the start of a line, or `nil` if the line only continues a speech. Case and accents are ignored
    /// when comparing ("VALERE" is Valère), but a name inside dialogue isn't a heading: in capitals it must not be
    /// followed by "!", "?" or an apostrophe, and otherwise it must be followed by ":", "(", "[" or ". ", or be alone.
    static func heading(of line: String, names: [String], showName: String) -> Heading? {
        let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        // A full name, longest first so "Mariane" wins over "Mari".
        let ordered = names.indices.sorted { names[$0].count > names[$1].count }
        for index in ordered {
            let name = names[index].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, line.count >= name.count, same(String(line.prefix(name.count)), name) else { continue }
            let printed = String(line.prefix(name.count)), after = line.dropFirst(name.count)
            if let next = after.first, next.isLetter || next.isNumber { continue }
            guard isHeading(printed: printed, after: after) else { continue }
            return Heading(nameIndex: index, printed: printed, rest: trimmed(after))
        }
        return capitalsHeading(of: line, names: names, showName: showName)
    }

    /// A line starting with 1–3 words in capitals: a shortened name ("HARP.", or "JACQUES" for Master Jacques), or
    /// someone who isn't in `names`.
    private static func capitalsHeading(of line: String, names: [String], showName: String) -> Heading? {
        var words: [Substring] = []
        for word in line.split(whereSeparator: \.isWhitespace) {
            guard isCapitals(word) else { break }
            words.append(word)
            if let last = word.last, ".:,".contains(last) { break }
        }
        guard (1...3).contains(words.count), let first = words.first, let last = words.last,
              !words.contains(where: { $0.contains("!") || $0.contains("?") }) else { return nil }
        func bare(_ word: Substring) -> String { word.trimmingCharacters(in: .punctuationCharacters) }
        // Speech, not a name: "I DO love you", "I'LL go", "HARPAGON'S money box".
        let opening = bare(first).replacingOccurrences(of: "’", with: "'")
        if opening.count == 1 || opening.hasPrefix("I'") || opening.hasSuffix("'S") { return nil }
        // Headers that aren't people, such as "ACT ONE" or the play's title at the top of each page.
        if notPeople.contains(bare(first)) || same(words.map(bare).joined(separator: " "), showName) { return nil }

        for count in stride(from: words.count, through: 1, by: -1) {
            let part = words.prefix(count), text = part.map(bare).joined(separator: " ")
            guard text.count >= 3, text != "THE", let end = part.last else { continue }
            let isShortened = end.last == "." || end.last == ":"
            let matches = names.indices.filter { index in
                let nameWords = names[index].split(whereSeparator: \.isWhitespace).map(String.init)
                return nameWords.contains { same($0, text) } || (isShortened && starts(names[index], with: text))
            }
            if matches.count == 1 {
                return Heading(nameIndex: matches[0], printed: text, rest: trimmed(line[end.endIndex...]))
            }
        }
        // Not in the list. A single-letter word in capitals ("I") belongs to the speech, not the name.
        var person = words
        while person.count > 1, bare(person[person.count - 1]).count == 1 { person.removeLast() }
        let printed = person.map(bare).joined(separator: " ")
        guard printed.filter(\.isLetter).count >= 3 else { return nil }
        return Heading(nameIndex: nil, printed: printed, rest: trimmed(line[(person.last ?? last).endIndex...]))
    }

    private static let notPeople: Set<String> = ["ACT", "SCENE", "PROLOGUE", "EPILOGUE", "END", "INTERMISSION",
                                                 "BLACKOUT", "CURTAIN", "LIGHTS"]

    private static func isHeading(printed: String, after: Substring) -> Bool {
        let next = after.first { !$0.isWhitespace }
        if isCapitals(printed[...]) { return next.map { !"!?'’".contains($0) } ?? true }
        guard let next else { return true }
        // "Firs. Isn't here yet." is a heading; "…my old friend / Firs." is the end of a sentence.
        if next == "." { return !trimmed(after).isEmpty }
        return ":([".contains(next)
    }

    private static func isCapitals(_ word: Substring) -> Bool {
        word.contains(where: \.isLetter) && !word.contains(where: \.isLowercase) && !word.contains(where: \.isNumber)
    }

    /// Drops the space and punctuation between a name and the speech; keeps "(aside)".
    private static func trimmed(_ text: Substring) -> String {
        String(text.drop { $0.isWhitespace || ".:,-–—".contains($0) }).trimmingCharacters(in: .whitespaces)
    }

    private static func same(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    private static func starts(_ name: String, with text: String) -> Bool {
        name.range(of: text, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil
    }
}

/// Works out which printed lines, and how much of each, a highlight covers. Everything is in points on the
/// displayed page, measured from the top left.
nonisolated enum HighlightRegion {
    /// Part of one line.
    struct Span: Equatable {
        let line: Int
        let minX: CGFloat
        let maxX: CGFloat
        /// A tap, or a stroke too short to pick a word: take the whole line.
        var isWholeLine: Bool { maxX - minX < 3 }
    }

    /// A stroke flatter than this follows a single line, however much the hand wobbles.
    static let flatHeight: CGFloat = 10
    /// How far above or below a line a stroke can be and still count as on it.
    static let reach: CGFloat = 12

    /// `lines` are the printed lines' boxes, top to bottom. Strokes on the same line are joined into one span.
    static func spans(strokes: [[CGPoint]], lines: [CGRect]) -> [Span] {
        var found: [Int: (CGFloat, CGFloat)] = [:]
        func add(_ line: Int, _ minX: CGFloat, _ maxX: CGFloat) {
            let old = found[line] ?? (minX, maxX)
            found[line] = (min(old.0, minX), max(old.1, maxX))
        }
        func nearest(_ y: CGFloat) -> Int? {
            lines.indices.filter { abs(lines[$0].midY - y) <= max(reach, lines[$0].height / 2) }
                .min { abs(lines[$0].midY - y) < abs(lines[$1].midY - y) }
        }
        for stroke in strokes {
            guard let start = stroke.first, let end = stroke.last,
                  let minX = stroke.map(\.x).min(), let maxX = stroke.map(\.x).max(),
                  let minY = stroke.map(\.y).min(), let maxY = stroke.map(\.y).max() else { continue }
            let middle = stroke.map(\.y).reduce(0, +) / CGFloat(stroke.count)
            let inside = lines.indices.filter { (minY...maxY).contains(lines[$0].midY) }
            if maxY - minY < flatHeight {
                if let line = nearest(middle) { add(line, minX, maxX) }
            } else if abs(start.y - end.y) < flatHeight {
                // A loop around the words, or a scribble over them.
                for line in inside.isEmpty ? [nearest(middle)].compactMap({ $0 }) : inside { add(line, minX, maxX) }
            } else {
                // Down across several lines, like selecting text: from where it starts to where it ends.
                let (top, bottom) = start.y < end.y ? (start, end) : (end, start)
                let covered = Set(inside + [nearest(top.y), nearest(bottom.y)].compactMap { $0 }).sorted()
                guard let first = covered.first, let last = covered.last else { continue }
                if first == last { add(first, minX, maxX); continue }
                for line in covered {
                    let from = line == first ? min(top.x, lines[line].maxX) : lines[line].minX
                    let to = line == last ? max(bottom.x, lines[line].minX) : lines[line].maxX
                    add(line, min(from, to), max(from, to))
                }
            }
        }
        return found.keys.sorted().map { Span(line: $0, minX: found[$0]!.0, maxX: found[$0]!.1) }
    }

    /// Adjusts a run of characters to whole words, so the highlight doesn't have to be exact: a word at either end
    /// counts if at least half of it was covered. `nil` if there are no words.
    static func wholeWords(in text: String, picked: NSRange) -> NSRange? {
        let text = text as NSString
        func isSpace(_ i: Int) -> Bool {
            UnicodeScalar(text.character(at: i)).map(CharacterSet.whitespacesAndNewlines.contains) ?? false
        }
        var start = max(picked.location, 0), end = min(picked.location + picked.length, text.length)
        while start < end, isSpace(start) { start += 1 }
        while end > start, isSpace(end - 1) { end -= 1 }
        guard start < end else { return nil }

        var wordStart = start, firstEnd = start, wordEnd = end, lastStart = end
        while wordStart > 0, !isSpace(wordStart - 1) { wordStart -= 1 }
        while firstEnd < text.length, !isSpace(firstEnd) { firstEnd += 1 }
        while wordEnd < text.length, !isSpace(wordEnd) { wordEnd += 1 }
        while lastStart > 0, !isSpace(lastStart - 1) { lastStart -= 1 }
        // Everything is inside one word: take that word.
        if firstEnd >= end { return NSRange(location: wordStart, length: wordEnd - wordStart) }

        var from = wordStart, to = wordEnd
        if (firstEnd - start) * 2 < firstEnd - wordStart { from = firstEnd }
        if (end - lastStart) * 2 < wordEnd - lastStart { to = lastStart }
        while from < to, isSpace(from) { from += 1 }
        while to > from, isSpace(to - 1) { to -= 1 }
        // Only a sliver of two neighboring words: take both rather than nothing.
        return from < to ? NSRange(location: from, length: to - from) : NSRange(location: wordStart, length: wordEnd - wordStart)
    }
}

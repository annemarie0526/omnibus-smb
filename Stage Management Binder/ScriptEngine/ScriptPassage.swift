import Foundation
import PDFKit

/// What a highlight (or a tap) on a script page picked out: the words, where they are, and who says them.
struct ScriptPassage {
    /// Where the passage starts, tied to its printed line.
    let location: ScriptLocation
    /// The highlighted words, without the character's name. Empty on a scanned page.
    let text: String
    /// One box per line, to draw the highlight.
    let boxes: [HighlightBox]
    /// The name printed at the start of the speech, found by looking up from the first line; `nil` if there is none.
    let speaker: ScriptSpeaker.Heading?
    /// False on a scanned page, which has no text to read.
    let pageHasText: Bool

    /// How many earlier pages to look through for the start of a long speech.
    private static let pagesBack = 2

    /// `strokes` are in points on the displayed page, from the top left. A single point takes its whole line.
    init(strokes: [[CGPoint]], in document: PDFDocument, pageIndex: Int, characterNames: [String], showName: String) {
        let page = document.page(at: pageIndex)
        let size = page.map(PageGeometry.displaySize) ?? CGSize(width: 612, height: 792)
        let lines = page.map(PageGeometry.lines) ?? []
        pageHasText = !lines.isEmpty

        let spans = HighlightRegion.spans(strokes: strokes, lines: lines.map(\.box))
        var picked: [PageGeometry.TextLine] = []
        if let page {
            picked = spans.map { span in
                let line = lines[span.line]
                return span.isWholeLine ? line : PageGeometry.words(from: span.minX, to: span.maxX, of: line, on: page) ?? line
            }
        }
        func normalized(_ box: CGRect) -> HighlightBox {
            HighlightBox(x: box.minX / size.width, y: box.minY / size.height,
                         width: box.width / size.width, height: box.height / size.height)
        }

        guard let firstSpan = spans.first, let firstPick = picked.first else {
            // No text under the highlight: keep the marks themselves.
            let points = strokes.flatMap { $0 }
            let start = points.first ?? .zero
            location = ScriptLocation(pageIndex: pageIndex, x: min(max(start.x / size.width, 0), 1),
                                      y: min(max(start.y / size.height, 0), 1))
            text = ""
            speaker = nil
            boxes = strokes.compactMap { stroke in
                guard let minX = stroke.map(\.x).min(), let maxX = stroke.map(\.x).max(), maxX - minX >= 3,
                      let minY = stroke.map(\.y).min(), let maxY = stroke.map(\.y).max() else { return nil }
                return normalized(CGRect(x: minX, y: minY - 6, width: maxX - minX, height: maxY - minY + 12))
            }
            return
        }

        let line = lines[firstSpan.line]
        location = ScriptLocation(pageIndex: pageIndex, x: min(max(firstPick.box.minX / size.width, 0), 1),
                                  y: min(max(line.box.midY / size.height, 0), 1), lineText: line.text)
        boxes = picked.map { normalized($0.box) }

        var found = ScriptSpeaker.find(in: lines[...firstSpan.line].map(\.text), names: characterNames, showName: showName)
        for index in stride(from: pageIndex - 1, through: max(pageIndex - Self.pagesBack, 0), by: -1) where found == nil {
            let earlier = document.page(at: index).map(PageGeometry.lines) ?? []
            found = ScriptSpeaker.find(in: earlier.map(\.text), names: characterNames, showName: showName)
        }
        speaker = found

        // The name goes in the note's Character, so leave it out of the words.
        var words = picked.map(\.text)
        if let own = ScriptSpeaker.heading(of: line.text, names: characterNames, showName: showName),
           let first = ScriptSpeaker.heading(of: words[0], names: characterNames, showName: showName),
           first.printed == own.printed {
            // Only the name was highlighted: use the whole line.
            words[0] = first.rest.isEmpty ? own.rest : first.rest
        }
        text = words.filter { !$0.isEmpty }.joined(separator: " ")
    }
}

extension PageGeometry {
    /// Text on one printed line, and its box in points on the displayed page, from the top left.
    struct TextLine {
        let text: String
        let box: CGRect
    }

    /// Every printed line on a page, top to bottom. Pieces side by side (a name, a gap, then the speech) are joined.
    /// Empty for scans, and for rotated pages, where PDFKit's boxes don't match what's on screen.
    static func lines(on page: PDFPage) -> [TextLine] {
        guard page.rotation % 360 == 0 else { return [] }
        let pieces = (page.selection(for: page.bounds(for: .cropBox))?.selectionsByLine() ?? [])
            .compactMap { textLine($0, on: page) }
            .sorted { $0.box.midY < $1.box.midY }
        var rows: [[TextLine]] = []
        for piece in pieces {
            if let last = rows.last?.first, abs(last.box.midY - piece.box.midY) < min(last.box.height, piece.box.height) / 2 {
                rows[rows.count - 1].append(piece)
            } else {
                rows.append([piece])
            }
        }
        return rows.map(joined)
    }

    /// The whole words of a line between two horizontal positions, or `nil` if there are none.
    static func words(from minX: CGFloat, to maxX: CGFloat, of line: TextLine, on page: PDFPage) -> TextLine? {
        let crop = page.bounds(for: .cropBox)
        let area = CGRect(x: crop.minX + minX, y: crop.maxY - line.box.maxY, width: maxX - minX, height: line.box.height)
        let pageText = page.string ?? ""
        let pieces = (page.selection(for: area)?.selectionsByLine() ?? []).compactMap { selection -> TextLine? in
            guard let piece = textLine(selection, on: page), abs(piece.box.midY - line.box.midY) < line.box.height / 2 else { return nil }
            // Grow to whole words, but only if PDFKit's character positions really match the page's text.
            guard selection.numberOfTextRanges(on: page) > 0 else { return piece }
            let range = selection.range(at: 0, on: page)
            guard range.location != NSNotFound, range.location + range.length <= (pageText as NSString).length,
                  (pageText as NSString).substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines) == piece.text,
                  let words = HighlightRegion.wholeWords(in: pageText, picked: range),
                  let whole = page.selection(for: words).flatMap({ textLine($0, on: page) }) else { return piece }
            return whole
        }
        return pieces.isEmpty ? nil : joined(pieces)
    }

    private static func textLine(_ selection: PDFSelection, on page: PDFPage) -> TextLine? {
        guard let text = selection.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let crop = page.bounds(for: .cropBox), bounds = selection.bounds(for: page)
        return TextLine(text: text, box: CGRect(x: bounds.minX - crop.minX, y: crop.maxY - bounds.maxY,
                                                width: bounds.width, height: bounds.height))
    }

    private static func joined(_ pieces: [TextLine]) -> TextLine {
        let ordered = pieces.sorted { $0.box.minX < $1.box.minX }
        return TextLine(text: ordered.map(\.text).joined(separator: " "),
                        box: ordered.dropFirst().reduce(ordered[0].box) { $0.union($1.box) })
    }
}

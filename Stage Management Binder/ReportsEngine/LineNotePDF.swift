import Foundation
import CoreText
import CoreGraphics
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The line-notes PDF attached to each actor's email (Decision 65, revised): logo, show name, "Firs's Line Notes",
/// the type key, then a ruled table like the actor tab of the owner's sheet. US Letter landscape so the
/// Description and Correct Line columns have room; the header row repeats on every page.
nonisolated enum LineNotePDF {
    static let pageSize = CGSize(width: 792, height: 612)
    static let margin: CGFloat = 36
    static let padding: CGFloat = 4

    static func pdf(_ email: LineNoteEmail) -> Data {
        let data = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return Data() }
        var page = Page(context: context)
        page.begin()

        if let logo = email.logo.flatMap(ReportRenderer.cgImage) {
            let height: CGFloat = 50
            let width = min(CGFloat(logo.width) * height / CGFloat(logo.height), pageSize.width - 2 * margin)
            context.draw(logo, in: CGRect(x: margin, y: page.flipped(page.top + height), width: width, height: height))
            page.top += height + 8
        }
        page.text(email.showName, font("Helvetica-Bold", 16))
        page.text(email.title, font("Helvetica-Bold", 13))
        page.top += 8

        // The key, as on each actor tab.
        let keyColumns: [CGFloat] = [40, 110, 320]
        page.row(["Key", "Meaning", "Description example"], widths: keyColumns, font: font("Helvetica-Bold", 9))
        for type in LineNoteType.allCases {
            page.row([type.rawValue, type.name, type.example], widths: keyColumns, font: font("Helvetica", 9))
        }
        page.top += 14

        // The notes, header repeated after each page break.
        let headers = (email.showsCharacter ? ["Character"] : []) + ["Scene", "Page", "Type", "Description", "Correct Line"]
        let widths = columnWidths(showsCharacter: email.showsCharacter)
        let header = { page.row(headers, widths: widths, font: font("Helvetica-Bold", 10)) }
        header()
        for row in email.rows {
            let values = (email.showsCharacter ? [row.character] : []) + [row.scene, row.page, row.type, row.description, row.correctLine]
            if !page.fits(values, widths: widths, font: font("Helvetica", 10)) {
                page.newPage()
                header()
            }
            page.row(values, widths: widths, font: font("Helvetica", 10))
        }

        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    /// Fills the printable width; Description and Correct Line take what's left.
    static func columnWidths(showsCharacter: Bool) -> [CGFloat] {
        let fixed: [CGFloat] = (showsCharacter ? [90] : []) + [50, 45, 40]
        let rest = pageSize.width - 2 * margin - fixed.reduce(0, +)
        return fixed + [rest * 0.45, rest * 0.55]
    }

    private static func font(_ name: String, _ size: CGFloat) -> CTFont { CTFontCreateWithName(name as CFString, size, nil) }

    /// Tracks the drawing position from the top of the page (PDF coordinates start at the bottom).
    private struct Page {
        let context: CGContext
        var top: CGFloat = LineNotePDF.margin

        func flipped(_ y: CGFloat) -> CGFloat { LineNotePDF.pageSize.height - y }

        mutating func begin() {
            context.beginPDFPage(nil)
            top = LineNotePDF.margin
        }

        mutating func newPage() {
            context.endPDFPage()
            begin()
        }

        mutating func text(_ string: String, _ font: CTFont) {
            let width = LineNotePDF.pageSize.width - 2 * LineNotePDF.margin
            let height = Self.height(of: string, font: font, width: width)
            Self.draw(string, font: font, in: CGRect(x: LineNotePDF.margin, y: flipped(top + height), width: width, height: height), context: context)
            top += height
        }

        func fits(_ values: [String], widths: [CGFloat], font: CTFont) -> Bool {
            top + Self.rowHeight(values, widths: widths, font: font) <= LineNotePDF.pageSize.height - LineNotePDF.margin
        }

        /// One bordered table row; wrapped cells make the whole row taller.
        mutating func row(_ values: [String], widths: [CGFloat], font: CTFont) {
            let pad = LineNotePDF.padding
            let height = Self.rowHeight(values, widths: widths, font: font)
            var x = LineNotePDF.margin
            context.setStrokeColor(CGColor(gray: 0.55, alpha: 1))
            context.setLineWidth(0.5)
            for (value, width) in zip(values, widths) {
                let cell = CGRect(x: x, y: flipped(top + height), width: width, height: height)
                context.stroke(cell)
                Self.draw(value, font: font, in: cell.insetBy(dx: pad, dy: pad), context: context)
                x += width
            }
            top += height
        }

        static func rowHeight(_ values: [String], widths: [CGFloat], font: CTFont) -> CGFloat {
            let pad = LineNotePDF.padding
            let tallest = zip(values, widths).map { height(of: $0, font: font, width: $1 - 2 * pad) }.max() ?? 0
            return tallest + 2 * pad
        }

        static func height(of string: String, font: CTFont, width: CGFloat) -> CGFloat {
            let setter = CTFramesetterCreateWithAttributedString(attributed(string, font))
            let size = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil,
                                                                     CGSize(width: width, height: .greatestFiniteMagnitude), nil)
            // At least one line tall, and rounded up so Core Text doesn't drop the last line.
            return max(ceil(size.height) + 1, CTFontGetAscent(font) + CTFontGetDescent(font) + 2)
        }

        static func draw(_ string: String, font: CTFont, in rect: CGRect, context: CGContext) {
            let setter = CTFramesetterCreateWithAttributedString(attributed(string, font))
            CTFrameDraw(CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: rect, transform: nil), nil), context)
        }

        static func attributed(_ string: String, _ font: CTFont) -> CFAttributedString {
            NSAttributedString(string: string, attributes: [.font: font]) as CFAttributedString
        }
    }
}

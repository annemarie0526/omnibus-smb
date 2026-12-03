import Foundation
import CoreText
import ImageIO
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Turns a `ReportDocument` into a PDF (for the attachment and preview) and HTML (for the email body), so both
/// always match. Fonts follow the owner's rehearsal report: Helvetica, bold headings, italic date lines.
nonisolated enum ReportRenderer {
    static let pageSize = CGSize(width: 612, height: 792) // US Letter
    static let margin: CGFloat = 54
    static let logoHeight: CGFloat = 60

    // MARK: PDF

    /// A paginated US Letter PDF. The logo, if any, sits at the top of page 1.
    static func pdf(_ document: ReportDocument) -> Data {
        let data = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return Data() }

        let text = attributedString(document)
        let framesetter = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
        let logo = document.blocks.lazy.compactMap { block -> CGImage? in
            if case .logo(let data) = block { cgImage(data) } else { nil }
        }.first

        var location = 0
        var page = 0
        repeat {
            context.beginPDFPage(nil)
            // PDF coordinates start at the bottom left; the text area shrinks from the top on page 1 for the logo.
            var textArea = mediaBox.insetBy(dx: margin, dy: margin)
            if page == 0, let logo {
                let scale = min(logoHeight / CGFloat(logo.height), textArea.width / CGFloat(logo.width))
                let size = CGSize(width: CGFloat(logo.width) * scale, height: CGFloat(logo.height) * scale)
                context.draw(logo, in: CGRect(x: margin, y: textArea.maxY - size.height, width: size.width, height: size.height))
                textArea.size.height -= size.height + 12
            }
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0),
                                                 CGPath(rect: textArea, transform: nil), nil)
            CTFrameDraw(frame, context)
            context.endPDFPage()
            let drawn = CTFrameGetVisibleStringRange(frame).length
            location += drawn
            page += 1
            if drawn == 0 { break } // nothing fits (shouldn't happen); avoids an endless loop
        } while location < text.length
        context.closePDF()
        return data as Data
    }

    /// The report as styled text, laid out by Core Text into PDF pages.
    static func attributedString(_ document: ReportDocument) -> NSAttributedString {
        let result = NSMutableAttributedString()
        func add(_ text: String, _ font: CTFont, _ paragraph: NSParagraphStyle = plain) {
            result.append(NSAttributedString(string: text, attributes: [.font: font, .paragraphStyle: paragraph]))
        }
        for block in document.blocks {
            switch block {
            case .logo: break // drawn separately
            case .text(let text, let style): add(text + "\n", font(style))
            case .gap: add("\n", font("Helvetica", 6))
            case .heading(let title, let note):
                add(title, font("Helvetica-Bold", 13), heading)
                if !note.isEmpty { add(" (\(note))", font("Helvetica-Bold", 10), heading) }
                add("\n", font("Helvetica-Bold", 13), heading)
            case .numbered(let items):
                for (index, item) in items.enumerated() { add("\t\(index + 1).\t\(item)\n", font("Helvetica", 11), numbered) }
            case .schedule(let items):
                for item in items { add("\(item.time)\t\(item.text)\n", font("Helvetica", 11), schedule) }
            }
        }
        return result
    }

    private static func font(_ style: ReportDocument.Style) -> CTFont {
        switch style {
        case .showTitle: font("Helvetica-Bold", 16)
        case .subtitle: font("Helvetica", 16)
        case .reportTitle: font("Helvetica-Bold", 13)
        case .emphasis: font("Helvetica-Oblique", 13)
        case .body: font("Helvetica", 12)
        case .bold: font("Helvetica-Bold", 12)
        case .small: font("Helvetica", 11)
        }
    }

    private static func font(_ name: String, _ size: CGFloat) -> CTFont { CTFontCreateWithName(name as CFString, size, nil) }

    // Paragraph styles are computed (not stored) because they aren't safe to share across threads in Swift 6.
    private static var plain: NSParagraphStyle { NSParagraphStyle() }
    private static var heading: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacingBefore = 6
        return style
    }
    /// "   1.  Text", wrapped lines line up under the text.
    private static var numbered: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.tabStops = [NSTextTab(textAlignment: .right, location: 32), NSTextTab(textAlignment: .left, location: 40)]
        style.headIndent = 40
        return style
    }
    /// "6:00 pm   Notes"
    private static var schedule: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.tabStops = [NSTextTab(textAlignment: .left, location: 80)]
        style.headIndent = 80
        return style
    }

    private static func cgImage(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    // MARK: HTML (email body)

    /// The report as simple HTML for the email body, so people can read it without opening the PDF (Decision 29).
    /// The logo is left out; it's in the attached PDF.
    static func html(_ document: ReportDocument) -> String {
        var html = #"<div style="font-family: Helvetica, Arial, sans-serif; font-size: 14px; color: #000;">"#
        for block in document.blocks {
            switch block {
            case .logo: break
            case .text(let text, let style): html += "<div\(css(style))>\(escape(text))</div>"
            case .gap: html += "<br>"
            case .heading(let title, let note):
                html += #"<div style="margin-top: 8px; font-size: 16px;"><b>\#(escape(title))</b>"#
                if !note.isEmpty { html += #" <b style="font-size: 12px;">(\#(escape(note)))</b>"# }
                html += "</div>"
            case .numbered(let items):
                html += #"<ol style="margin: 2px 0;">"# + items.map { "<li>\(escape($0))</li>" }.joined() + "</ol>"
            case .schedule(let items):
                html += "<table>" + items.map {
                    #"<tr><td style="padding-right: 16px; vertical-align: top;">\#(escape($0.time))</td><td>\#(escape($0.text))</td></tr>"#
                }.joined() + "</table>"
            }
        }
        return html + "</div>"
    }

    private static func css(_ style: ReportDocument.Style) -> String {
        switch style {
        case .showTitle: #" style="font-size: 20px; font-weight: bold;""#
        case .subtitle: #" style="font-size: 18px;""#
        case .reportTitle: #" style="font-size: 16px; font-weight: bold;""#
        case .emphasis: #" style="font-style: italic;""#
        case .body: ""
        case .bold: #" style="font-weight: bold;""#
        case .small: #" style="font-size: 13px;""#
        }
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}

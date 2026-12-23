import Foundation
import PDFKit

#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
#else
import AppKit
typealias PlatformImage = NSImage
#endif

/// Converts between on-screen page positions and PDF page space, finds script lines, and
/// renders pages.
///
/// Locations are saved normalized (0–1, top-left origin, as the page is displayed), so they stay
/// correct at any zoom level or screen size. PDF page space has a bottom-left origin and may
/// be rotated, so lookups go through `pagePoint`.
enum PageGeometry {
    /// How far above/below a tap (in PDF points) to look for a line of text when the tap
    /// lands between lines.
    /// 12 pt covers the gap between speeches in a typical 12 pt script.
    static let lineSearchTolerance: CGFloat = 12

    /// Page size as displayed: crop box with rotation applied.
    static func displaySize(of page: PDFPage) -> CGSize {
        let size = page.bounds(for: .cropBox).size
        return page.rotation % 180 == 0 ? size : CGSize(width: size.height, height: size.width)
    }

    /// Converts a normalized display point into PDF page space for a crop box and a
    /// clockwise rotation of 0, 90, 180, or 270 degrees.
    static func pagePoint(normalized p: CGPoint, box: CGRect, rotation: Int) -> CGPoint {
        switch (rotation % 360 + 360) % 360 {
        case 90: CGPoint(x: box.minX + p.y * box.width, y: box.minY + p.x * box.height)
        case 180: CGPoint(x: box.maxX - p.x * box.width, y: box.minY + p.y * box.height)
        case 270: CGPoint(x: box.maxX - p.y * box.width, y: box.maxY - p.x * box.height)
        default: CGPoint(x: box.minX + p.x * box.width, y: box.maxY - p.y * box.height)
        }
    }

    /// Builds a `ScriptLocation` for a tap, including the line of text there when the page has text.
    static func location(normalized p: CGPoint, on page: PDFPage, pageIndex: Int) -> ScriptLocation {
        let x = min(max(p.x, 0), 1), y = min(max(p.y, 0), 1)
        let point = pagePoint(normalized: CGPoint(x: x, y: y), box: page.bounds(for: .cropBox), rotation: page.rotation)
        return ScriptLocation(pageIndex: pageIndex, x: x, y: y, lineText: lineText(at: point, on: page))
    }

    /// The line of text closest to a page-space point, searching the full page width within
    /// `lineSearchTolerance` above and below. Returns `nil` for image-only pages or blank areas.
    /// (`PDFPage.selectionForLine(at:)` isn't used: on real scripts it snaps to lines 100+ pt away.)
    static func lineText(at point: CGPoint, on page: PDFPage) -> String? {
        let box = page.bounds(for: .cropBox)
        let band = CGRect(x: box.minX, y: point.y - lineSearchTolerance, width: box.width, height: lineSearchTolerance * 2)
        let distance = { (s: PDFSelection) in abs(s.bounds(for: page).midY - point.y) }
        let line = page.selection(for: band)?.selectionsByLine().min { distance($0) < distance($1) }
        let text = line?.string?.trimmingCharacters(in: .whitespacesAndNewlines)
        return text?.isEmpty == false ? text : nil
    }

    /// Left margin width (0–1) for pages with no readable text, such as scans.
    static let defaultLeftMargin: CGFloat = 0.15

    /// Width of the blank strip left of the page's text (0–1), where blocking notes go. Kept between 12% and 25%
    /// of the page, so notes stay readable on a tight page and don't spread out on a title page.
    static func leftMargin(of page: PDFPage) -> CGFloat {
        let box = page.bounds(for: .cropBox)
        guard page.rotation % 360 == 0, box.width > 0,
              let textStart = page.selection(for: box)?.selectionsByLine()
                  .filter({ $0.string?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false })
                  .map({ $0.bounds(for: page).minX }).min()
        else { return defaultLeftMargin }
        return min(max((textStart - box.minX) / box.width, 0.12), 0.25)
    }

    /// Renders a page to an image `pointWidth` points wide (about 2048 px on a Retina screen,
    /// sharp up to roughly 2x zoom).
    static func render(_ page: PDFPage, pointWidth: CGFloat = 1024) -> PlatformImage {
        let size = displaySize(of: page)
        return page.thumbnail(of: CGSize(width: pointWidth, height: pointWidth * size.height / size.width), for: .cropBox)
    }
}

import Foundation
import PDFKit

/// Why a script couldn't be imported. Each case has its own message (F-001: locked PDFs fail
/// with a specific error, never a generic one).
enum ScriptImportError: LocalizedError, Equatable {
    case unreadable, passwordProtected, noPages

    var errorDescription: String? {
        switch self {
        case .unreadable: "This file isn't a readable PDF."
        case .passwordProtected: "This script is password-protected."
        case .noPages: "This PDF has no pages."
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .unreadable: "Check that the file is a PDF and isn't damaged, then try again."
        case .passwordProtected: "Locked scripts can't be imported. Ask the licensing house or publisher for an unlocked PDF."
        case .noPages: "Choose a different file."
        }
    }
}

/// Reads and validates script PDFs. Scanned (image-only) PDFs are accepted; they display normally
/// but have no searchable text until OCR is added (v2).
enum ScriptImporter {
    /// Checks that `data` is an openable PDF with at least one page.
    @discardableResult
    static func validate(_ data: Data) throws(ScriptImportError) -> PDFDocument {
        guard let document = PDFDocument(data: data) else { throw .unreadable }
        guard !document.isLocked else { throw .passwordProtected }
        guard document.pageCount > 0 else { throw .noPages }
        return document
    }

    /// Reads a user-chosen file (from the file picker) and validates it.
    static func readPDF(at url: URL) throws(ScriptImportError) -> (data: Data, pageCount: Int) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { throw .unreadable }
        return (data, try validate(data).pageCount)
    }
}

/// Maps PDF pages to the script's own page numbers using the user-entered offset
/// (offset 2 = PDF page 3 is script page 1).
enum PageNumbering {
    /// The script page number, or `nil` for front matter before script page 1.
    static func scriptPage(pdfIndex: Int, offset: Int) -> Int? {
        let number = pdfIndex + 1 - offset
        return number >= 1 ? number : nil
    }

    static func label(pdfIndex: Int, offset: Int) -> String {
        scriptPage(pdfIndex: pdfIndex, offset: offset).map { "p. \($0)" } ?? "PDF p. \(pdfIndex + 1)"
    }
}

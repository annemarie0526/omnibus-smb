import Foundation

/// Everything needed to send a report: recipients from a distribution list, subject, HTML body, and the PDF.
/// On iPad this fills Apple's Mail compose screen. On Mac, where apps can't set Cc on a new Mail message,
/// it's written as a draft `.eml` file that Mail opens as a new, unsent message (Decision 46).
nonisolated struct MailDraft: Sendable {
    var to: [String]
    var cc: [String]
    var subject: String
    var htmlBody: String
    /// `nil` for Daily Calls, which are sent as email text only (Decision 50).
    var pdf: Data?
    /// "The Cherry Orchard Rehearsal Report 20 - 2.26.26.pdf", with characters file systems dislike removed.
    var pdfFileName: String

    init(document: ReportDocument, to: [String], cc: [String], attachPDF: Bool = true) {
        self.to = to
        self.cc = cc
        subject = document.title
        htmlBody = ReportRenderer.html(document)
        pdf = attachPDF ? ReportRenderer.pdf(document) : nil
        pdfFileName = Self.fileName(document.title, extension: "pdf")
    }

    /// An email built from parts, e.g. line notes (Decision 65).
    init(to: [String], cc: [String], subject: String, htmlBody: String, pdf: Data? = nil, pdfTitle: String? = nil) {
        self.to = to
        self.cc = cc
        self.subject = subject
        self.htmlBody = htmlBody
        self.pdf = pdf
        pdfFileName = Self.fileName(pdfTitle ?? subject, extension: "pdf")
    }

    static func fileName(_ title: String, extension ext: String) -> String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        return "\(cleaned.isEmpty ? "Report" : cleaned).\(ext)"
    }

    /// The draft as an email message file (RFC 5322 / MIME). `X-Unsent: 1` makes Mail open it as a new message
    /// to edit and send, instead of as a received one.
    func emlData() -> Data {
        let boundary = "ShowBinder-\(UUID().uuidString)"
        var lines = ["X-Unsent: 1"]
        if !to.isEmpty { lines.append("To: \(to.joined(separator: ", "))") }
        if !cc.isEmpty { lines.append("Cc: \(cc.joined(separator: ", "))") }
        lines += [
            "Subject: \(Self.encodedWord(subject))",
            "MIME-Version: 1.0",
            "Content-Type: multipart/mixed; boundary=\"\(boundary)\"",
            "",
            "--\(boundary)",
            "Content-Type: text/html; charset=utf-8",
            "Content-Transfer-Encoding: base64",
            "",
            Self.base64Lines(Data(htmlBody.utf8)),
        ]
        if let pdf {
            lines += [
                "--\(boundary)",
                "Content-Type: application/pdf; name=\"\(Self.asciiName(pdfFileName))\"",
                "Content-Disposition: attachment; filename=\"\(Self.asciiName(pdfFileName))\"; filename*=UTF-8''\(Self.percentEncoded(pdfFileName))",
                "Content-Transfer-Encoding: base64",
                "",
                Self.base64Lines(pdf),
            ]
        }
        lines += ["--\(boundary)--", ""]
        return Data(lines.joined(separator: "\r\n").utf8)
    }

    /// Base64 in 76-character lines, as MIME requires.
    private static func base64Lines(_ data: Data) -> String {
        data.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed])
    }

    /// Subjects with non-ASCII characters (e.g. "Chekhov’s") are encoded so every mail program reads them.
    private static func encodedWord(_ text: String) -> String {
        text.allSatisfy(\.isASCII) ? text : "=?utf-8?B?\(Data(text.utf8).base64EncodedString())?="
    }

    private static func asciiName(_ name: String) -> String {
        String(name.map { $0.isASCII && $0 != "\"" ? $0 : "_" })
    }

    private static func percentEncoded(_ name: String) -> String {
        name.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: ".-_"))) ?? asciiName(name)
    }
}

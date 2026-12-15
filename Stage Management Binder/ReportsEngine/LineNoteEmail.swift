import Foundation

/// One actor's line-notes email, laid out like one actor tab of the owner's sheet (Decision 62): title,
/// the type key, then a table of notes in script order. The same layout is attached as a PDF (Decision 65).
nonisolated struct LineNoteEmail: Sendable {
    struct Row: Sendable, Hashable {
        var character: String
        var scene: String
        var page: String
        var type: String
        var description: String
        var correctLine: String
    }

    var subject: String
    /// "Firs's Line Notes"
    var title: String
    var showName: String
    /// Only shown when the actor plays more than one role.
    var showsCharacter: Bool
    var rows: [Row]
    /// The show logo, printed at the top of the PDF (not in the email text, as with reports).
    var logo: Data?
    var date: Date

    /// "Firs's Line Notes", matching the sheet's tab titles.
    static func title(characterNames: String) -> String { "\(characterNames)'s Line Notes" }

    /// "The Miser - Line Notes March 3" (same pattern as Daily Calls, Decision 53).
    static func subject(showName: String, date: Date) -> String {
        "\(showName) - Line Notes \(date.formatted(.dateTime.month(.wide).day()))"
    }

    var html: String {
        let e = ReportRenderer.escape
        let cell = #"style="border: 1px solid #999; padding: 4px 6px; vertical-align: top; text-align: left;""#
        var html = #"<div style="font-family: Helvetica, Arial, sans-serif; font-size: 14px; color: #000;">"#
        html += #"<div style="font-size: 20px; font-weight: bold;">\#(e(showName))</div>"#
        html += #"<div style="font-size: 16px; font-weight: bold;">\#(e(title))</div><br>"#

        html += #"<table style="border-collapse: collapse; font-size: 12px;"><tr><th \#(cell)>Key</th><th \#(cell)>Meaning</th><th \#(cell)>Description example</th></tr>"#
        for type in LineNoteType.allCases {
            html += "<tr><td \(cell)><b>\(e(type.rawValue))</b></td><td \(cell)>\(e(type.name))</td><td \(cell)>\(e(type.example))</td></tr>"
        }
        html += "</table><br>"

        let headers = (showsCharacter ? ["Character"] : []) + ["Scene", "Page", "Type", "Description", "Correct Line"]
        html += #"<table style="border-collapse: collapse;"><tr>"# + headers.map { "<th \(cell)>\($0)</th>" }.joined() + "</tr>"
        for row in rows {
            let values = (showsCharacter ? [row.character] : []) + [row.scene, row.page, row.type, row.description, row.correctLine]
            html += "<tr>" + values.map { "<td \(cell)>\(e($0).replacingOccurrences(of: "\n", with: "<br>"))</td>" }.joined() + "</tr>"
        }
        return html + "</table></div>"
    }

    /// "The Miser - Firs's Line Notes - 3.3.27"
    var pdfTitle: String { "\(showName) - \(title) - \(ReportDocument.shortDate(date))" }

    func draft(to address: String) -> MailDraft {
        MailDraft(to: [address], cc: [], subject: subject, htmlBody: html, pdf: LineNotePDF.pdf(self), pdfTitle: pdfTitle)
    }
}

extension LineNoteEmail {
    @MainActor init(batch: LineNoteBatch, show: Show, date: Date = .now) {
        let offset = show.currentScript?.pageOffset ?? 0
        showName = show.name
        logo = show.logoData
        self.date = date
        title = Self.title(characterNames: batch.characterNames)
        subject = Self.subject(showName: show.name, date: date)
        showsCharacter = batch.characters.count > 1
        rows = batch.notes.map { note in
            let page = PageNumbering.scriptPage(pdfIndex: note.location.pageIndex, offset: offset)
                .map(String.init) ?? "PDF p. \(note.location.pageIndex + 1)"
            return Row(character: note.character?.name ?? "", scene: note.scene?.number ?? "", page: page,
                       type: note.type.rawValue, description: note.details, correctLine: note.correctLine)
        }
    }
}

import SwiftUI
import PDFKit
import UniformTypeIdentifiers
#if canImport(MessageUI)
import MessageUI
#endif

// Report preview and sending (M2 step 4, brief F-009): the PDF shown before sending, a Send menu with one
// entry per distribution list, and Share PDF for anything else (AirDrop, Files, another mail app).

/// Shows PDF bytes with PDFKit: the exact file that gets attached.
struct PDFPreview: View {
    let data: Data

    var body: some View { Representable(document: PDFDocument(data: data)).background(Color.gray.opacity(0.2)) }

    #if os(iOS)
    private struct Representable: UIViewRepresentable {
        let document: PDFDocument?
        func makeUIView(context: Context) -> PDFView { configured(PDFView()) }
        func updateUIView(_ view: PDFView, context: Context) { view.document = document }
    }
    #else
    private struct Representable: NSViewRepresentable {
        let document: PDFDocument?
        func makeNSView(context: Context) -> PDFView { configured(PDFView()) }
        func updateNSView(_ view: PDFView, context: Context) { view.document = document }
    }
    #endif

    private static func configured(_ view: PDFView) -> PDFView {
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        return view
    }
}

/// The report's PDF as something the share sheet can hand to other apps.
struct ReportPDF: Transferable {
    let data: Data
    let fileName: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { pdf in
            let url = try ReportFiles.write(pdf.data, named: pdf.fileName)
            return SentTransferredFile(url)
        }
    }
}

/// Temporary files for sharing and Mail drafts. The system clears this folder on its own.
nonisolated enum ReportFiles {
    static func write(_ data: Data, named name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Reports", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try data.write(to: url, options: .atomic)
        return url
    }
}

/// Toolbar menu: "Email to <list>…" for each distribution list, plus Share PDF when a PDF is attached.
struct SendMenu: View {
    let show: Show
    let document: ReportDocument
    /// Reports attach a PDF; Daily Calls are email text only (Decision 50).
    var attachPDF = true
    @State private var draft: MailDraft?
    @State private var problem: String?

    var body: some View {
        Menu("Send", systemImage: "paperplane") {
            let lists = show.sortedDistributionLists
            ForEach(lists) { list in
                Button("Email to \(list.name.isEmpty ? "Untitled List" : list.name)…") { send(to: list) }
            }
            if lists.isEmpty { Text("Add a distribution list to send by email") }
            if attachPDF {
                Divider()
                let pdf = ReportPDF(data: ReportRenderer.pdf(document), fileName: MailDraft.fileName(document.title, extension: "pdf"))
                ShareLink("Share PDF…", item: pdf, preview: SharePreview(document.title))
            }
        }
        #if os(iOS)
        .sheet(isPresented: Binding(get: { draft != nil }, set: { if !$0 { draft = nil } })) {
            if let draft { MailComposer(draft: draft).ignoresSafeArea() }
        }
        #endif
        .alert("Can't Create the Email", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func send(to list: DistributionList) {
        guard !(list.toAddresses.isEmpty && list.ccAddresses.isEmpty) else {
            problem = "“\(list.name)” has no email addresses yet. Add people with email addresses in Distribution Lists."
            return
        }
        let draft = MailDraft(document: document, to: list.toAddresses, cc: list.ccAddresses, attachPDF: attachPDF)
        #if os(iOS)
        guard MFMailComposeViewController.canSendMail() else {
            problem = "Mail isn’t set up on this iPad. Add an account in the Mail app, or use Share PDF instead."
            return
        }
        self.draft = draft
        #else
        openInMail(draft)
        #endif
    }

    #if os(macOS)
    /// Writes the draft as an .eml file and opens it in Mail as a new message (Decision 46).
    private func openInMail(_ draft: MailDraft) {
        guard let mail = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") else {
            problem = "The Mail app wasn’t found. Use Share PDF instead."
            return
        }
        do {
            let url = try ReportFiles.write(draft.emlData(), named: MailDraft.fileName(draft.subject, extension: "eml"))
            NSWorkspace.shared.open([url], withApplicationAt: mail, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                if let error { Task { @MainActor in problem = "Mail couldn’t open the draft: \(error.localizedDescription)" } }
            }
        } catch {
            problem = "The draft couldn’t be saved: \(error.localizedDescription)"
        }
    }
    #endif
}

#if os(iOS)
/// Apple's Mail compose screen, filled in from a `MailDraft`. The person reviews it and taps Send.
private struct MailComposer: UIViewControllerRepresentable {
    let draft: MailDraft
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.mailComposeDelegate = context.coordinator
        controller.setToRecipients(draft.to)
        controller.setCcRecipients(draft.cc)
        controller.setSubject(draft.subject)
        controller.setMessageBody(draft.htmlBody, isHTML: true)
        if let pdf = draft.pdf { controller.addAttachmentData(pdf, mimeType: "application/pdf", fileName: draft.pdfFileName) }
        return controller
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss) }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let dismiss: DismissAction
        init(dismiss: DismissAction) { self.dismiss = dismiss }

        nonisolated func mailComposeController(_ controller: MFMailComposeViewController,
                                               didFinishWith result: MFMailComposeResult, error: Error?) {
            Task { @MainActor in dismiss() }
        }
    }
}
#endif

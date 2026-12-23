import Testing
import Foundation
import CoreText
import PDFKit
import SwiftData
@testable import ShowBinder

/// Builds a one-page US Letter PDF with one line of 12 pt text every 20 pt, starting at baseline
/// y = 720. Pass `password` to produce a locked PDF.
func makePDF(lines: [String], password: String? = nil) throws -> Data {
    let data = NSMutableData()
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    let info = password.map { [kCGPDFContextUserPassword: $0, kCGPDFContextOwnerPassword: $0] as CFDictionary }
    let consumer = try #require(CGDataConsumer(data: data))
    let context = try #require(CGContext(consumer: consumer, mediaBox: &box, info))
    context.beginPDFPage(nil)
    let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
    for (i, line) in lines.enumerated() {
        context.textPosition = CGPoint(x: 72, y: 720 - CGFloat(i) * 20)
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: [.font: font])), context)
    }
    context.endPDFPage()
    context.closePDF()
    return data as Data
}

@MainActor @Suite struct ScriptImportTests {
    @Test func acceptsTextPDF() throws {
        let document = try ScriptImporter.validate(makePDF(lines: ["VALERE Elise, my darling."]))
        #expect(document.pageCount == 1)
    }

    @Test func rejectsPasswordProtectedPDFWithSpecificError() throws {
        let locked = try makePDF(lines: ["Secret"], password: "pw")
        #expect(throws: ScriptImportError.passwordProtected) { try ScriptImporter.validate(locked) }
        #expect(ScriptImportError.passwordProtected.errorDescription == "This script is password-protected.")
    }

    @Test func rejectsNonPDF() {
        #expect(throws: ScriptImportError.unreadable) { try ScriptImporter.validate(Data("not a pdf".utf8)) }
        #expect(throws: ScriptImportError.unreadable) { try ScriptImporter.validate(Data()) }
    }

    @Test(arguments: [(0, 2, "PDF p. 1"), (1, 2, "PDF p. 2"), (2, 2, "p. 1"), (51, 2, "p. 50"), (0, 0, "p. 1")])
    func pageLabels(index: Int, offset: Int, label: String) {
        #expect(PageNumbering.label(pdfIndex: index, offset: offset) == label)
    }
}

@MainActor @Suite struct PageGeometryTests {
    let box = CGRect(x: 0, y: 0, width: 600, height: 800)

    /// Display top-left must map to the page corner that rotation moves to the top-left.
    @Test(arguments: [(0, CGPoint(x: 0, y: 800)), (90, CGPoint(x: 0, y: 0)), (180, CGPoint(x: 600, y: 0)), (270, CGPoint(x: 600, y: 800))])
    func topLeftCorner(rotation: Int, expected: CGPoint) {
        #expect(PageGeometry.pagePoint(normalized: .zero, box: box, rotation: rotation) == expected)
    }

    @Test func centerIsRotationInvariant() {
        for rotation in [0, 90, 180, 270] {
            #expect(PageGeometry.pagePoint(normalized: CGPoint(x: 0.5, y: 0.5), box: box, rotation: rotation) == CGPoint(x: 300, y: 400))
        }
    }

    @Test func findsLineTextAtAndNearTap() throws {
        let page = try #require(PDFDocument(data: makePDF(lines: ["VALERE Elise, my darling.", "ELISE I sigh because I'm afraid."]))?.page(at: 0))
        #expect(PageGeometry.lineText(at: CGPoint(x: 100, y: 724), on: page) == "VALERE Elise, my darling.")
        #expect(PageGeometry.lineText(at: CGPoint(x: 100, y: 704), on: page) == "ELISE I sigh because I'm afraid.")
        #expect(PageGeometry.lineText(at: CGPoint(x: 100, y: 300), on: page) == nil)
    }

    @Test func locationClampsAndRecordsLine() throws {
        let page = try #require(PDFDocument(data: makePDF(lines: ["HARPAGON Thief!"]))?.page(at: 0))
        let location = PageGeometry.location(normalized: CGPoint(x: 1.5, y: (792 - 724) / 792.0), on: page, pageIndex: 3)
        #expect(location.x == 1 && location.pageIndex == 3)
        // Lines are matched across the full page width, so a margin tap still finds its line.
        #expect(location.lineText == "HARPAGON Thief!")
    }

    /// Regression: `selectionForLine(at:)` snapped to lines 100+ pt away on the real Miser script.
    @Test func doesNotSnapToDistantLine() throws {
        let page = try #require(PDFDocument(data: makePDF(lines: ["Only line"]))?.page(at: 0))
        #expect(PageGeometry.lineText(at: CGPoint(x: 100, y: 760), on: page) == nil)
    }
}

@MainActor @Suite struct ShowStoreTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws { container = try ShowStore.makeContainer(inMemory: true) }

    /// A show with a script, one cue, and one French scene.
    func makeShow(named name: String = "The Miser") throws -> Show {
        let show = Show(name: name)
        context.insert(show)
        show.replaceScript(data: try makePDF(lines: ["Line"]), fileName: "miser.pdf", pageCount: 52, in: context)
        let cue = Cue(number: "1", type: .lights, standby: ScriptLocation(pageIndex: 2, y: 0.1), go: ScriptLocation(pageIndex: 2, y: 0.3))
        let scene = FrenchScene(number: "1", start: ScriptLocation(pageIndex: 2))
        context.insert(cue); context.insert(scene)
        cue.show = show; scene.show = show
        try context.save()
        return show
    }

    func count<T: PersistentModel>(_ type: T.Type) throws -> Int { try context.fetchCount(FetchDescriptor<T>()) }

    @Test func locationsSurviveSaveAndRefetch() throws {
        _ = try makeShow()
        let fresh = ModelContext(container)
        let cue = try #require(try fresh.fetch(FetchDescriptor<Cue>()).first)
        #expect(cue.go == ScriptLocation(pageIndex: 2, y: 0.3))
        #expect(cue.type == .lights)
        #expect(cue.note == "")
    }

    @Test func cueNoteSurvivesSaveAndRefetch() throws {
        let show = try makeShow()
        show.cues?.first?.note = "Preshow"
        try context.save()
        let cue = try #require(try ModelContext(container).fetch(FetchDescriptor<Cue>()).first)
        #expect(cue.note == "Preshow")
    }

    @Test func calloutLabelsSurviveSaveAndRefetch() throws {
        let show = try makeShow()
        show.cues?.first?.goLabel = LabelOffset(dx: -0.25, dy: 0.01)
        let fs = FrenchScene(number: "3", start: ScriptLocation(pageIndex: 1))
        context.insert(fs); fs.show = show
        fs.startLabel = LabelOffset(dx: 0.1)
        try context.save()
        let fresh = ModelContext(container)
        let cue = try #require(try fresh.fetch(FetchDescriptor<Cue>()).first)
        #expect(cue.goLabel == LabelOffset(dx: -0.25, dy: 0.01))
        #expect(cue.standbyLabel == nil)
        #expect(try fresh.fetch(FetchDescriptor<FrenchScene>()).first { $0.number == "3" }?.startLabel == LabelOffset(dx: 0.1))
    }

    @Test func actSceneStartsGiveTheSceneAtAPoint() throws {
        let show = try makeShow()
        func scene(_ number: String, page: Int?, y: Double = 0) -> ShowScene {
            let scene = ShowScene(number: number)
            context.insert(scene); scene.show = show
            scene.start = page.map { ScriptLocation(pageIndex: $0, y: y) }
            return scene
        }
        let s11 = scene("1.1", page: 2, y: 0.1)
        let s12 = scene("1.2", page: 5, y: 0.6)
        _ = scene("1.3", page: nil)  // not marked: ignored
        #expect(show.scene(at: ScriptLocation(pageIndex: 1, y: 0.9)) == nil)
        #expect(show.scene(at: ScriptLocation(pageIndex: 2, y: 0.1)) == s11)
        #expect(show.scene(at: ScriptLocation(pageIndex: 5, y: 0.5)) == s11)
        #expect(show.scene(at: ScriptLocation(pageIndex: 5, y: 0.7)) == s12)
        #expect(show.actScenes(onPage: 5) == [s11, s12])
        #expect(show.actScenes(onPage: 9) == [s12])
        try context.save()
        let fresh = try #require(try ModelContext(container).fetch(FetchDescriptor<ShowScene>()).first { $0.number == "1.2" })
        #expect(fresh.start == ScriptLocation(pageIndex: 5, y: 0.6))
    }

    @Test func unknownCueTypeReadsAsOther() throws {
        let cue = Cue(number: "9", type: .sound, standby: .init(), go: .init())
        cue.typeRaw = "PYRO"
        #expect(cue.type == .other)
    }

    @Test func trashKeepsShowFor90DaysThenPurges() throws {
        let show = try makeShow()
        let trashedAt = Date(timeIntervalSince1970: 1_800_000_000)
        Trash.move(show, now: trashedAt)
        let day: TimeInterval = 86_400
        try Trash.purgeExpired(in: context, now: trashedAt + 89 * day)
        #expect(try count(Show.self) == 1)
        try Trash.purgeExpired(in: context, now: trashedAt + 91 * day)
        #expect(try count(Show.self) == 0)
    }

    @Test func restoreClearsDeletion() throws {
        let show = try makeShow()
        Trash.move(show)
        Trash.restore(show)
        try Trash.empty(in: context)
        #expect(try count(Show.self) == 1)
    }

    @Test func emptyTrashDeletesOnlyTrashedShowsAndEverythingTheyOwn() throws {
        let trashed = try makeShow(named: "Old Show")
        _ = try makeShow(named: "Current Show")
        Trash.move(trashed)
        try Trash.empty(in: context)
        #expect(try context.fetch(FetchDescriptor<Show>()).map(\.name) == ["Current Show"])
        #expect(try count(Script.self) == 1)
        #expect(try count(Cue.self) == 1)
        #expect(try count(FrenchScene.self) == 1)
    }

    @Test func replacingScriptKeepsOneScriptAndOffset() throws {
        let show = try makeShow()
        show.currentScript?.pageOffset = 2
        show.replaceScript(data: try makePDF(lines: ["Rev 2"]), fileName: "miser-rev2.pdf", pageCount: 50, in: context)
        try context.save()
        #expect(try count(Script.self) == 1)
        #expect(show.currentScript?.fileName == "miser-rev2.pdf")
        #expect(show.currentScript?.pageOffset == 2)
    }

    @Test func frenchScenesOnPageIncludeCarriedAndStarting() throws {
        let show = try makeShow() // FS 1 starts on PDF page index 2
        for (number, page, y) in [("2", 4, 0.5), ("3", 4, 0.8)] {
            let scene = FrenchScene(number: number, start: ScriptLocation(pageIndex: page, y: y))
            context.insert(scene); scene.show = show
        }
        #expect(show.frenchScenes(onPage: 1).map(\.number) == [])
        #expect(show.frenchScenes(onPage: 3).map(\.number) == ["1"])
        #expect(show.frenchScenes(onPage: 4).map(\.number) == ["1", "2", "3"])
        #expect(show.frenchScenes(onPage: 5).map(\.number) == ["3"])
    }

    @Test func cuesSortByGoPosition() throws {
        let show = try makeShow()
        let early = Cue(number: "0.5", type: .sound, standby: ScriptLocation(pageIndex: 1), go: ScriptLocation(pageIndex: 2, y: 0.05))
        context.insert(early); early.show = show
        #expect(show.sortedCues.map(\.number) == ["0.5", "1"])
    }
}

/// Props, presets, and run sheet: edits must show up everywhere without re-typing (brief §13).
@MainActor @Suite struct PaperworkTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let show: Show

    init() throws {
        container = try ShowStore.makeContainer(inMemory: true)
        show = Show(name: "Test Show")
        container.mainContext.insert(show)
    }

    func scene(_ number: String) -> ShowScene {
        let scene = ShowScene(number: number)
        context.insert(scene); scene.show = show
        return scene
    }

    func prop(_ name: String, preset: ShowScene? = nil) -> Prop {
        let prop = Prop(name: name)
        context.insert(prop); prop.show = show
        prop.presetScene = preset
        return prop
    }

    @Test func scenesSortInPlayOrder() {
        for number in ["2.1", "1.10", "1.2", "1.1"] { _ = scene(number) }
        #expect(show.sortedScenes.map(\.number) == ["1.1", "1.2", "1.10", "2.1"])
    }

    @Test func presetListGroupsPropsByScene() {
        let s11 = scene("1.1"), s12 = scene("1.2"), s21 = scene("2.1")
        _ = prop("Teacup", preset: s21); _ = prop("Book", preset: s11); _ = prop("Apple", preset: s11)
        _ = prop("Letter") // not preset
        _ = s12 // no props: left out
        #expect(show.presetList.map(\.scene.number) == ["1.1", "2.1"])
        #expect(show.presetList.first?.props.map(\.name) == ["Apple", "Book"])
    }

    @Test func propEditsReachRunSheetAndPresetList() throws {
        let s11 = scene("1.1")
        let teacup = prop("Teacup", preset: s11)
        let entry = show.addRunSheetEntry(scene: s11, in: context)
        entry.page = "12"; entry.props = [teacup]
        try context.save()

        teacup.name = "China teacup"
        #expect(entry.props?.map(\.name) == ["China teacup"])
        #expect(show.presetList.first?.props.map(\.name) == ["China teacup"])
        #expect(teacup.runSheetPosition == "1.1 p. 12")
    }

    @Test func deletingPropUnlinksButKeepsEntry() throws {
        let teacup = prop("Teacup")
        let entry = show.addRunSheetEntry(scene: nil, in: context)
        entry.props = [teacup]
        try context.save()
        context.delete(teacup)
        try context.save()
        #expect(entry.props?.isEmpty == true)
        #expect(try context.fetchCount(FetchDescriptor<RunSheetEntry>()) == 1)
    }

    @Test func deletingSceneUnlinksPropsAndEntries() throws {
        let s11 = scene("1.1")
        let teacup = prop("Teacup", preset: s11)
        let entry = show.addRunSheetEntry(scene: s11, in: context)
        try context.save()
        context.delete(s11)
        try context.save()
        #expect(teacup.presetScene == nil)
        #expect(entry.scene == nil)
        #expect(try context.fetchCount(FetchDescriptor<Prop>()) == 1)
    }

    @Test func runSheetOrdersBySceneThenSequence() {
        let s11 = scene("1.1"), s21 = scene("2.1")
        let later = show.addRunSheetEntry(scene: s21, in: context); later.action = "Strike chair"
        let first = show.addRunSheetEntry(scene: s11, in: context); first.action = "Preset book"
        let second = show.addRunSheetEntry(scene: s11, in: context); second.action = "Hand off letter"
        let loose = show.addRunSheetEntry(scene: nil, in: context); loose.action = "Check lamp"
        #expect(second.sequence == 1)
        #expect(show.runSheet.map(\.action) == ["Preset book", "Hand off letter", "Strike chair", "Check lamp"])
    }

    @Test func deletingShowDeletesPaperwork() throws {
        let s11 = scene("1.1")
        show.addRunSheetEntry(scene: s11, in: context).props = [prop("Teacup", preset: s11)]
        try context.save()
        context.delete(show)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<ShowScene>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Prop>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<RunSheetEntry>()) == 0)
    }
}

/// Contacts and distribution lists. All names and addresses are made up.
@MainActor @Suite struct PeopleTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let show: Show
    let list: DistributionList

    init() throws {
        container = try ShowStore.makeContainer(inMemory: true)
        show = Show(name: "Test Show")
        list = DistributionList(name: "Full Company")
        container.mainContext.insert(show)
        container.mainContext.insert(list)
        list.show = show
    }

    func contact(_ name: String, _ category: ContactCategory = .cast, email: String = "") -> Contact {
        let contact = Contact(name: name, category: category)
        contact.email = email
        context.insert(contact); contact.show = show
        return contact
    }

    @Test func listUsesContactsCurrentEmail() {
        let ada = contact("Ada Actor", email: "ada@example.com")
        list.add([ada], cc: false, in: context)
        ada.email = "ada.new@example.com"
        #expect(list.toAddresses == ["ada.new@example.com"])
    }

    @Test func splitsToAndCcAndSkipsMissingAndDuplicateAddresses() {
        let cast = [contact("Ada Actor", email: "ada@example.com"), contact("Ben Actor")] // Ben has no email
        let designer = contact("Dee Designer", .design, email: "dee@example.com")
        list.add(cast, cc: false, in: context)
        list.add([designer], cc: true, in: context)
        let extra = Recipient(email: "ADA@example.com", isCc: true) // already on To
        context.insert(extra); extra.list = list
        #expect(list.toAddresses == ["ada@example.com"])
        #expect(list.ccAddresses == ["dee@example.com"])
    }

    @Test func addingSameContactTwiceKeepsOneRecipient() {
        let ada = contact("Ada Actor", email: "ada@example.com")
        list.add([ada], cc: false, in: context)
        list.add([ada], cc: true, in: context)
        #expect(list.recipients?.count == 1)
        #expect(list.recipients?.first?.isCc == false)
    }

    @Test func deletingContactRemovesThemFromLists() throws {
        let ada = contact("Ada Actor", email: "ada@example.com")
        list.add([ada], cc: false, in: context)
        try context.save()
        context.delete(ada)
        try context.save()
        #expect(list.recipients?.isEmpty == true)
        #expect(try context.fetchCount(FetchDescriptor<Recipient>()) == 0)
    }

    @Test func medicalNoteIsSeparateAndDeletedWithContact() throws {
        let ada = contact("Ada Actor")
        let note = MedicalNote(text: "Peanut allergy")
        context.insert(note); ada.medicalNote = note
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<MedicalNote>()) == 1)
        context.delete(ada)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<MedicalNote>()) == 0)
    }

    @Test func deletingShowDeletesPeople() throws {
        list.add([contact("Ada Actor", email: "ada@example.com")], cc: false, in: context)
        try context.save()
        context.delete(show)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Contact>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<DistributionList>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Recipient>()) == 0)
    }

    @Test func contactsGroupByCategoryInNameOrder() {
        _ = contact("Zoe Actor"); _ = contact("Ada Actor"); _ = contact("Cal Crew", .crew)
        #expect(show.contacts(in: .cast).map(\.name) == ["Ada Actor", "Zoe Actor"])
        #expect(show.contacts(in: .crew).map(\.name) == ["Cal Crew"])
    }

    @Test(arguments: [("ada@example.com", true), (" ada@example.com ", true), ("ada@example", false),
                      ("ada example.com", false), ("@example.com", false), ("ada@@example.com", false), ("ada@example..com", false)])
    func emailCheck(text: String, valid: Bool) {
        #expect(Recipient.looksLikeEmail(text) == valid)
    }
}

/// Reading typed times and calculating runtime (Decision 33).
@Suite struct ReportTimeTests {
    // Expected values are seconds after midnight (3:04 pm = 15 × 3600 + 4 × 60 = 54,240).
    @Test(arguments: [("3:04pm", 54_240), ("3:04 PM", 54_240), ("3:04:10 pm", 54_250),
                      ("~5:15 pm", 62_100), ("12:05 am", 300), ("12:05 pm", 43_500), ("15:04", 54_240)] as [(String, Int)])
    func readsClockTimes(text: String, seconds: Int) {
        #expect(ReportTime.clockSeconds(text) == seconds)
    }

    @Test(arguments: ["", "3pm", "13:00 pm", "3:75 pm", "abc", "25:00"])
    func rejectsUnreadableClockTimes(text: String) {
        #expect(ReportTime.clockSeconds(text) == nil)
    }

    @Test func readsDurations() {
        #expect(ReportTime.durationSeconds("34:11") == 2051)
        #expect(ReportTime.durationSeconds("1:02:11") == 3731)
        #expect(ReportTime.durationSeconds("34") == nil)
        #expect(ReportTime.durationSeconds("34:75") == nil)
    }

    @Test func runtimeIsShowDownMinusShowStart() throws {
        // The owner's Cherry Orchard matinee: start 3:04, total 2:12:21.
        let total = try #require(ReportTime.runtime(start: "3:04pm", down: "5:16:21 pm"))
        #expect(ReportTime.format(total) == "2:12:21")
        #expect(ReportTime.runtime(start: "11:30 pm", down: "12:10 am") == 40 * 60) // past midnight
        #expect(ReportTime.runtime(start: "3:04pm", down: "") == nil)
        #expect(ReportTime.format(2051) == "34:11")
    }
}

/// Report numbering, copy-forward, and layout. Names are made up.
@MainActor @Suite struct ReportTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let show: Show

    init() throws {
        container = try ShowStore.makeContainer(inMemory: true)
        show = Show(name: "Test Show")
        show.company = "Test Company"
        show.venue = "Studio A"
        show.credits = [TitledName(title: "Director", name: "Dana Director")]
        show.runSegmentLabels = ["Act 1", "Intermission", "Act 2"]
        container.mainContext.insert(show)
    }

    func texts(_ document: ReportDocument) -> [String] {
        document.blocks.flatMap { block -> [String] in
            switch block {
            case .text(let text, _): [text]
            case .heading(let title, _): [title]
            case .numbered(let items): items
            case .schedule(let items): items.map { "\($0.time) \($0.text)" }
            case .logo, .gap: []
            }
        }
    }

    @Test func numbersContinueAndVenueCopiesButNotesDont() {
        let first = show.newReport(.rehearsal, in: context)
        #expect(first.number == 1)
        #expect(first.venueName == "Studio A")
        first.venueName = "Rehearsal Hall"
        first.setNoteText("Need a teacup", for: "props", in: context)

        let second = show.newReport(.rehearsal, in: context)
        #expect(second.number == 2)
        #expect(second.venueName == "Rehearsal Hall")
        #expect(second.noteText(for: "props") == "")
    }

    @Test func performanceReportsNumberSeparatelyAndCopyPersonnel() {
        _ = show.newReport(.rehearsal, in: context)
        let first = show.newReport(.performance, in: context)
        #expect(first.number == 1)
        #expect(first.performanceNumber == 1)
        #expect(first.runSegments.map(\.label) == ["Act 1", "Intermission", "Act 2"])
        first.personnel = [TitledName(title: "Deck Stage Manager", name: "Dee Deck")]
        first.performanceNumber = 2

        let second = show.newReport(.performance, in: context)
        #expect(second.performanceNumber == 3)
        #expect(second.personnel == first.personnel)
    }

    @Test func layoutFollowsTemplateWithEmptyTextAndNumberedLines() {
        let report = show.newReport(.rehearsal, in: context)
        report.setNoteText("Paper money for Pishchik\n\nDiet ginger ale as champagne\n", for: "props", in: context)
        let lines = texts(ReportDocument(report: report))
        #expect(lines.contains("Rehearsal Report 1"))
        #expect(lines.contains("Director: Dana Director"))

        // Sections appear in template order.
        let titles = ReportTemplate.rehearsal.sections.map(\.title)
        let positions = titles.compactMap { lines.firstIndex(of: $0) }
        #expect(positions.count == titles.count && positions == positions.sorted())

        // Blank lines are dropped; empty sections get the template's text.
        let props = lines.firstIndex(of: "Props")
        #expect(props.map { Array(lines[($0 + 1)...($0 + 2)]) } == ["Paper money for Pishchik", "Diet ginger ale as champagne"])
        #expect(lines.filter { $0 == "Nothing today, thanks!" }.count == titles.count - 1)
    }

    @Test func performanceLayoutIncludesTimingAndRuntime() {
        let report = show.newReport(.performance, in: context)
        report.curtainTime = "3:00pm"
        report.showStart = "3:04pm"
        report.showDown = "5:16:21 pm"
        report.runSegments[0].duration = "34:11"
        let lines = texts(ReportDocument(report: report))
        #expect(lines.contains("Performance Report #1"))
        #expect(lines.contains("3:00pm Performance #1"))
        #expect(lines.contains("Show Detained?: n/a"))
        #expect(lines.contains("Act 1: 34:11"))
        #expect(!lines.contains { $0.hasPrefix("Intermission:") }) // no length typed
        #expect(lines.contains("Total Runtime: 2:12:21"))
        #expect(lines.contains("Nothing today, thank you!"))
    }

    @Test func footerUsesReportContactButNeverMedicalNotes() {
        let psm = Contact(name: "Pat Manager", category: .production)
        psm.phone = "555-0100"; psm.email = "pat@example.com"
        let note = MedicalNote(text: "Bee sting allergy")
        context.insert(psm); context.insert(note)
        psm.show = show; psm.medicalNote = note
        show.reportContact = psm

        let lines = texts(ReportDocument(report: show.newReport(.rehearsal, in: context)))
        #expect(lines.suffix(3) == ["Please contact Pat Manager with any questions or concerns.", "555-0100", "pat@example.com"])
        #expect(!lines.contains { $0.contains("Bee sting") })
    }

    @Test func titleMatchesOwnersFileNames() throws {
        let report = show.newReport(.rehearsal, on: try Date("2026-02-26T19:00:00Z", strategy: .iso8601), in: context)
        report.number = 20
        #expect(ReportDocument(report: report).title == "Test Show Rehearsal Report 20 - 2.26.26")
    }

    /// A rehearsal report filled in like the owner's RR 20 (with made-up names).
    func sampleReport() -> Report {
        show.credits = [TitledName(title: "Playwright", name: "Pat Writer"), TitledName(title: "Director", name: "Dana Director")]
        let psm = Contact(name: "Sam Manager", category: .production)
        psm.phone = "(555) 010-0100"; psm.email = "sam@example.com"
        context.insert(psm); psm.show = show; show.reportContact = psm
        let r = show.newReport(.rehearsal, in: context)
        r.number = 20; r.startTime = "6:00 pm"; r.endTime = "9:30 pm"
        r.venueAddress = "100 Main Street"
        r.scheduleNote = "adjusted from Daily Call"
        r.schedule = [ScheduleItem(time: "6:00 pm", text: "Notes"), ScheduleItem(time: "7:09 pm", text: "Run start"),
                      ScheduleItem(time: "9:30 pm", text: "End of Day")]
        r.setNoteText("Rehearsal Recap: We started the day with notes, and then moved on to work several scenes to apply some of the more complex notes. We then started a run through.", for: "rehearsal", in: context)
        r.setNoteText("Paper money for the 800 roubles, please.\nDiet ginger ale as the champagne.\nDecaf coffee is fine.", for: "props", in: context)
        r.nextDate = Calendar.current.date(byAdding: .day, value: 2, to: r.date)
        r.nextDetails = "2:00 pm – 5:30 pm"
        return r
    }

    @Test func pdfContainsTheWholeReport() throws {
        let document = ReportDocument(report: sampleReport())
        let data = ReportRenderer.pdf(document)
        let pdf = try #require(PDFDocument(data: data))
        let text = (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n")
        #expect(pdf.pageCount >= 2) // 14 sections don't fit on one page
        for expected in ["Rehearsal Report 20", "Today’s Schedule", "Run start", "Diet ginger ale as the champagne.",
                         "Miscellaneous", "Next Rehearsal:", "Please contact Sam Manager"] {
            #expect(text.contains(expected), "missing \(expected)")
        }
    }

    @Test func emailBodyHasTheReportTextSafelyEscaped() {
        let report = sampleReport()
        report.setNoteText("Use <b>real</b> tea & lemon", for: "misc", in: context)
        let html = ReportRenderer.html(ReportDocument(report: report))
        #expect(html.contains("<b>Props</b>"))
        #expect(html.contains("<li>Diet ginger ale as the champagne.</li>"))
        #expect(html.contains("<li>Use &lt;b&gt;real&lt;/b&gt; tea &amp; lemon</li>")) // typed text can't inject HTML
        #expect(html.contains("Please contact Sam Manager"))
    }

    @Test func macMailDraftHasRecipientsBodyAndPDF() throws {
        let document = ReportDocument(report: sampleReport())
        let draft = MailDraft(document: document, to: ["ada@example.com", "ben@example.com"], cc: ["dee@example.com"])
        let eml = try #require(String(data: draft.emlData(), encoding: .utf8))
        #expect(eml.hasPrefix("X-Unsent: 1\r\n"))
        #expect(eml.contains("\r\nTo: ada@example.com, ben@example.com\r\n"))
        #expect(eml.contains("\r\nCc: dee@example.com\r\n"))
        #expect(eml.contains("\r\nSubject: Test Show Rehearsal Report 20 - "))
        #expect(eml.contains("Content-Type: application/pdf; name=\"\(draft.pdfFileName)\""))

        // Both parts decode back to exactly what was put in.
        let parts = eml.components(separatedBy: "Content-Transfer-Encoding: base64\r\n\r\n").dropFirst()
            .map { Data(base64Encoded: $0.components(separatedBy: "\r\n--")[0], options: .ignoreUnknownCharacters) }
        #expect(parts.count == 2)
        #expect(parts.first.flatMap { $0.flatMap { String(data: $0, encoding: .utf8) } } == draft.htmlBody)
        #expect(parts.last.flatMap { $0 } == draft.pdf)
    }

    @Test func draftLeavesOutEmptyCcAndEncodesNonASCIISubject() throws {
        var draft = MailDraft(document: ReportDocument(report: sampleReport()), to: ["ada@example.com"], cc: [])
        draft.subject = "Chekhov’s Report"
        let eml = try #require(String(data: draft.emlData(), encoding: .utf8))
        #expect(!eml.contains("\r\nCc:"))
        #expect(eml.contains("Subject: =?utf-8?B?\(Data("Chekhov’s Report".utf8).base64EncodedString())?="))
    }

    @Test func fileNamesDropCharactersFileSystemsReject() {
        #expect(MailDraft.fileName("Show: Act 1/2 - 2.26.26", extension: "pdf") == "Show- Act 1-2 - 2.26.26.pdf")
        #expect(MailDraft.fileName("  ", extension: "eml") == "Report.eml")
    }

    @Test func deletingReportDeletesItsNotes() throws {
        let report = show.newReport(.rehearsal, in: context)
        report.setNoteText("Note", for: "props", in: context)
        try context.save()
        context.delete(report)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<DepartmentNote>()) == 0)
    }
}

/// Daily Calls in the owner's Three Sisters format. Names are made up.
@MainActor @Suite struct DailyCallTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let show: Show

    init() throws {
        container = try ShowStore.makeContainer(inMemory: true)
        show = Show(name: "Test Show")
        show.venue = "Studio A"
        show.venueAddress = "100 Main Street\nSpringfield"
        container.mainContext.insert(show)
    }

    func actor(_ name: String, _ honorific: Honorific) -> Contact {
        let contact = Contact(name: name, category: .cast)
        contact.honorific = honorific
        context.insert(contact); contact.show = show
        return contact
    }

    func character(_ name: String, played by: Contact? = nil) -> ShowCharacter {
        let character = ShowCharacter(name: name)
        context.insert(character); character.show = show
        character.actor = by
        return character
    }

    func lines(_ call: DailyCall) -> [String] {
        ReportDocument(dailyCall: call).blocks.flatMap { block -> [String] in
            switch block {
            case .text(let text, _): [text]
            case .heading(let title, _): [title]
            case .numbered(let items): items
            case .gap: [""]
            case .logo, .schedule: []
            }
        }
    }

    @Test func calledNamesUseHonorificAndLastName() {
        #expect(actor("Ada May Lovelace", .ms).calledName == "Ms. Lovelace")
        #expect(actor("Ben Actor", .none).calledName == "Ben Actor")
        #expect(character("Irina", played: actor("Nina Hale", .ms)).callLabel == "Irina (Ms. Hale)")
        #expect(character("Rode").callLabel == "Rode") // not cast yet
    }

    @Test func layoutMatchesOwnersDailyCall() throws {
        let irina = character("Irina", played: actor("Nina Hale", .ms))
        let masha = character("Masha", played: actor("Mia Wills", .ms))
        let rode = character("Rode")
        let scene = ShowScene(number: "2-7")
        context.insert(scene); scene.show = show

        let call = show.newDailyCall(today: try Date("2026-04-08T16:00:00Z", strategy: .iso8601), in: context)
        let block = call.addBlock(.rehearsal, in: context)
        block.time = "6:30 – 7:15"; block.scene = scene; block.pages = "30-35"; block.activity = "Blocking"
        block.setCall(character: irina, optional: false, in: context)
        block.setCall(character: rode, optional: false, in: context)
        block.setCall(character: masha, optional: true, in: context)
        call.notes = "Please bring pencils"

        #expect(lines(call) == [
            "Thursday, April 9, 2026", "Daily Call", "",
            "Studio A", "100 Main Street", "Springfield", "",
            "6:30 – 7:15", "Irina (Ms. Hale)", "Rode", "(Masha (Ms. Wills))", "2-7", "Pages 30-35", "Blocking", "",
            "Notes", "Please bring pencils",
        ])
        #expect(ReportDocument(dailyCall: call).title == "Test Show - Daily Call April 9")
    }

    @Test func fittingsAndCrewCallsAreLabelled() {
        let crew = Contact(name: "Pat Crew", category: .crew)
        crew.role = "Deck Crew"
        context.insert(crew); crew.show = show
        let call = show.newDailyCall(in: context)
        let fitting = call.addBlock(.fitting, in: context)
        fitting.time = "5:00"
        fitting.setCall(character: character("Irina", played: actor("Nina Hale", .ms)), optional: false, in: context)
        let crewCall = call.addBlock(.crew, in: context)
        crewCall.time = "6:00"; crewCall.activity = "Preset"
        crewCall.setCall(contact: crew, optional: false, in: context)

        let text = lines(call)
        #expect(text.contains("Costume Fitting"))
        #expect(text.contains("Crew Call"))
        #expect(text.contains("Pat Crew (Deck Crew)"))
        #expect(text.firstIndex(of: "5:00")! < text.firstIndex(of: "6:00")!) // block order kept
    }

    @Test func settingCallStatusUpdatesOrRemoves() {
        let irina = character("Irina")
        let block = show.newDailyCall(in: context).addBlock(.rehearsal, in: context)
        block.setCall(character: irina, optional: false, in: context)
        block.setCall(character: irina, optional: true, in: context)
        #expect(block.entries?.count == 1)
        #expect(block.sortedEntries.first?.label == "(Irina)")
        block.setCall(character: irina, optional: nil, in: context)
        #expect(block.entries?.isEmpty == true)
    }

    @Test func newCallIsForTomorrowAtTheLastLocation() throws {
        let today = try Date("2026-04-08T16:00:00Z", strategy: .iso8601)
        let first = show.newDailyCall(today: today, in: context)
        #expect(first.locationName == "Studio A")
        #expect(Calendar.current.dateComponents([.day], from: today, to: first.date).day == 1)
        first.locationName = "Main Stage"
        #expect(show.newDailyCall(today: today, in: context).locationName == "Main Stage")
    }

    @Test func deletingCharacterOrActorUpdatesCalls() throws {
        let hale = actor("Nina Hale", .ms)
        let irina = character("Irina", played: hale)
        let rode = character("Rode")
        let block = show.newDailyCall(in: context).addBlock(.rehearsal, in: context)
        block.setCall(character: irina, optional: false, in: context)
        block.setCall(character: rode, optional: false, in: context)
        try context.save()

        context.delete(hale) // the role becomes uncast but stays on the call
        try context.save()
        #expect(block.sortedEntries.map(\.label) == ["Irina", "Rode"])

        context.delete(rode) // a deleted character leaves the call
        try context.save()
        #expect(block.sortedEntries.map(\.label) == ["Irina"])
    }

    @Test func dailyCallEmailHasNoAttachment() throws {
        let call = show.newDailyCall(in: context)
        let draft = MailDraft(document: ReportDocument(dailyCall: call), to: ["cast@example.com"], cc: [], attachPDF: false)
        let eml = try #require(String(data: draft.emlData(), encoding: .utf8))
        #expect(draft.pdf == nil)
        #expect(!eml.contains("application/pdf"))
        #expect(eml.contains("Content-Type: text/html"))
    }

    @Test func deletingShowDeletesCallsAndCharacters() throws {
        let block = show.newDailyCall(in: context).addBlock(.rehearsal, in: context)
        block.setCall(character: character("Irina"), optional: false, in: context)
        try context.save()
        context.delete(show)
        try context.save()
        for count in [try context.fetchCount(FetchDescriptor<DailyCall>()), try context.fetchCount(FetchDescriptor<CallBlock>()),
                      try context.fetchCount(FetchDescriptor<CallEntry>()), try context.fetchCount(FetchDescriptor<ShowCharacter>())] {
            #expect(count == 0)
        }
    }
}

/// Blocking dots (M3 step 1).
@MainActor @Suite struct BlockingTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let show: Show

    init() throws {
        container = try ShowStore.makeContainer(inMemory: true)
        show = Show(name: "Test Show")
        container.mainContext.insert(show)
    }

    func character(_ name: String) -> ShowCharacter {
        let character = ShowCharacter(name: name)
        context.insert(character); character.show = show
        character.ensureBlockingColor()
        return character
    }

    @Test func newCharactersGetTheLeastUsedColor() {
        let colors = (1...9).map { character("C\($0)").blockingColor }
        #expect(colors.prefix(8) == BlockingColor.allCases.map { Optional($0) }[...])
        #expect(colors[8] == .red)  // the palette repeats after 8
    }

    @Test func keepsAnExistingColor() {
        let harpagon = character("Harpagon")
        harpagon.blockingColor = .blue
        harpagon.ensureBlockingColor()
        #expect(harpagon.blockingColor == .blue)
        #expect(character("Elise").blockingColor == .red)
    }

    @Test func dotsAreInScriptOrderPerPage() {
        let late = show.addBlockingDot(at: ScriptLocation(pageIndex: 2, x: 0.1, y: 0.8), in: context)
        let first = show.addBlockingDot(at: ScriptLocation(pageIndex: 1, x: 0.5, y: 0.5), in: context)
        let early = show.addBlockingDot(at: ScriptLocation(pageIndex: 2, x: 0.9, y: 0.2), in: context)
        #expect(show.sortedBlockingDots == [first, early, late])
        #expect(show.blockingDots(onPage: 2) == [early, late])
    }

    @Test func movingADotLeavesItsMarginNoteInPlace() throws {
        let dot = show.addBlockingDot(at: ScriptLocation(pageIndex: 0, x: 0.4, y: 0.3), in: context)
        #expect(dot.noteY == nil && dot.preferredNoteY == 0.3) // starts level with the dot
        dot.moveDot(to: ScriptLocation(pageIndex: 0, x: 0.6, y: 0.5, lineText: "New line"))
        dot.moveDot(to: ScriptLocation(pageIndex: 0, x: 0.7, y: 0.6, lineText: "Newer line"))
        try context.save()
        let fresh = try #require(try ModelContext(container).fetch(FetchDescriptor<BlockingDot>()).first)
        #expect(fresh.preferredNoteY == 0.3)
        #expect(fresh.location.y == 0.6 && fresh.location.lineText == "Newer line")
    }

    @Test func movingADotPastAnotherReordersTheNotes() {
        let a = show.addBlockingDot(at: ScriptLocation(pageIndex: 0, x: 0.4, y: 0.2), in: context)
        let b = show.addBlockingDot(at: ScriptLocation(pageIndex: 0, x: 0.4, y: 0.5), in: context)
        a.moveDot(to: ScriptLocation(pageIndex: 0, x: 0.4, y: 0.4)) // still first: its note stays put
        #expect(show.blockingDots(onPage: 0) == [a, b])
        #expect(a.preferredNoteY == 0.2)
        a.moveDot(to: ScriptLocation(pageIndex: 0, x: 0.4, y: 0.6)) // now after b: its note goes with it
        #expect(show.blockingDots(onPage: 0) == [b, a])
        #expect(a.preferredNoteY == 0.6 && b.preferredNoteY == 0.5)
        a.moveDot(to: ScriptLocation(pageIndex: 0, x: 0.4, y: 0.3)) // and back again
        #expect(show.blockingDots(onPage: 0) == [a, b])
        #expect(a.preferredNoteY == 0.3)
    }

    @Test func dotsOnOneLineAreOrderedLeftToRight() {
        let line = "Get out of here at once"
        let order = BlockingOrder.sorted([
            ScriptLocation(pageIndex: 0, x: 0.7, y: 0.300, lineText: line),
            ScriptLocation(pageIndex: 0, x: 0.3, y: 0.305, lineText: line), // lower, but earlier in the line
            ScriptLocation(pageIndex: 0, x: 0.1, y: 0.330, lineText: "answer me back"),
            ScriptLocation(pageIndex: 0, x: 0.1, y: 0.800, lineText: line), // the same words again further down
            ScriptLocation(pageIndex: 0, x: 0.9, y: 0.100), // no text there
        ])
        #expect(order == [4, 1, 0, 2, 3])
    }

    @Test func marginNotesNeverCoverEachOther() {
        // Room for everyone: nothing moves.
        #expect(BlockingMargin.stack(centers: [100, 200], heights: [20, 20], pageHeight: 800) == [100, 200])
        // Same height on the page: the second is pushed below the first.
        #expect(BlockingMargin.stack(centers: [100, 100], heights: [20, 40], pageHeight: 800) == [100, 134])
        // Notes stay in the order the actions happen, even if an earlier one was left lower down.
        #expect(BlockingMargin.stack(centers: [105, 100], heights: [20, 20], pageHeight: 800) == [105, 129])
        // At the bottom of the page, notes are pushed up instead of off the page; at the top, down.
        #expect(BlockingMargin.stack(centers: [790, 795], heights: [20, 20], pageHeight: 800) == [766, 790])
        #expect(BlockingMargin.stack(centers: [0], heights: [20], pageHeight: 800) == [10])
        #expect(BlockingMargin.stack(centers: [], heights: [], pageHeight: 800).isEmpty)
    }

    @Test func stageAreaIsOptional() {
        let dot = show.addBlockingDot(at: ScriptLocation(), in: context)
        #expect(dot.stageArea == nil)
        dot.stageArea = .downLeft
        #expect(dot.stageAreaRaw == "DSL")
        dot.stageArea = nil
        #expect(dot.stageAreaRaw == "")
        dot.stageAreaRaw = "OFFSTAGE"
        #expect(dot.stageArea == nil)
        #expect(Set(StageArea.groundPlan.joined()) == Set(StageArea.allCases))
    }

    @Test func movementDetailsReadAsShorthandAndWords() {
        let dot = show.addBlockingDot(at: ScriptLocation(), in: context)
        dot.character = character("Harpagon")
        #expect(dot.pageLabel == "Harpagon")
        dot.enters = true; dot.entersFrom = " SL door "
        dot.stageArea = .downLeft
        dot.crosses = true; dot.crossesTo = "DS of table"
        dot.posture = .sits
        dot.exits = true // no place given
        #expect(dot.pageLabel == "Harpagon · ENT SL door · DSL · X DS of table · SIT · EXIT")
        #expect(dot.details(short: false) == ["Enters from SL door", "Downstage Left", "Crosses to DS of table", "Sits", "Exits"])
        dot.postureRaw = "KNEELS"
        #expect(dot.posture == nil)
    }

    @Test func placesSuggestPlacesUsedBeforeThenStageAreas() {
        let a = show.addBlockingDot(at: ScriptLocation(), in: context)
        a.entersFrom = "SL door"; a.crossesTo = "DSL"
        let b = show.addBlockingDot(at: ScriptLocation(), in: context)
        b.exitsTo = "Vom 2"; b.entersFrom = "SL door "
        #expect(show.blockingPlaces == ["SL door", "Vom 2"] + StageArea.allCases.map(\.rawValue))
    }

    @Test func movementSurvivesSaveAndRefetch() throws {
        let dot = show.addBlockingDot(at: ScriptLocation(), in: context)
        dot.enters = true; dot.entersFrom = "UC arch"; dot.posture = .stands
        try context.save()
        let fresh = try #require(try ModelContext(container).fetch(FetchDescriptor<BlockingDot>()).first)
        #expect(fresh.enters && fresh.entersFrom == "UC arch" && fresh.posture == .stands && !fresh.exits)
    }

    @Test func deletingACharacterKeepsItsDots() throws {
        let valere = character("Valère")
        let dot = show.addBlockingDot(at: ScriptLocation(pageIndex: 0, x: 0.2, y: 0.3, lineText: "VALERE Elise"), in: context)
        dot.character = valere
        try context.save()
        context.delete(valere)
        try context.save()
        #expect(show.blockingDots?.count == 1)
        #expect(dot.character == nil)
        #expect(dot.location.lineText == "VALERE Elise")
    }

    @Test func deletingTheShowDeletesItsDots() throws {
        let dot = show.addBlockingDot(at: ScriptLocation(), in: context)
        dot.character = character("Cléante")
        try context.save()
        context.delete(show)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<BlockingDot>()) == 0)
    }

    // Handwritten blocking (Decision 81).

    @Test func handwritingStartingWithACharacterLinksIt() {
        let harpagon = character("Harpagon"), valere = character("Valère")
        let laFleche = character("La Flèche")
        _ = character("Mariane"); _ = character("Marianne's Maid")
        #expect(show.characterAndNote(from: "HARP X DSL") == (harpagon, "X DSL"))
        #expect(show.characterAndNote(from: "harpagon: sits") == (harpagon, "sits"))
        #expect(show.characterAndNote(from: "VALERE ENT SR") == (valere, "ENT SR"))
        #expect(show.characterAndNote(from: "La Fleche X DS of table") == (laFleche, "X DS of table"))
        #expect(show.characterAndNote(from: "Mariane X UC") .0?.name == "Mariane") // full name beats a longer one
    }

    @Test func handwritingWithoutACharacterStaysAsWritten() {
        _ = character("Harpagon"); _ = character("Mariane"); _ = character("Marianne's Maid")
        _ = character("Cléante"); _ = character("Exito") // starts like EXIT
        #expect(show.characterAndNote(from: "X DSL") == (nil, "X DSL"))          // too short to be a name
        #expect(show.characterAndNote(from: "Ha X DSL") == (nil, "Ha X DSL"))    // 2 letters
        #expect(show.characterAndNote(from: "Mari X UC") == (nil, "Mari X UC"))  // two characters start "Mari"
        #expect(show.characterAndNote(from: "EXIT UC") == (nil, "EXIT UC"))      // shorthand, never a name
        #expect(show.characterAndNote(from: "  all freeze ") == (nil, "all freeze"))
        #expect(show.characterAndNote(from: "") == (nil, ""))
    }

    @Test func notesShowOnTheLabel() throws {
        let dot = show.addBlockingDot(at: ScriptLocation(), in: context)
        dot.inkData = Data([1])
        #expect(dot.pageLabel == "Handwritten note") // not read yet
        dot.note = "X DS of table"
        #expect(dot.pageLabel == "X DS of table")
        dot.character = character("Harpagon")
        dot.posture = .sits
        #expect(dot.pageLabel == "Harpagon · SIT · X DS of table")
        try context.save()
        let fresh = try #require(try ModelContext(container).fetch(FetchDescriptor<BlockingDot>()).first)
        #expect(fresh.note == "X DS of table" && fresh.inkData == Data([1]))
    }
}

/// Line notes (M3 step 2), using rows from the owner's Cherry Orchard sheet. Actor names are made up.
@MainActor @Suite struct LineNoteTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let show: Show

    init() throws {
        container = try ShowStore.makeContainer(inMemory: true)
        show = Show(name: "The Cherry Orchard")
        container.mainContext.insert(show)
    }

    func character(_ name: String, actor: String? = nil, email: String = "") -> ShowCharacter {
        let character = ShowCharacter(name: name)
        context.insert(character); character.show = show
        if let actor {
            let contact = Contact(name: actor, category: .cast)
            contact.email = email
            context.insert(contact); contact.show = show
            character.actor = contact
        }
        return character
    }

    func note(_ character: ShowCharacter?, page: Int, y: Double, _ type: LineNoteType, _ details: String = "",
              line: String = "A line.", sent: Date? = nil) -> LineNote {
        let note = show.addLineNote(at: ScriptLocation(pageIndex: page, x: 0.5, y: y, lineText: line), type: type,
                                    character: character, scene: nil, details: details, correctLine: line, in: context)
        note.sentAt = sent
        return note
    }

    @Test func typesMatchTheOwnersKey() {
        #expect(LineNoteType.allCases.map(\.rawValue) == ["D", "A", "P", "S", "R", "Rv", "L"])
        #expect(LineNoteType.calledLine.name == "Called Line")
        let note = LineNote(location: ScriptLocation(), type: .dropped)
        note.typeRaw = "X"
        #expect(note.type == .review)
    }

    @Test func correctLineStartsAsTheTappedLine() {
        let note = LineNote(location: ScriptLocation(lineText: "Leoníd Andréich isn’t here yet."), type: .replaced)
        #expect(note.correctLine == "Leoníd Andréich isn’t here yet.")
    }

    @Test func highlightsShowUntilTheNoteIsEmailed() throws {
        let box = HighlightBox(x: 0.2, y: 0.3, width: 0.4, height: 0.02)
        let note = show.addLineNote(at: ScriptLocation(pageIndex: 4, y: 0.3), type: .replaced, character: character("Firs"), scene: nil,
                                    details: "", correctLine: "", highlight: [box], in: context)
        try context.save()
        #expect(try ModelContext(container).fetch(FetchDescriptor<LineNote>()).first?.highlight == [box])
        #expect(show.lineNoteHighlights(onPage: 4) == [box] && show.lineNoteHighlights(onPage: 5).isEmpty)
        note.sentAt = .now
        #expect(show.lineNoteHighlights(onPage: 4).isEmpty)
    }

    @Test func batchesHoldOnlyUnsentNotesPerActorInScriptOrder() {
        let firs = character("Firs", actor: "Tom Actor", email: "tom@example.com")
        let late = note(firs, page: 10, y: 0.8, .replaced, "were for would")
        let early = note(firs, page: 10, y: 0.2, .dropped, "about")
        _ = note(firs, page: 7, y: 0.5, .skipped, sent: .now)
        let batches = show.unsentLineNoteBatches
        #expect(batches.count == 1)
        #expect(batches.first?.notes == [early, late])
        #expect(batches.first?.problem == nil)
    }

    @Test func actorWithTwoRolesGetsOneBatch() {
        let station = character("Stationmaster", actor: "Sam Actor", email: "sam@example.com")
        let beggar = ShowCharacter(name: "Beggar")
        context.insert(beggar); beggar.show = show
        beggar.actor = station.actor
        _ = note(station, page: 30, y: 0.1, .calledLine)
        _ = note(beggar, page: 20, y: 0.1, .added)
        let batches = show.unsentLineNoteBatches
        #expect(batches.count == 1)
        #expect(batches.first?.characterNames == "Beggar/Stationmaster")
        #expect(LineNoteEmail(batch: batches[0], show: show).showsCharacter)
    }

    @Test func uncastAndEmaillessActorsAreFlagged() {
        _ = note(character("Yasha"), page: 1, y: 0.1, .dropped)
        _ = note(character("Varya", actor: "Claudia Actor"), page: 1, y: 0.2, .dropped)
        _ = note(nil, page: 1, y: 0.3, .dropped)
        let batches = show.unsentLineNoteBatches
        #expect(batches.map(\.characterNames) == ["Varya", "Yasha"])
        #expect(batches[0].problem == "Claudia Actor has no email address in Contacts.")
        #expect(batches[1].problem?.hasPrefix("Not cast") == true)
    }

    @Test func markingSentRemovesNotesFromTheNextEmail() {
        let lopakhin = character("Lopakhin", actor: "Dee Actor", email: "dee@example.com")
        _ = note(lopakhin, page: 2, y: 0.1, .replaced)
        show.unsentLineNoteBatches.forEach { $0.markSent() }
        #expect(show.unsentLineNoteBatches.isEmpty)
        let next = note(lopakhin, page: 3, y: 0.1, .added)
        #expect(show.unsentLineNoteBatches.first?.notes == [next])
    }

    @Test func emailLooksLikeTheActorTab() throws {
        let script = Script(fileName: "s.pdf", pdfData: Data(), pageCount: 60, pageOffset: 2)
        context.insert(script); script.show = show
        let scene = ShowScene(number: "3.7")
        context.insert(scene); scene.show = show
        let firs = character("Firs", actor: "Tom Actor", email: " tom@example.com ")
        let n = note(firs, page: 42, y: 0.1, .replaced, "Isn't here yet with <hasn't> arrived yet", line: "Leoníd Andréich isn’t here yet.")
        n.scene = scene
        let batch = try #require(show.unsentLineNoteBatches.first)
        let date = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 2, day: 27, hour: 22)))
        let email = LineNoteEmail(batch: batch, show: show, date: date)
        #expect(email.title == "Firs's Line Notes")
        #expect(email.subject.hasPrefix("The Cherry Orchard - Line Notes February"))
        #expect(email.rows == [.init(character: "Firs", scene: "3.7", page: "41", type: "R",
                                     description: "Isn't here yet with <hasn't> arrived yet", correctLine: "Leoníd Andréich isn’t here yet.")])
        #expect(!email.showsCharacter)
        #expect(email.html.contains("&lt;hasn't&gt;"))
        #expect(email.html.contains("Called Line"))
        let draft = email.draft(to: "tom@example.com")
        #expect(draft.to == ["tom@example.com"] && draft.cc.isEmpty)
        #expect(draft.pdfFileName == "The Cherry Orchard - Firs's Line Notes - 2.27.26.pdf")
        let pdfData = try #require(draft.pdf)
        let pdf = try #require(PDFDocument(data: pdfData))
        let text = try #require(pdf.string)
        for expected in ["Firs's Line Notes", "Called Line", "Correct Line", "3.7", "41", "<hasn't>", "Leoníd Andréich isn’t here yet."] {
            #expect(text.contains(expected), "PDF is missing \(expected)")
        }
    }

    @Test func longPDFRepeatsTheHeaderOnEveryPage() throws {
        let firs = character("Firs", actor: "Tom Actor", email: "tom@example.com")
        for i in 0..<60 {
            _ = note(firs, page: i, y: 0.5, .replaced, "Description number \(i) that runs long enough to wrap onto a second line in its column",
                     line: "Correct line number \(i), also long enough that it may need to wrap inside the table cell.")
        }
        let batch = try #require(show.unsentLineNoteBatches.first)
        let pdf = try #require(PDFDocument(data: LineNotePDF.pdf(LineNoteEmail(batch: batch, show: show))))
        #expect(pdf.pageCount > 2)
        for index in 0..<pdf.pageCount {
            #expect(pdf.page(at: index)?.string?.contains("Correct Line") == true, "page \(index + 1) has no header")
        }
        let all = try #require(pdf.string)
        #expect(all.contains("Description number 0 ") && all.contains("Description number 59 "))
        #expect(pdf.page(at: 0)?.bounds(for: .mediaBox).width == 792) // landscape
    }

    @Test func deletingACharacterKeepsNotesAndDeletingTheShowRemovesThem() throws {
        let anya = character("Anya")
        let kept = note(anya, page: 1, y: 0.1, .dropped)
        try context.save()
        context.delete(anya)
        try context.save()
        #expect(kept.character == nil)
        #expect(show.lineNotes?.count == 1)
        context.delete(show)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<LineNote>()) == 0)
    }
}

@MainActor @Suite struct BreakTimerTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let show: Show

    init() throws {
        container = try ShowStore.makeContainer(inMemory: true)
        show = Show(name: "The Miser")
        container.mainContext.insert(show)
    }

    /// A local time on a fixed day, so the clock text doesn't depend on the test machine's time zone.
    func time(_ hour: Int, _ minute: Int, day: Int = 16) throws -> Date {
        try #require(Calendar.current.date(from: DateComponents(year: 2027, month: 2, day: day, hour: hour, minute: minute)))
    }

    @Test func clockFollowsThe50MinuteAnd110Rules() throws {
        let report = show.newReport(.rehearsal, in: context)
        let start = try time(14, 0)
        report.startRehearsal(at: start)
        #expect(report.timerReading(at: start.addingTimeInterval(44 * 60))?.stage == .working)
        #expect(report.timerReading(at: start.addingTimeInterval(45 * 60))?.stage == .warning)
        #expect(report.timerReading(at: start.addingTimeInterval(50 * 60))?.stage == .breakDue)
        #expect(report.timerReading(at: start.addingTimeInterval(52 * 60))?.remaining == -120)

        report.toggleExtended()
        #expect(report.timerReading(at: start.addingTimeInterval(64 * 60))?.stage == .working)
        #expect(report.timerReading(at: start.addingTimeInterval(65 * 60))?.stage == .warning)
        #expect(report.timerReading(at: start.addingTimeInterval(70 * 60))?.stage == .breakDue)

        report.takeBreak(at: start.addingTimeInterval(70 * 60))
        #expect(report.timerReading(at: start.addingTimeInterval(79 * 60))?.stage == .onBreak)
        #expect(report.timerReading(at: start.addingTimeInterval(80 * 60))?.stage == .breakOver)
    }

    @Test func minimizedBarShowsTheClockAndWhatIsNext() throws {
        let report = show.newReport(.rehearsal, in: context)
        let start = try time(14, 0)
        func bar(at now: Date) throws -> String {
            let reading = try #require(report.timerReading(at: now))
            return "\(report.barCaption(reading)) | \(reading.clockText)"
        }
        report.startRehearsal(at: start)
        #expect(try bar(at: start.addingTimeInterval(1)) == "5-minute break at 2:50 pm | 49:59")
        #expect(try bar(at: start.addingTimeInterval(46 * 60)) == "Break soon: let the director know | 4:00")
        #expect(try bar(at: start.addingTimeInterval(50 * 60)) == "The 5-minute break is due | +0:00")

        report.takeBreak(at: start.addingTimeInterval(50 * 60))
        #expect(try bar(at: start.addingTimeInterval(52 * 60)) == "On break, back at 2:55 pm | 3:00")
        #expect(try bar(at: start.addingTimeInterval(56 * 60 + 20)) == "Break is over | +1:20")
    }

    @Test func breaksAreWrittenToTheReportInTheApprovedFormat() throws {
        let report = show.newReport(.rehearsal, in: context)
        report.setNoteText("Ms. Hulse 5 min late", for: Report.breakSectionKey, in: context)
        report.startRehearsal(at: try time(14, 0))
        #expect(report.startTime == "2:00 pm")

        report.takeBreak(at: try time(14, 50))
        report.endBreak(at: try time(14, 56), in: context)
        #expect(report.timerPhase == .working)
        #expect(report.timerExtended == false)

        report.toggleExtended()
        report.takeBreak(at: try time(16, 6))
        report.endBreak(at: try time(16, 16), in: context)
        #expect(report.timerExtended == false) // the next block is 50 minutes again

        #expect(report.noteText(for: Report.breakSectionKey) == """
            Ms. Hulse 5 min late
            5-minute break 2:50–2:56 pm (after 50 min of work; 50 min total)
            10-minute break 4:06–4:16 pm (after 1:10 of work; 2:06 total)
            """)
    }

    @Test func breakAcrossNoonShowsBothAmAndPm() throws {
        let report = show.newReport(.rehearsal, in: context)
        report.startRehearsal(at: try time(11, 8))
        report.takeBreak(at: try time(11, 58))
        #expect(report.breakLine(endingAt: try time(12, 4)) == "5-minute break 11:58 am–12:04 pm (after 50 min of work; 50 min total)")
    }

    @Test func endingRehearsalLogsABreakInProgressAndFillsTheEndTime() throws {
        let report = show.newReport(.rehearsal, in: context)
        report.startRehearsal(at: try time(14, 0))
        report.takeBreak(at: try time(14, 50))
        report.endRehearsal(at: try time(15, 0), in: context)
        #expect(report.timerPhase == nil)
        #expect(report.endTime == "3:00 pm")
        #expect(report.noteText(for: Report.breakSectionKey) == "5-minute break 2:50–3:00 pm (after 50 min of work; 50 min total)")

        // Times already typed are never overwritten.
        let typed = show.newReport(.rehearsal, in: context)
        typed.startTime = "1:55 pm"
        typed.endTime = "6:00 pm"
        typed.startRehearsal(at: try time(14, 0))
        typed.endRehearsal(at: try time(17, 0), in: context)
        #expect(typed.startTime == "1:55 pm")
        #expect(typed.endTime == "6:00 pm")
    }

    @Test func timerUsesTodaysReportOrStartsOne() throws {
        let yesterday = show.newReport(.rehearsal, on: try time(10, 0, day: 15), in: context)
        let now = try time(10, 0)
        let today = show.timerReport(now: now, in: context)
        #expect(today !== yesterday)
        #expect(today.number == 2)
        #expect(Calendar.current.isDate(today.date, inSameDayAs: now))
        #expect(show.timerReport(now: now, in: context) === today) // reused, not duplicated

        // A timer still running (e.g. past midnight) keeps writing to its own report.
        yesterday.startRehearsal(at: try time(22, 0, day: 15))
        #expect(show.timerReport(now: now, in: context) === yesterday)
    }

    @Test func alertsWarnFiveMinutesBeforeTheBreakAndAtItsEnd() throws {
        let report = show.newReport(.rehearsal, in: context)
        let start = try time(14, 0)
        report.startRehearsal(at: start)
        let working = report.timerAlerts(at: start)
        #expect(working.map(\.id) == ["breakTimer.warning", "breakTimer.due"])
        #expect(working.map(\.date) == [start.addingTimeInterval(45 * 60), start.addingTimeInterval(50 * 60)])
        #expect(working[0].body == "Let the director know: 5-minute break due at 2:50 pm.")

        report.toggleExtended()
        #expect(report.timerAlerts(at: start).map(\.date) == [start.addingTimeInterval(65 * 60), start.addingTimeInterval(70 * 60)])

        report.takeBreak(at: start.addingTimeInterval(70 * 60))
        let onBreak = report.timerAlerts(at: start.addingTimeInterval(70 * 60))
        #expect(onBreak.map(\.id) == ["breakTimer.breakOver"])
        #expect(onBreak.first?.date == start.addingTimeInterval(80 * 60))

        report.endRehearsal(at: start.addingTimeInterval(75 * 60), in: context)
        #expect(report.timerAlerts(at: start).isEmpty)
    }

    @Test func timerStateSurvivesSaveAndRefetch() throws {
        let report = show.newReport(.rehearsal, in: context)
        report.startRehearsal(at: try time(14, 0))
        report.toggleExtended()
        try context.save()
        let fresh = ModelContext(container)
        let fetched = try #require(try fresh.fetch(FetchDescriptor<Report>()).first)
        #expect(fetched.timerPhase == .working)
        #expect(fetched.timerExtended)
        #expect(fetched.timerWorkStart == (try time(14, 0)))
    }
}

/// Highlighting a line for a line note (Decisions 92–94): who is speaking, and which words were covered.
@Suite struct ScriptHighlightTests {
    let names = ["Harpagon", "Valère", "Élise", "Master Jacques", "La Flèche", "Firs"]

    func heading(_ line: String) -> ScriptSpeaker.Heading? {
        ScriptSpeaker.heading(of: line, names: names, showName: "The Miser")
    }

    @Test(arguments: [
        ("VALERE Elise, my darling.", 1, "Elise, my darling."),
        ("HARPAGON. Thief!", 0, "Thief!"),
        ("HARPAGON (aside) Thief!", 0, "(aside) Thief!"),
        ("LA FLECHE: What have I done?", 4, "What have I done?"),
        ("Firs. Isn't here yet.", 5, "Isn't here yet."),
        ("Harpagon: Thief!", 0, "Thief!"),
        ("HARP. Thief!", 0, "Thief!"),
        ("JACQUES I am the cook.", 3, "I am the cook."),
        ("ELISE", 2, ""),
    ])
    func readsTheSpeaker(line: String, index: Int, rest: String) {
        #expect(heading(line)?.nameIndex == index)
        #expect(heading(line)?.rest == rest)
    }

    @Test(arguments: ["Elise, my darling.", "Harpagon is a miser.", "HARPAGON! Come back!", "HARPAGON'S money box", "Firs.",
                      "and then I sighed.", "ACT ONE", "THE MISER 23", "23 THE MISER", "NO! Thief!", "I DO love you.", "I’LL go.", ""])
    func dialogueAndHeadersAreNotSpeakers(line: String) {
        #expect(heading(line) == nil)
    }

    @Test func someoneMissingFromCharactersIsNamedNotGuessed() {
        #expect(heading("BRINDAVOINE I am here.") == .init(nameIndex: nil, printed: "BRINDAVOINE", rest: "I am here."))
        let found = ScriptSpeaker.find(in: ["HARPAGON Thief!", "BRINDAVOINE I am here,", "sir, as you asked."],
                                       names: names, showName: "The Miser")
        #expect(found?.printed == "BRINDAVOINE" && found?.nameIndex == nil)
    }

    @Test func aContinuedSpeechBelongsToTheNearestNameAbove() {
        let found = ScriptSpeaker.find(in: ["ELISE I sigh.", "VALERE My darling,", "do not sigh", "for me."], names: names, showName: "")
        #expect(found?.nameIndex == 1)
    }

    /// Three lines 14 pt apart, from x = 72 to 400.
    let lines = (0..<3).map { CGRect(x: 72, y: 100 + 14 * CGFloat($0), width: 328, height: 12) }

    func spans(_ strokes: [[CGPoint]]) -> [HighlightRegion.Span] { HighlightRegion.spans(strokes: strokes, lines: lines) }

    @Test func aWobblyStrokeStaysOnOneLine() {
        #expect(spans([[CGPoint(x: 100, y: 117), CGPoint(x: 150, y: 123), CGPoint(x: 200, y: 119)]]) == [.init(line: 1, minX: 100, maxX: 200)])
        // Right to left works too.
        #expect(spans([[CGPoint(x: 200, y: 120), CGPoint(x: 100, y: 121)]]) == [.init(line: 1, minX: 100, maxX: 200)])
    }

    @Test func aTapTakesTheWholeLineAndAFarTapNothing() {
        #expect(spans([[CGPoint(x: 100, y: 106)]]).map(\.isWholeLine) == [true])
        #expect(spans([[CGPoint(x: 100, y: 300)]]).isEmpty)
    }

    @Test func oneStrokePerLineOrOneDragAcrossLines() {
        #expect(spans([[CGPoint(x: 300, y: 106), CGPoint(x: 400, y: 106)], [CGPoint(x: 72, y: 120), CGPoint(x: 150, y: 120)]])
                == [.init(line: 0, minX: 300, maxX: 400), .init(line: 1, minX: 72, maxX: 150)])
        #expect(spans([[CGPoint(x: 300, y: 106), CGPoint(x: 150, y: 134)]])
                == [.init(line: 0, minX: 300, maxX: 400), .init(line: 1, minX: 72, maxX: 400), .init(line: 2, minX: 72, maxX: 150)])
    }

    @Test func aLoopTakesOnlyTheLineInsideIt() {
        let loop = [CGPoint(x: 100, y: 120), CGPoint(x: 150, y: 111), CGPoint(x: 200, y: 120), CGPoint(x: 150, y: 130), CGPoint(x: 101, y: 121)]
        #expect(spans([loop]) == [.init(line: 1, minX: 100, maxX: 200)])
    }

    @Test(arguments: [(6, 7, "darling"), (0, 13, "my darling"), (0, 14, "my darling Elise"), (4, 9, "darling"), (5, 2, "darling"), (9, 1, "darling"), (2, 1, nil)])
    func highlightsSnapToWholeWords(location: Int, length: Int, expected: String?) {
        let text = "my darling Elise"
        let range = HighlightRegion.wholeWords(in: text, picked: NSRange(location: location, length: length))
        #expect(range.map { (text as NSString).substring(with: $0) } == expected)
    }
}

@MainActor @Suite struct ScriptPassageTests {
    let names = ["Elise", "Valère"]
    let document: PDFDocument

    init() throws {
        document = try #require(PDFDocument(data: makePDF(lines: ["VALERE Elise, my darling.", "ELISE I sigh because", "I am afraid of my father."])))
    }

    /// A straight stroke through some words, in points from the top left of the page.
    func stroke(over words: String) throws -> [CGPoint] {
        let page = try #require(document.page(at: 0))
        let range = ((page.string ?? "") as NSString).range(of: words)
        let box = try #require(page.selection(for: range)).bounds(for: page)
        return [CGPoint(x: box.minX, y: 792 - box.midY), CGPoint(x: box.maxX, y: 792 - box.midY)]
    }

    func passage(_ strokes: [[CGPoint]]) -> ScriptPassage {
        ScriptPassage(strokes: strokes, in: document, pageIndex: 0, characterNames: names, showName: "The Miser")
    }

    @Test func partOfALineGivesItsWordsAndSpeaker() throws {
        let passage = passage([try stroke(over: "my darling.")])
        #expect(passage.text == "my darling.")
        #expect(passage.speaker?.nameIndex == 1)
        #expect(passage.location.lineText == "VALERE Elise, my darling.")
        #expect(passage.boxes.count == 1 && passage.pageHasText)
    }

    @Test func aTapGivesTheWholeLineWithoutTheName() throws {
        #expect(passage([[try stroke(over: "darling")[0]]]).text == "Elise, my darling.")
    }

    @Test func aHighlightAcrossLinesJoinsThem() throws {
        let passage = passage([try stroke(over: "sigh because"), try stroke(over: "I am afraid")])
        #expect(passage.text == "sigh because I am afraid")
        #expect(passage.speaker?.nameIndex == 0 && passage.boxes.count == 2)
    }

    @Test func aContinuationLineFindsTheSpeakerAbove() throws {
        #expect(passage([try stroke(over: "my father.")]).speaker?.nameIndex == 0)
    }

    @Test func blankPagesKeepTheMarksOnly() throws {
        let blank = try #require(PDFDocument(data: makePDF(lines: [])))
        let passage = ScriptPassage(strokes: [[CGPoint(x: 100, y: 200), CGPoint(x: 300, y: 200)]], in: blank, pageIndex: 0,
                                    characterNames: names, showName: "")
        #expect(!passage.pageHasText && passage.text.isEmpty && passage.speaker == nil && passage.boxes.count == 1)
    }
}

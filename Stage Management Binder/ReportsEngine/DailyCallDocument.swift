import Foundation

extension ReportDocument {
    /// Lays out a Daily Call like the owner's Three Sisters call: date, "Daily Call", location, then each block
    /// (time, who's called, scene, pages, what happens), then notes. Rendered with the same `ReportRenderer`.
    @MainActor init(dailyCall call: DailyCall) {
        var b: [Block] = [.text(Self.longDate(call.date), .bold), .text("Daily Call", .reportTitle), .gap]

        let location = ([call.locationName] + call.locationAddress.components(separatedBy: .newlines)).filter { !$0.isEmpty }
        location.forEach { b.append(.text($0, .body)) }
        if !location.isEmpty { b.append(.gap) }

        for block in call.sortedBlocks {
            if !block.time.isEmpty { b.append(.text(block.time, .bold)) }
            if block.kind != .rehearsal { b.append(.text(block.kind.name, .emphasis)) }
            block.sortedEntries.forEach { b.append(.text($0.label, .body)) }
            if block.kind == .rehearsal {
                if let scene = block.scene { b.append(.text(scene.number, .body)) }
                if !block.pages.isEmpty { b.append(.text("Pages \(block.pages)", .body)) }
            }
            if !block.activity.isEmpty { b.append(.text(block.activity, .body)) }
            b.append(.gap)
        }

        let notes = Self.items(call.notes)
        if !notes.isEmpty {
            b.append(.heading("Notes", note: ""))
            b.append(.numbered(notes))
        }

        blocks = b
        title = "\(call.show?.name ?? "") - Daily Call \(call.date.formatted(.dateTime.month(.wide).day()))"
    }
}

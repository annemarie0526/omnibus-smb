# Architecture

The layers follow the brief (§10). Each layer may use the ones listed before it, never the ones after:

1. **ShowStore** (`Stage Management Binder/ShowStore`): SwiftData models and data rules. No UI.
2. **ScriptEngine** (`Stage Management Binder/ScriptEngine`): PDF validation, page numbering, coordinate mapping, line detection, rendering. No UI.
3. **ReportsEngine** (`Stage Management Binder/ReportsEngine`): report templates (section lists as data), reading typed times and calculating runtime, and laying a report out as a `ReportDocument` (a list of blocks). `ReportRenderer` turns that document into a paginated US Letter PDF (Core Text) and an HTML email body, so the preview, attachment, and email always match. `MailDraft` gathers recipients, subject, body, and PDF, and can write itself as an unsent `.eml` for Mail on Mac (Decision 46). No UI; the Send menu and Mail screens live in `AppUI/ReportSending.swift`.
4. **AppUI** (`Stage Management Binder/AppUI`): SwiftUI views.

All three are folders in one app target for now. If they ever need stricter boundaries, they can become local Swift packages without code changes.

## Data model (M1, M2, M3)

| Model | Purpose | Key fields |
|---|---|---|
| `Show` | One production; owns everything else | name, company, venue, createdAt, deletedAt |
| `Script` | Imported PDF, stored unmodified | fileName, pdfData (external storage), pageCount, pageOffset, importedAt |
| `Cue` | A called cue | number, typeRaw → `CueType`, note, standby, go, standbyLabel / goLabel (`LabelOffset?`, Decision 70) |
| `FrenchScene` | Start of a French scene | number, start, startLabel (`LabelOffset?`) |
| `ScriptLocation` (struct) | A point in the script | pageIndex, x, y (0–1), lineText |
| `LabelOffset` (struct) | Where a marker's label sits relative to its exact point, as a fraction of the page width and height (so it holds at any zoom); `nil` = label sits at the point (no callout line) | dx, dy |
| `ShowScene` | An act/scene ("1.1"), shared by props, presets, run sheet | number, title, presetNotes, start (`ScriptLocation?`, where it begins in the script, Decision 72), startLabel |
| `Prop` | A prop (F-005) | name, details, sourceRaw → `PropSource`, presetScene, runSheetEntries |
| `RunSheetEntry` | One run-sheet line | scene, page, action, responsible, sequence, props |
| `Contact` | Anyone on the production (brief's `CastMember`) | name, categoryRaw → `ContactCategory`, role (character or position), phone, email, emergency contact, medicalNote |
| `MedicalNote` | Medical/allergy notes, a separate record | text |
| `DistributionList` | Named group of email recipients | name, recipients |
| `Recipient` | One person on a list | contact (or extra email), isCc |
| `Report` | A rehearsal or performance report (Decision 41) | kindRaw → `ReportKind`, number, date, venue, schedule, rehearsal times, performance personnel/house count/timing/run segments, next date, notes |
| `Report` timer fields | The running break timer (Decision 77), saved on the rehearsal report | timerPhaseRaw → `TimerPhase` ("" = not running), timerRehearsalStart, timerWorkStart, timerBreakStart, timerExtended |
| `DepartmentNote` | One report section's typed notes | sectionKey (from `ReportTemplate`), text |
| `ShowCharacter` | A role in the play (Decision 49) | name, actor (cast `Contact`, optional), colorRaw → `BlockingColor` |
| `BlockingDot` | A stage-position dot on a script page (F-003) | location (`ScriptLocation`; its lineText is the tied line), noteY (height of the margin note, nil = level with the dot, Decision 85), stageAreaRaw → `StageArea` ("" = none), character (`.nullify`, Decision 60), enters/entersFrom, exits/exitsTo, crosses/crossesTo, postureRaw → `Posture` (Decision 71), note (handwritten or typed text), inkData (original Pencil ink, external storage; Decision 81) |
| `LineNote` | A line note (F-014, Decision 62) | location, typeRaw → `LineNoteType` (D, A, P, S, R, Rv, L), details, correctLine, highlight (`[HighlightBox]`, 0–1 boxes, Decision 94), date, actorReviewed, sentAt, character, scene (both `.nullify`) |

`Show.unsentLineNoteBatches` groups unsent notes by actor (`LineNoteBatch`); `ReportsEngine/LineNoteEmail.swift` turns a batch into the email (HTML table), and `LineNotePDF.swift` draws the attached PDF as a ruled landscape table with the header repeated per page (Decision 67). `AppUI/ReportSending.swift` holds the shared Mail code: `MailComposer` (iPad) and `MacMail` (Mac, Decision 46).
| `DailyCall` | One day's call (Decision 38) | date, location, notes, blocks |
| `CallBlock` | A rehearsal block, costume fitting, or crew call | kindRaw → `CallBlockKind`, time, scene, pages, activity, sequence, entries |
| `CallEntry` | One person called in a block | character or crew contact, isOptional (printed in parentheses) |
| `TitledName`, `ScheduleItem`, `RunSegment` (structs) | Rows stored inside `Show` and `Report` | title/name, time/text, label/duration |

`Contact.honorificRaw` (Mr./Ms./Mx.) gives the Daily Call name "Ms. Hulse" (Decision 48). A Daily Call is laid out as a `ReportDocument` too (`ReportsEngine/DailyCallDocument.swift`) and sent as email text without a PDF (Decision 50).

`Show` also holds the report header and footer: venue address, creative-team credits, logo, the closing contact, and the default acts/intermissions.

- Every relationship from `Show` uses **cascade** delete, so deleting a show removes all of its data (F-013).
- Props, presets, and the run sheet are linked by relationships, not copied text, so a rename shows everywhere. The preset list isn't stored: it's props grouped by preset scene. A prop's run-sheet position is the entries linked to it. Deleting a scene or prop only unlinks it (`.nullify`). See `ShowStore/Paperwork.swift`.
- `Show.scripts` is to-many so script revisions can be kept later. Today, importing a new script replaces the old one, and `currentScript` returns the newest.
- Model fields not listed above from brief §9 will be added in the milestone that needs them. Adding fields is always safe under CloudKit's rules.

### CloudKit compatibility rules (must hold from day one)

SwiftData + CloudKit requires these, and the CloudKit schema can only grow once it's promoted:

- Every stored property has a default value or is optional.
- Every relationship is optional, including to-many (`[Cue]? = []`).
- No `@Attribute(.unique)` and no `.deny` delete rules.
- **Never rename or change the type of a stored property.** Add a new one instead.
- Enums are stored as raw strings (`Cue.typeRaw`), so a value added later reads as `.other` on older app versions instead of failing to load.

## Script pages and locations

- **The PDF is never modified.** Cues and scenes are separate records, drawn as an overlay on top of the page image (`ScriptPageView`).
- **Locations are normalized** (0–1, origin at the top-left of the page as displayed). That keeps them correct at any zoom or screen size, on iPad and Mac alike. `PageGeometry.pagePoint` converts to PDF page space and handles rotations of 0/90/180/270°.
- **Line text:** when a location is saved, the closest line of PDF text within ±12 pt is stored in `lineText`. Image-only (scanned) pages store `nil` until OCR (v2) can fill it in.
- **Page numbers:** `PageNumbering` computes script page = PDF page − offset. Pages before script page 1 show as "PDF p. N".
- **Rendering:** the current page is rendered to an image about 2048 px wide. A thumbnail cache and prefetching are planned if large scanned scripts turn out slow (risk R5).

## Markers on the page (Decision 70)

`ScriptPageView.markerLayer` draws every cue standby/GO, French scene start, and act/scene start as a **point** (small dot at the exact location) and a **label**. Each marker has an optional `LabelOffset`:

- `nil`: the label sits next to the point; dragging the label moves the point (the location and its `lineText` are re-read).
- set: a callout line runs from the label to the point. Dragging the point moves only the point (the offset is adjusted so the label stays still); dragging the label moves only the label.

Every drag is measured in the page's named coordinate space (`MarkerGeometry.space`), not the dragged view's own, because the label moves during the drag (Decision 79). **Remove Callout Line** sets the offset back to `nil`. The calling view draws only cue markers (Decision 83) and passes no edit handler, so they can't be moved there. `Show.scene(at:)` returns the last act/scene whose `start` is at or before a location; line notes use it to fill in their scene, and the reader header shows it.

Keyboard shortcuts L and B (Decision 73) are hidden buttons in `ScriptReaderView`. A `PointerTracker` (a plain class, deliberately not observed so hovering doesn't redraw the page) remembers where the pointer is over the page, so the note or dot can be created at the pointer.

On iPad, `AppUI/PageTouches.swift` adds two UIKit gesture recognizers (via `UIGestureRecognizerRepresentable`): `TouchSpot` notes where a long press rests without claiming the touch (a SwiftUI `SpatialEventGesture` there blocked scrolling and pinch-zoom), `PagePinch` zooms with two fingers (a SwiftUI `MagnifyGesture` on the scroll view never fired on iPad; the Mac keeps it for the trackpad), and `PageSwipe` turns pages with a one-finger swipe, sharing touches with the scroll view but not with SwiftUI drags (Decision 80).

## Handwriting (F-002, Decisions 81–82)

`AppUI/HandwritingCanvas.swift` (iPad only) holds the Write-mode layer.

- **The layer:** a clear `PKCanvasView` with `drawingPolicy = .pencilOnly`, drawn on top of the page by `ScriptPageView` when `onHandwriting` is set. Fingers still reach the page's scroll view, because gesture recognizers on ancestor views see every touch. While the layer is up, `InkCanvasView` restricts the scroll view's pan to finger touches and turns off its touch delay, so the Pencil draws instead of scrolling. Both settings are restored when the layer goes away.
- **When a note is made:** each stroke's end starts a 1.5 s wait. A new stroke cancels the wait. When the wait runs out, the ink is handed over and the layer is cleared. The layer is rebuilt per page (`.id(pageIndex)`), and taking it down hands over any unfinished ink. The handler captures its page index when it's created, so ink always lands on the page it was written on.
- **Ink format:** ink is scaled to page points before it's handed over, because `PKStrokeRecognizer` expects writing sized as on printed paper.
- **Making the dot:** `ScriptReaderView.addHandwriting` creates the `BlockingDot` immediately, where the first stroke started (Decision 91), and stores the ink in `inkData` (`PKDrawing` data, external storage). It then reads the text in a background task (`Handwriting.read`) and applies `Show.characterAndNote(from:)`. There is no confirmation step (Decision 81). The editor shows the stored ink beside the editable note.

## Line Notes mode (Decisions 92–95)

- **Input:** `ScriptPageView.onHighlight` hands over strokes in points on the displayed page. On iPad they come from `HandwritingCanvas` with its highlighter pen; because that layer covers the page, it also catches finger taps. On Mac they come from a drag. A tap is a stroke of one point.
- **From strokes to words:** `ScriptPassage` reads the page's printed lines (`PageGeometry.lines`), asks `HighlightRegion` which lines and how much of each were covered, and gets those words from PDFKit, grown to whole words. If PDFKit's character positions don't match the page's text, it uses PDFKit's own selection as is.
- **The character:** `ScriptSpeaker` looks for a name at the start of the line, then upward. A name that isn't in the show's Characters stops the search, so a note is never credited to the wrong actor.
- `ScriptHighlight.swift` holds the rules as plain text and geometry (no PDFKit), so they can be tested on any machine.
- Scanned and rotated pages count as having no text: the highlight is still saved, but the words are typed by hand.

## Calling view

Opens full screen on iPad (a large sheet on Mac). Dark mode is forced, page colors are inverted so there's no white page, and markers use larger type. Every control is in one bottom row of buttons at least 64 pt tall. There are no swipe or pinch gestures. Exiting asks for confirmation. The iPad screen stays awake while the view is open.

## Rehearsal break timer (F-016, Decisions 74–77)

`ShowStore/BreakTimer.swift` holds the rules and state changes, kept free of UI so they're unit-tested: `BreakPlan` (50/5 or 70/10, warning 5 minutes before; Decision 78), `Report.startRehearsal / toggleExtended / takeBreak / endBreak / endRehearsal`, `timerReading(at:)` (what the clock shows), and `timerAlerts(at:)` (the notifications to schedule). Breaks are appended as text lines to the report's `lateness` section, so they print and edit like typed notes.

`AppUI/BreakAlerts.swift` replaces the pending local notifications after every action; `AlertPresenter` makes them show with sound while the app is open. `AppUI/RehearsalTimerView.swift` redraws once a second from the saved state, so nothing is lost if the view closes or the app quits.

`AppUI/BreakTimerBar.swift` is the minimized timer (Decisions 89–90). `RootView` puts it below the whole binder, which includes the script reader in Write mode. Its height is fixed, so the page doesn't shift under the Pencil when the bar changes color. A sheet covers that bar (and the keyboard can hide it), so every editor sheet adds its own with `.breakTimerBar()`; **new sheets should too**. The bar finds the running timer itself with a `Show` query, so nothing needs to be passed in, and it takes no space when no timer is running. System screens such as the Mail composer and file pickers can't show it.

When iCloud sync arrives, the timer state will sync too, but each device schedules its own alerts only when the timer is used on it.

## Trash

`Trash.move` sets `deletedAt`. At every launch, `Trash.purgeExpired` permanently deletes shows trashed 90 or more days ago. `Trash.empty` does the same immediately, after a confirmation.

## Security notes

- The data store uses the system's standard file protection, which is encrypted at rest (owner decision, Q14).
- The app is sandboxed with read-only access to files the user chooses. Imports read the chosen file once and keep a copy; the original is never written to.
- Medical notes are a separate `MedicalNote` record, hidden behind "Show Medical Info" in the contact editor, and never included in reports, emails, or (M4) shared binders (Decisions 12, 28).

# Decision Log

Newest first. "Owner" means AnneMarie Giannandrea.

## 2026-12-15 — App icon (made in a separate session; renumbered from 54–55 on merge)

| # | Decision | By |
|---|---|---|
| 68 | App icon: a ring-bound script page with a red "Q" cue marker on a navy background (concept A of three) | Owner |
| 69 | The icon is one Icon Composer file (`AppIcon.icon`) shared by Mac and iPad, made of flat SVG layers so the system adds the glass, shadow, dark, and tinted looks | Claude |

## 2026-12-15 — M2 review, M3 planning

| # | Decision | By |
|---|---|---|
| 54 | M2 approved; start M3 (Annotation and sync) | Owner |
| 55 | M3 build order: blocking dots, then line notes, then Apple Pencil handwriting. CloudKit sync comes last because it needs the paid developer account (expected about a week from now). | Owner |
| 56 | Each blocking dot stores one of 9 stage areas (DSL, DC, DSR, CSL, CS, CSR, USL, UC, USR), shown next to the dot | Owner |
| 57 | Line notes will follow the owner's own line-notes layout (sample to be provided before that step) | Owner |
| 58 | Until the developer account is active, testing on the owner's iPad uses a free Apple ID ("Personal Team"). Apps installed that way stop opening after 7 days and must be reinstalled from Xcode. | Claude |
| 59 | Each character has a blocking color from a fixed palette of 8 (red, orange, green, teal, blue, indigo, purple, pink). New characters get the least-used color; it can be changed in Characters. Colors repeat past 8 characters, so each dot also shows the character's name and stage area. | Claude |
| 60 | Deleting a character keeps its blocking dots, shown gray as "No character", so blocking is never lost by accident | Claude |
| 61 | A dot is tied to the script line beside it. Dragging a dot re-reads that line. Dots are hidden in the calling view so it shows only cues. | Claude |
| 62 | Line notes follow the owner's sample ("Line Notes (Pascale's Pretty Version)", The Cherry Orchard): fields are Character, Date, Act.Scene, Page, Type, Description, Correct Line. Types use the sample's 7-code key: D Dropped, A Added, P Paraphrasing, S Skipped, R Replaced, Rv Review, L Called Line. This replaces F-014's three types (dropped, added, changed). | Owner (sample) |
| 63 | The sheet's two checkbox columns (Master "Reviewed?" and the actor tab's) are one setting per note: **the actor has reviewed it**. Actors don't use the app, so the SM ticks it when the actor confirms. | Owner |
| 64 | Line notes are emailed semi-automatically after rehearsal: one email per actor (an actor with two roles gets one), containing only notes since their last email, in script order. Each email is reviewed and sent by hand in Mail. On iPad a note counts as sent when Mail reports it sent; on Mac the app asks "Did you send the emails?" because it can't tell. | Owner (Claude: details) |
| 65 | Line-note emails are email text only (title, the 7-code key, then a table like the actor tab), with no PDF, like Daily Calls (Decision 50). F-014's "exportable as a PDF" can be added if wanted. | Claude |
| 66 | Taking notes: **+ ▸ Line Notes** stays on until Done; each tap on the script opens a quick form where the character and act/scene carry over from the last note, the correct line starts as the tapped script line, and tapping a type saves. Line notes aren't drawn on the script page (a run can produce 300); they're reviewed in the Line Notes list. | Claude |
| 67 | **Replaces Decision 65:** each line-notes email also has a PDF attached: logo, show name, "Firs's Line Notes", the key, then a ruled table like the actor tab, on US Letter landscape with the header row repeated on each page. File name: "The Miser - Firs's Line Notes - 3.3.27.pdf". The email text keeps the same table. Owner confirmed Decisions 63, 64, and 66. | Owner (Claude: layout) |

## 2026-12-03 — Daily Call (M2 step 5)

| # | Decision | By |
|---|---|---|
| 48 | Cast contacts get a **Called as** choice (Mr., Ms., Mx., or name only); the Daily Call shows "Irina (Ms. Hulse)" using it with the last name | Owner |
| 49 | Each show gets a **Characters** list (character name + the cast contact playing them, if any). Daily Calls pick from it; uncast characters print with no actor. Built now; M3 blocking will use the same list. | Owner |
| 50 | Daily Calls are sent as email body text only (no PDF), to a distribution list's To and Cc | Owner |
| 51 | The scene in a Daily Call block is picked from the Scenes list | Owner |
| 52 | Besides rehearsal blocks, a Daily Call can have costume fittings, crew calls, and notes (mostly used in tech week) | Owner |
| 53 | Subject: "[Show Name] - Daily Call [date called]", e.g. "Three Sisters - Daily Call April 9" | Owner |

## 2026-12-02 — M2 planning

| # | Decision | By |
|---|---|---|
| 25 | Scenes for props, presets, and run sheets are a separate act/scene list (e.g. "1.1", "2.3"), not the French scenes | Owner |
| 26 | The preset list is built automatically from each prop's preset scene, grouped by scene, with notes per scene. The run sheet is a list of entries (scene, page, action, responsible, linked props); a prop's run-sheet position is the entries it is linked to. | Owner accepted Claude's proposal |
| 27 | Contacts cover everyone (cast, crew, design, production), each with a category; only cast have a role/character | Owner |
| 28 | Medical notes are a separate record, hidden behind a "Show medical info" button, never included in reports or exports, and never shared with ASMs | Owner accepted Claude's proposal |
| 29 | Distribution lists are in M2 (named groups of contacts plus extra addresses). Sending opens a Mail draft with recipients, subject, the PDF attached, **and the report text in the email body**, since many people don't open attachments. Requiring the Mail app is fine. | Owner |
| 30 | Breaks are a typed field in M2; the timer and automatic break log stay in M4 | Owner |
| 31 | Report layouts follow the owner's own reports (Cherry Orchard RR 20 and Performance Report 2). These override the brief's section list (§8). | Owner |
| 32 | Performance reports record intermission, and total runtime is calculated | Owner |
| 33 | Total runtime = Show Down − Show Start (includes gaps between acts) | Owner |
| 34 | Each show defines its own list of acts and intermissions; lengths are typed as minutes:seconds | Owner |
| 35 | Each show can have an optional logo printed on all its reports | Owner |
| 36 | Distribution lists record which people are To and which are Cc | Owner |
| 37 | Daily Call: parentheses around a character mean "may be needed, not required"; a character with no actor means the role isn't cast yet | Owner |
| 38 | **Scope change:** the Daily Call joins M2 as its last step, using the owner's Three Sisters Daily Call as the template. (Not in the brief, which lists a "scheduling platform" as out of scope; a one-day call sheet is much smaller than that.) | Owner |
| 39 | Non-cast contacts also get a role, labelled **Position** (e.g. "Sound Operator", "Director"), because reports list show personnel and the creative team by position. Cast keep **Character**. Refines Decision 27. | Claude; owner confirmed 2026-12-02 |
| 40 | A distribution list links to contacts rather than copying addresses, so an email change reaches every list. An address on both To and Cc is sent only on To. Deleting a contact removes them from every list. | Claude |
| 41 | Rehearsal and performance reports are one `Report` model with a kind, so each department note links to a single report. This replaces Decision 16's "two optional report relationships" on `DepartmentNote`. | Claude |
| 42 | Report times are typed as text ("3:04 pm", "~5:15 pm"), as in the owner's reports. The app reads them for the runtime; seconds are optional ("3:04:10 pm"). | Claude |
| 43 | In each report section, every line typed becomes a numbered item. Empty sections print the template's "Nothing today" text. | Claude |
| 44 | A new report continues the numbering and copies the venue (and, for performances, Show Personnel) from the previous report of its kind. Notes, schedule, and timing always start empty. | Claude |
| 45 | Show logos are limited to 2 MB to keep report emails small | Claude |
| 46 | **Mac email:** macOS gives apps no way to set Cc on a new Mail message, so the Mac writes the email as a draft `.eml` file (marked unsent) and opens it in Mail, which shows it as a new message with To, Cc, subject, body, and PDF filled in. This is long-standing Mail behavior but not an Apple-documented feature; if it ever stops working, Share PDF still works. iPad uses Apple's Mail compose screen, which supports all of this directly. | Claude |
| 47 | The report Preview shows the actual PDF that gets attached. The email body has the same text as HTML but no logo (the logo is in the PDF). | Claude |

## 2026-12-02 — M1 review requests

| # | Decision | By |
|---|---|---|
| 22 | Cues get a free-text note (e.g. "Preshow", internal cue). It shows in the cue editor, the cue list, and next to the markers in the script reader. It is hidden in the calling view. | Owner |
| 23 | Right-clicking the script (long press on iPad) opens **Add Cue Here** / **Add French Scene Here**. For a cue, that spot is the standby and the next click is the GO; for a French scene, that spot is the start. | Owner |
| 24 | M1 approved; start M2 (Core paperwork) | Owner |

## 2026-12-01 — M1 kickoff

| # | Decision | By |
|---|---|---|
| 1 | Minimum OS is iOS/macOS 27.x (overrides the brief's iOS 17 / macOS 14) | Owner |
| 2 | iPad and Mac only. Keep code device-neutral for a possible reduced iPhone version. No Vision Pro. | Owner |
| 3 | App name: "Show Management Binder" (code name `ShowBinder`) | Owner |
| 4 | M1–M2 are local-only; the data model is CloudKit-ready; buy the developer account before M3 | Owner |
| 5 | Docs live in `README.md` and `Docs/`; the design brief stays in Obsidian | Owner |
| 6 | Build M1 only, then stop for review | Owner |
| 7 | A cue has a number, type, standby location, and GO location. The calling view shows the script page with cues on it; the cue list is a separate view. | Owner |
| 8 | Script page numbers come from a user-entered offset (0 if none) | Owner |
| 9 | French scenes are marked where they start and run until the next one; a page can hold several | Owner |
| 10 | A "line" is text spoken by an actor. Text PDFs anchor to the exact line; image PDFs anchor to a page position until OCR. | Owner |
| 11 | Scenes will be one shared list that props, presets, and run sheets reference (M2) | Owner |
| 12 | Medical notes are PSM-only | Owner |
| 13 | Standard device encryption is enough for now | Owner |
| 14 | Trash keeps shows 90 days, then deletes them permanently; an early "Empty Trash" requires confirmation | Owner |
| 15 | One database for all shows; isolation comes from ownership plus cascade delete | Owner |
| 16 | Native SwiftUI on Mac; `Character` renamed `ShowCharacter`; `DepartmentNote` gets two optional report relationships; PDFs stored in the database, never modified; Swift Testing; no third-party code | Owner accepted Claude's proposal |
| 17 | Swift 6 language mode (stricter concurrency checks) | Claude |
| 18 | Cue types: LX, SQ, FLY, DECK, PROJ, SPOT, OTHER, stored as raw strings | Claude; owner confirmed 2026-12-01 |
| 19 | Line lookup searches the full page width within ±12 pt instead of using `selectionForLine(at:)`, which snapped to lines 100+ pt away on the Miser script | Claude (found in testing) |
| 20 | Only password-protected PDFs that can't be opened (`isLocked`) are rejected. PDFs with only an owner password (printing or copying restricted) open normally, because the app never modifies the PDF. | Claude; owner confirmed 2026-12-01 |
| 21 | Replacing a script deletes the old PDF. Cues and scenes keep their saved positions, which may need adjusting if pagination changed. | Claude; owner confirmed 2026-12-01 |

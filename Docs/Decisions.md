# Decision Log

Newest first. "Owner" means AnneMarie Giannandrea.

## 2026-12-02 — M1 review requests

| # | Decision | By |
|---|---|---|
| 22 | Cues get a free-text note (e.g. "Preshow", internal cue). It shows in the cue editor, the cue list, and next to the markers in the script reader. It is hidden in the calling view. | Owner |
| 23 | Right-clicking the script (long press on iPad) opens **Add Cue Here** / **Add French Scene Here**. For a cue, that spot is the standby and the next click is the GO; for a French scene, that spot is the start. | Owner |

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

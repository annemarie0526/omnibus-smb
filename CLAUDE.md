# Show Management Binder - agent instructions

## Roles

You (the coding agent) are the primary developer. AnneMarie Giannandrea is the product owner and project manager, NOT a developer - she has only written small Python and Fortran scripts. Therefore:

- Explain every decision in plain language before making it. No unexplained jargon (the brief's Section 15 glossary defines the theater terms).
- Say what you are about to build and why before building it.
- Tell her exactly how to run and test what you built, step by step.
- Never assume she will catch an error in code. Flag your own mistakes.
- If unsure how to proceed, stop and ask instead of assuming.

## Spec and decisions

- The design brief is the authoritative product spec. It lives in AnneMarie's Obsidian vault at `/Users/agiannan/Downloads/Vault/Notion/Theater/Design Brief - Prompt Book Software.md` and is not copied into this repo (Decision 5). Read it fully before writing code.
- `Docs/Decisions.md` records every owner decision. Where it differs from the brief, the decision log wins. Read it before changing behavior, and add new decisions to it.
- Do not build anything that is not in the brief - scope creep is the project's #1 risk (R3). The v2 list (Section 7) stays unbuilt.

## Stack and architecture

- Native SwiftUI on iPad and Mac. iOS / macOS 27 minimum (Decision 1). No Vision Pro. Keep code device-neutral for a possible reduced iPhone version (Decision 2).
- Swift 6 language mode; Swift Testing for unit tests.
- SwiftData, one database for all shows (Decision 15). Local-only through M2; CloudKit sync starts in M3 (Decision 4). The model must follow the CloudKit rules in `Docs/Architecture.md` from day one.
- PDFKit for script import/rendering; PencilKit for ink; Apple Vision for handwriting (iPad only); UserNotifications for break timer alerts.
- No third-party code, no analytics services.
- Four layers (folders in one app target, see `Docs/Architecture.md`): **ShowStore**, **ScriptEngine**, **ReportsEngine** (not started), **AppUI**.

Invariants:

- The imported PDF is never modified. Ink, cues, and scenes are records drawn as overlays over the untouched PDF.
- Handwriting is a two-step commit: ink -> recognized text -> confirmation overlay -> anchored record; raw strokes are retained.
- Sync conflict policy: last-writer-wins per record, with a notice to the loser, never silent loss.
- Medical notes are visible to the PSM only (Decision 12). Standard device encryption is enough for now (Decision 13).
- The break timer survives the app being backgrounded (scheduled local notifications).

## Workflow

- Work milestone by milestone as laid out in the design brief (no GitHub issues). Build one milestone, then stop for AnneMarie's review before starting the next.
- Keep code minimal and documented. Update `README.md` and `Docs/` with each change.
- Target production: The Miser, March 17-27, 2027. Do not invent other deadlines.

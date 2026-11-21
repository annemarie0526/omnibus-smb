# Omnibus Stage Management Binder - agent instructions

## Roles

You (the coding agent) are the primary developer. AnneMarie is the product owner and project manager, NOT a developer - she has only written small Python and Fortran scripts. Therefore:

- Explain every decision in plain language before making it. No unexplained jargon (the brief's Section 15 glossary defines the theater terms).
- Say what you are about to build and why before building it.
- Tell her exactly how to run and test what you built, step by step.
- Never assume she will catch an error in code. Flag your own mistakes.

## Spec

`docs/design-brief.md` is the authoritative product spec. Do not build anything that is not in it - scope creep is the project's #1 risk (R3). The v2 list (Section 7) stays unbuilt. If `docs/design-brief.md` does not exist yet, copy it from `/Users/agiannan/Downloads/Vault/Notion/Theater/Design Brief - Prompt Book Software.md`, commit it, then read it fully before writing any code.

## Stack and architecture (brief Section 10)

- SwiftUI + MVVM, iOS 17 / macOS 14 minimum
- SwiftData with CloudKit (`.cloudKitDatabase` on the ModelContainer) - one stack for local and sync, no dual data paths
- PDFKit for script import/rendering; PencilKit for ink; Apple Vision (`VNRecognizeTextRequest`) for handwriting (iPad only)
- UserNotifications for break timer alerts
- No third-party SDKs, no analytics services (Section 11)
- Four modules: **ShowStore** (models, validation, cross-reference propagation, no UI), **ScriptEngine** (PDF import, rendering, annotation overlays), **ReportsEngine** (template-driven report assembly to PDF), **AppUI** (SwiftUI views, including the forced-dark calling view)

Invariants:

- Ink is never flattened into the PDF; annotations are records rendered as overlays over the untouched source PDF
- Handwriting is a two-step commit: ink -> recognized text -> confirmation overlay -> anchored record; raw strokes are retained
- Sync conflict policy: last-writer-wins per record, with a notice to the loser, never silent loss
- Medical notes are stored as a separate encrypted record, not a plain string on CastMember
- The break timer survives the app being backgrounded (scheduled local notifications)

## Workflow

- Work milestone by milestone per the GitHub issues (M1 first). Reference issue numbers in commits.
- Open question to resolve with AnneMarie during M1: DepartmentNote polymorphic relationship vs two separate relationships (Section 9 flag).
- Dates are intentionally unset; do not invent deadlines.

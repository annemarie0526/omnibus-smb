# Omnibus Stage Management Binder

A native iPad and Mac app that replaces the physical prompt book: script, blocking, cue calls, tracking paperwork, and contacts in one offline-first binder a stage manager can actually call a show from.

## Status

- Design brief: **complete** (15 sections) - authoritative copy lives in the owner's Obsidian vault and in `docs/design-brief.md` once committed
- Code: not started. Next step is the project scaffold (M1).
- Target production: The Miser, March 17-27, 2027

## How this is built

- Primary developer: an AI coding agent (Claude Code) working from the design brief
- Product owner / project manager: AnneMarie Giannandrea (not a developer - decisions get explained in plain language)
- Work is tracked as GitHub issues, milestone by milestone (M1-M4)

## Stack

SwiftUI + MVVM, iOS 17 / macOS 14 minimum, SwiftData + CloudKit, PDFKit, PencilKit, no third-party SDKs.

See `docs/design-brief.md` for the full spec, and CLAUDE.md for the agent's working instructions.

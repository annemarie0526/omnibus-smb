# Show Management Binder

A native iPad and Mac prompt book for stage managers: script, cues, and show paperwork in one offline-first binder. The product spec is the design brief, *Design Brief – Prompt Book Software* (kept in Obsidian).

- **Platforms:** iPad and Mac (native SwiftUI). iOS / macOS 27.2 minimum. iPhone may come later as a reduced version; Vision Pro isn't planned.
- **Storage:** SwiftData, local only for now. CloudKit sync arrives in M3.
- **Dependencies:** none outside Apple's SDK.

## Status: M1 Foundation (in review)

| Feature | State |
|---|---|
| Create shows, move to Trash, restore, empty Trash, auto-delete after 90 days | Done |
| PDF script import, with a specific error for password-protected files | Done |
| Script page numbers via a user-entered page offset | Done |
| Script viewer: page navigation, pinch to zoom, French scene overlay | Done |
| Cues (number, type, note, standby point, GO point) placed by tapping the script, from the + menu or a right-click / long press | Done |
| Cue list and French scene list, as separate views | Done |
| Calling view: forced dark, inverted page, large bottom buttons, screen stays awake | Done |

## Using it

1. Click **+** in the sidebar to create a show, then name it under **Show Info**.
2. Import the script PDF. In **Show Info**, set the page offset (for example, offset 2 means PDF page 3 is script page 1).
3. In **Script**, use **+ ▸ Cue**: tap the standby point, then the GO point, then enter the number, type, and an optional note. Use **+ ▸ French Scene Start** to mark where each French scene begins. Shortcut: right-click the page (long press on iPad) and choose **Add Cue Here** (that spot is the standby; then tap the GO) or **Add French Scene Here**.
4. Press **Call Show** (▶) to open the calling view.

## Project layout

```
Stage Management Binder/
  ShowStore/     SwiftData models, trash rules. No UI.
  ScriptEngine/  PDF import/validation, page numbering, page geometry, rendering. No UI.
  AppUI/         SwiftUI views.
ShowBinderTests/ Swift Testing unit tests.
Docs/            Architecture and decision log.
```

See [Docs/Architecture.md](Docs/Architecture.md) and [Docs/Decisions.md](Docs/Decisions.md).

## Testing

Run the **ShowBinderTests** scheme (⌘U). The tests cover script import, including password-protected PDFs, page numbering, page rotation geometry, line detection, trash retention and cascade deletes, script replacement, French scene resolution, cue ordering, and persistence round trips.

Apple Pencil, the calling view in the dark, and full-show battery use need testing on a real device (brief §13).

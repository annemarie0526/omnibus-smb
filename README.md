# Show Management Binder

A native iPad and Mac prompt book for stage managers: script, cues, and show paperwork in one offline-first binder. The product spec is the design brief, *Design Brief – Prompt Book Software* (kept in Obsidian).

- **Platforms:** iPad and Mac (native SwiftUI). iOS / macOS 27.2 minimum. iPhone may come later as a reduced version; Vision Pro isn't planned.
- **Storage:** SwiftData, local only for now. CloudKit sync arrives in M3.
- **Dependencies:** none outside Apple's SDK.

## Status: M1 Foundation (approved 2026-12-02); M2 Core paperwork built (all 5 steps), awaiting review

| Feature | State |
|---|---|
| Create shows, move to Trash, restore, empty Trash, auto-delete after 90 days | Done |
| PDF script import, with a specific error for password-protected files | Done |
| Script page numbers via a user-entered page offset | Done |
| Script viewer: page navigation, pinch to zoom, French scene overlay | Done |
| Cues (number, type, note, standby point, GO point) placed by tapping the script, from the + menu or a right-click / long press | Done |
| Cue list and French scene list, as separate views | Done |
| Calling view: forced dark, inverted page, large bottom buttons, screen stays awake | Done |
| M2 step 1: act/scene list, props, preset list (built from props), run sheet linked to props | Built, awaiting review |
| M2 step 2: contacts (cast, crew, design, production; medical notes hidden, PSM only) and distribution lists (To/Cc, extra addresses) | Built, awaiting review |
| M2 step 3: rehearsal and performance reports laid out like the owner's own, with in-app preview, calculated runtime, and report details in Show Info (creative team, logo, closing contact, acts) | Built, awaiting review |
| M2 step 4: report PDF (preview shows the real PDF), Send menu that opens a Mail draft per distribution list (To, Cc, subject, report text in the body, PDF attached), Share PDF | Built, awaiting review |
| M2 step 5: Characters list (with who plays each), "Called as" (Mr./Ms./Mx.) for cast, Daily Calls with rehearsal blocks, costume fittings, crew calls, and notes, sent as email text | Built, awaiting review |

## Using it

1. Click **+** in the sidebar to create a show, then name it under **Show Info**.
2. Import the script PDF. In **Show Info**, set the page offset (for example, offset 2 means PDF page 3 is script page 1).
3. In **Script**, use **+ ▸ Cue**: tap the standby point, then the GO point, then enter the number, type, and an optional note. Use **+ ▸ French Scene Start** to mark where each French scene begins. Shortcut: right-click the page (long press on iPad) and choose **Add Cue Here** (that spot is the standby; then tap the GO) or **Add French Scene Here**.
4. Press **Call Show** (▶) to open the calling view.
5. Use the section menu at the top of the window to open **Scenes**, **Props**, **Preset List**, or **Run Sheet**. Add the play's scenes first (1.1, 1.2…), then props (choose each one's preset scene), then run-sheet entries (tick the props each one uses). The preset list fills itself in from the props.
6. In **Contacts**, use **+** and pick a category to add a person. In **Distribution Lists**, create a list, then use **Add to To** / **Add to Cc** to add a whole category or one person, or type another address.
7. In **Show Info**, fill in the venue address, **Creative Team**, the contact who closes each report, an optional logo, and the show's acts and intermissions. Then open **Rehearsal Reports** or **Performance Reports** and press **+**. Type each section's notes one item per line, and switch to **Preview** to see the finished report.
8. To send a report, open it and choose **Send ▸ Email to <list>…**. Mail opens a new message with the list's To and Cc addresses, the subject, the report text, and the PDF attached; review it and press Send. **Send ▸ Share PDF…** shares the PDF any other way (AirDrop, Files, Messages). The Mail app needs an email account set up.
9. For Daily Calls: set **Called as** (Ms., Mr., Mx.) on cast contacts, then add the play's roles in **Characters** and pick who plays each. In **Daily Calls**, press **+** (the date starts as tomorrow), then **Add** rehearsal blocks, costume fittings, or crew calls. In each block, set each person to **Called** or **May be needed** (printed in parentheses). **Send ▸ Email to <list>…** puts the call in the email body.

## Project layout

```
Stage Management Binder/
  ShowStore/     SwiftData models, trash rules. No UI.
  ScriptEngine/  PDF import/validation, page numbering, page geometry, rendering. No UI.
  ReportsEngine/ Report templates, time math, and report layout. No UI.
  AppUI/         SwiftUI views.
  AppIcon.icon/  App icon for Mac and iPad (Icon Composer file; open it in Icon Composer to edit).
ShowBinderTests/ Swift Testing unit tests.
Docs/            Architecture and decision log.
```

See [Docs/Architecture.md](Docs/Architecture.md) and [Docs/Decisions.md](Docs/Decisions.md).

## Testing

Run the **ShowBinderTests** scheme (⌘U). The tests cover script import, including password-protected PDFs, page numbering, page rotation geometry, line detection, trash retention and cascade deletes, script replacement, French scene resolution, cue ordering, persistence round trips, prop/preset/run-sheet cross-references (renames, unlinking on delete, ordering), and contacts and distribution lists (To/Cc addresses, email changes, removal on delete, medical-note storage), and reports (time reading, runtime, numbering, copy-forward, section order, and that medical notes never appear), and sending (the PDF contains the whole report, the email body escapes typed text, and the Mac Mail draft carries To, Cc, subject, body, and PDF intact), and Daily Calls (layout matching the owner's sample, called names, optional parentheses, uncast roles, subject line, no attachment).

Sending an email for real can't be automated; try it by hand on a Mac and an iPad with Mail set up.

Apple Pencil, the calling view in the dark, and full-show battery use need testing on a real device (brief §13).

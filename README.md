# Show Management Binder

A native iPad and Mac prompt book for stage managers: script, cues, and show paperwork in one offline-first binder. The product spec is the design brief, *Design Brief – Prompt Book Software* (kept in Obsidian).

- **Platforms:** iPad and Mac (native SwiftUI). iOS / macOS 27.2 minimum. iPhone may come later as a reduced version; Vision Pro isn't planned.
- **Storage:** SwiftData, local only for now. CloudKit sync arrives in M3.
- **Dependencies:** none outside Apple's SDK.

## Status: M1 approved 2026-12-02; M2 approved 2026-12-15; M3 Annotation and sync in progress (steps 1–3 (blocking dots, line notes, Pencil handwriting), change requests, and the break timer built, awaiting review)

| Feature | State |
|---|---|
| Create shows, move to Trash, restore, empty Trash, auto-delete after 90 days | Done |
| PDF script import, with a specific error for password-protected files | Done |
| Script page numbers via a user-entered page offset | Done |
| Script viewer: page navigation, pinch to zoom, French scene overlay | Done |
| Cues (number, type, note, standby point, GO point) placed by tapping the script, from the + menu or a right-click / long press | Done |
| Cue list and French scene list, as separate views | Done |
| Calling view: forced dark, inverted page, large bottom buttons, screen stays awake | Done |
| Calling view shows only cues: French scene and act/scene tags hidden | Written, not yet built or tested in Xcode |
| M2 step 1: act/scene list, props, preset list (built from props), run sheet linked to props | Done |
| M2 step 2: contacts (cast, crew, design, production; medical notes hidden, PSM only) and distribution lists (To/Cc, extra addresses) | Done |
| M2 step 3: rehearsal and performance reports laid out like the owner's own, with in-app preview, calculated runtime, and report details in Show Info (creative team, logo, closing contact, acts) | Done |
| M2 step 4: report PDF (preview shows the real PDF), Send menu that opens a Mail draft per distribution list (To, Cc, subject, report text in the body, PDF attached), Share PDF | Done |
| M2 step 5: Characters list (with who plays each), "Called as" (Mr./Ms./Mx.) for cast, Daily Calls with rehearsal blocks, costume fittings, crew calls, and notes, sent as email text | Done |
| M3 step 1: blocking dots (character color, one of 9 stage areas, tied to a script line, drag to move) and a Blocking list | Built, awaiting review |
| M3 step 2: line notes in the owner's format (7-code key), quick entry from the script, per-character list with "actor reviewed" ticks, daily email of new notes to each actor (table in the email plus an attached PDF) | Built, awaiting review |
| Line Notes mode: highlight a line or part of it with the Pencil (drag on Mac); the character and correct line fill in from the script, then choose the issue and write what was said or done | Written away from the Mac: not yet compiled or run |
| Blocking notes locked to the left margin, each with a movable dot and a callout line | Written away from the Mac: not yet compiled or run |
| M3 change requests: movable cue / French scene / act-scene markers with callout lines to an exact point; blocking enters, exits, crosses, sits/stands; L and B shortcuts; line notes fill in the act/scene automatically | Built, awaiting review |
| Rehearsal break timer (F-016, moved up from M4): 50-minute or 1:10 work blocks with a 5-minute warning, break countdown, alerts in the background, breaks written to today's rehearsal report, and a minimized bar that stays visible everywhere | Built, awaiting review; the bar has not been compiled or run yet |
| M3 step 3: Apple Pencil handwriting with recognition (iPad) | Paused (Decision 74) |
| M3 step 4: iCloud sync between the owner's iPad and Mac | Waiting on the paid developer account |

## Using it

1. Click **+** in the sidebar to create a show, then name it under **Show Info**.
2. Import the script PDF. In **Show Info**, set the page offset (for example, offset 2 means PDF page 3 is script page 1).
3. In **Script**, use **+ ▸ Cue**: tap the standby point, then the GO point, then enter the number, type, and an optional note. Use **+ ▸ French Scene Start** to mark where each French scene begins. Shortcut: right-click the page (long press on iPad) and choose **Add Cue Here** (that spot is the standby; then tap the GO) or **Add French Scene Here**.
4. Press **Call Show** (▶) to open the calling view. It shows only cues; French scene and act/scene tags stay in the script reader.
5. Use the section menu at the top of the window to open **Scenes**, **Props**, **Preset List**, or **Run Sheet**. Add the play's scenes first (1.1, 1.2…), then props (choose each one's preset scene), then run-sheet entries (tick the props each one uses). The preset list fills itself in from the props.
6. In **Contacts**, use **+** and pick a category to add a person. In **Distribution Lists**, create a list, then use **Add to To** / **Add to Cc** to add a whole category or one person, or type another address.
7. In **Show Info**, fill in the venue address, **Creative Team**, the contact who closes each report, an optional logo, and the show's acts and intermissions. Then open **Rehearsal Reports** or **Performance Reports** and press **+**. Type each section's notes one item per line, and switch to **Preview** to see the finished report.
8. To send a report, open it and choose **Send ▸ Email to <list>…**. Mail opens a new message with the list's To and Cc addresses, the subject, the report text, and the PDF attached; review it and press Send. **Send ▸ Share PDF…** shares the PDF any other way (AirDrop, Files, Messages). The Mail app needs an email account set up.
9. For Daily Calls: set **Called as** (Ms., Mr., Mx.) on cast contacts, then add the play's roles in **Characters** and pick who plays each. In **Daily Calls**, press **+** (the date starts as tomorrow), then **Add** rehearsal blocks, costume fittings, or crew calls. In each block, set each person to **Called** or **May be needed** (printed in parentheses). **Send ▸ Email to <list>…** puts the call in the email body.
10. For blocking: in **Script**, choose **+ ▸ Blocking Dot** (or press **B**) and tap the spot in the script where it happens (or right-click / long press ▸ **Add Blocking Dot Here**). Pick the character. Everything else is optional: turn on **Enters**, **Crosses**, or **Exits** and type where (suggestions appear from places used before and the 9 stage areas), choose **Sits** or **Stands**, and/or pick a stage area (the grid is a ground plan seen from the house: upstage at the top, stage right on the left; tap it again to clear). The blocking is written in the page's left margin in shorthand like "Harpagon · ENT SL door · X DSL · SIT", with a line to a small dot at the spot you tapped. Drag the dot to move it (the note stays put unless the dot passes another dot; then the notes reorder to match); drag the note up or down to slide it along the margin. Tap either one to edit or delete it. **Blocking** in the section menu lists every dot in script order. Change a character's dot color in **Characters**.
11. For line notes: make sure each character is cast (in **Characters**) and the actor has an email (in **Contacts**). Mark where each act/scene starts once (step 12) so notes fill it in for you. During a run, in **Script** turn on **Line Notes** (the highlighter button, or press **L**). Highlight the words that went wrong with the Pencil (on Mac, drag across them), or tap a line to take all of it; for several lines, highlight each one without a long pause, or drag down across them. The form opens with the character, the correct line, and the act/scene filled in from the script. Tap the issue (D, A, P, S, R, Rv, L), write what they said or did (the Pencil can write in the box), and press **Save**. If the character is blank, the script names someone who isn't in **Characters**, or no name was found; choose one. Fingers still scroll, zoom, and swipe pages. Highlights stay on the page, in this mode only, until the note is emailed. Press **Done** when the run is over. **Line Notes** in the section menu lists notes by character in script order; tap the circle when the actor has reviewed a note. After rehearsal, press **Email New Notes…** ▸ **Create Emails**: Mail opens one message per actor with only their new notes in the email and as an attached PDF; review and send each.
12. To mark where an act/scene starts: add it in **Scenes** first, then in **Script** choose **+ ▸ Act/Scene Start** and tap the spot (or right-click / long press ▸ **Mark Act/Scene Start Here**), and pick the scene. It appears as an outlined "Sc. 1.5" marker, and the header shows the current scene.
13. Moving markers in **Script** (cues, French scenes, act/scene starts): each has a label and a small dot marking the exact point. Drag the label to move both. Drag the small dot to set the exact moment (even mid-word); the label stays put and a thin line connects them. Drag the label afterwards to move just the label. Right-click / long press the label ▸ **Remove Callout Line** to rejoin them. Tap a cue's label to edit the cue. In the calling view, only cue markers appear, and they can't be moved.
14. Keyboard shortcuts in **Script** (Mac, or iPad with a keyboard): **L** for a line note, **B** for a blocking dot. With the pointer over the page, it's created right there; otherwise, the next tap places it.
15. Rehearsal break timer: press the **timer** button in the toolbar (it's filled in while a rehearsal is being timed) and **Start Rehearsal**. The clock counts down a 50-minute block; at 5 minutes to go it turns orange with an alert ("let the director know"), and red when the break is due. **Extend to 1:10** switches to a 1:10 block with a 10-minute break (tap again to switch back). **Take Break** counts down the break; when it's up there's an alert and the clock counts the overtime in red. **We're Back** writes the break to today's rehearsal report (under Lateness/In and Out/Breaks) and starts the next 50-minute block. **End Rehearsal** stops it. **Minimize** shrinks the timer to a bar at the bottom of the screen; it keeps running, and alerts still arrive. The bar stays visible on every screen, while you write with the Pencil or type in an editor, and in the calling view. It turns orange at the 5-minute warning and red when a break is due or over, until you update the timer. Tap it to open the full timer (from an editor or the calling view, close that first). If it says **Alerts off**, turn on notifications for the app in Settings. The first time, allow notifications when asked.
16. On iPad, the script page scrolls with a finger and zooms with a pinch. When not zoomed in, swipe left with one finger for the next page and right for the previous page (the Pencil doesn't turn pages, and the calling view has no swipes).
17. Handwritten blocking (iPad with Apple Pencil): tap the **Write** button (pencil tip) in the **Script** toolbar. Write blocking next to a line, e.g. "HARP X DSL", and pause. About 1.5 seconds later, the text moves to the left margin, with a line to a dot where you started writing, tied to that line. If the first word is a character's name, or the start of exactly one character's name (3+ letters), the dot takes that character's color and the name is dropped from the text. Otherwise it's a gray note with no character. Fingers still scroll, zoom, and swipe while writing. Tap **Done** (or the Write button) to stop. Tap a dot to fix a misread: the editor shows what you wrote next to the text it was read as.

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

Run the **ShowBinderTests** scheme (⌘U). The tests cover script import, including password-protected PDFs, page numbering, page rotation geometry, line detection, trash retention and cascade deletes, script replacement, French scene resolution, cue ordering, persistence round trips, prop/preset/run-sheet cross-references (renames, unlinking on delete, ordering), and contacts and distribution lists (To/Cc addresses, email changes, removal on delete, medical-note storage), and reports (time reading, runtime, numbering, copy-forward, section order, and that medical notes never appear), and sending (the PDF contains the whole report, the email body escapes typed text, and the Mac Mail draft carries To, Cc, subject, body, and PDF intact), and Daily Calls (layout matching the owner's sample, called names, optional parentheses, uncast roles, subject line, no attachment), and the break timer (50-minute and 1:10 rules, warning times, alerts, the minimized bar's text, the report line wording including across noon, logging a break in progress at End Rehearsal, never overwriting typed start/end times, today's report reused or started, state surviving a save), and movable markers (callout positions and act/scene starts survive saving; the act/scene at any point in the script), and blocking dots (margin notes staying put, reordering when a dot passes another, and never covering each other, color assignment, script order, optional stage area, enters/exits/crosses/sits-stands in shorthand and words, place suggestions, dots kept when a character is deleted and removed with the show, and handwritten notes: finding the character from the first word, ignoring case and accents, never mistaking shorthand for a name, and notes and ink surviving a save), and line notes (reading the speaker from the script without mistaking dialogue or page headers for a name, which lines and whole words a highlight covers, highlights shown until emailed, the owner's type key, one email per actor with only unsent notes in script order, two roles in one email, uncast or email-less actors flagged, email layout and escaping, and a PDF that holds every note with the header on every page).

Sending an email for real can't be automated; try it by hand on a Mac and an iPad with Mail set up.

Apple Pencil, the calling view in the dark, and full-show battery use need testing on a real device (brief §13).

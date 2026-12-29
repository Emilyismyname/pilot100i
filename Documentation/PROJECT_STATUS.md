# Project status, 2026-12-24

Read this first in a new session, then `CLAUDE.md`. Details live in the other documents and are not repeated here.

## Flight Outlook 2.0 and the smart FRAT
Built 2026-12-23 and 24. What is tested and what is not: `VALIDATION_REPORT.md`. Merged into `main` on 2026-12-24 under the owner's overnight permission, after every test passed on e975084. The app file is on branch `app-file` and in the owner's vault.

- **Works from a reservation to the flight day:** schedule, Siri, calendar, forecasts, Flight Outlook, OU rules, smart FRAT with the sheet to copy to paper, reminders, checklist, "Update this flight", the calculators.
- **Smart FRAT:** `SMART_FRAT.md`. OU's real form was found on its public student page, so the owner's screenshots are only needed to compare.
- **Code:** `Core/Sources/Assessment` (outlook, FRAT, front sheet, reminders), `Core/Sources/Models/{PlannedFlight,Schedule,SchoolPolicy}.swift`, `Core/Sources/Weather/Forecast.swift`, `App/Services`, `App/Features/{Today,Schedule,Weather,Frat,FratSheet,School}*.swift`.

- **Fewer blank lines on the sheet (2026-12-27, branch `feature/fewer-blanks`, not merged yet, app file built from 66c283f and in the owner's vault):** decisions 52 to 54. Asked for by the owner after using the app on their iPhone. State of testing: `VALIDATION_REPORT.md`.

- **Siri and widget (2026-12-28, branch `feature/siri`, on top of `feature/fewer-blanks`, not merged yet):** decisions 55 to 57. State of testing: `VALIDATION_REPORT.md`.

- **Lesson brief (2026-12-28, same branch):** decisions 59 and 60. Code: `Core/Sources/Models/Syllabus.swift`, `App/Services/SyllabusFiles.swift`, `App/Features/SyllabusViews.swift`. OU's real syllabus was only split up on the PC with another PDF reader (all 26 lessons found), never by the app itself.

### Next action
The High items in `TASK_BACKLOG.md`. All of them need the owner, an instructor or a real iPhone.

### Waiting for the owner
- Connect Flight Schedule Pro to Google Calendar and show one event as it appears there.
- Ask the instructor the seven questions at the end of `AVIATION_RULES.md`, and whether this app may be used for homework weight and balance. OU forbids generative AI for coursework (procedures p. 8) and wants ForeFlight as the flight app (p. 44).
- Send photos of their own FRAT sheets, blank and filled in, to compare with OU's public form.

## The version on `main`
- Public repository since 2026-12-23, no license, by the owner's choice: https://github.com/Emilyismyname/pilot100i, branch `main`. Everything is pushed. CI also runs on `feature/` branches.
- Every open item in `IMPLEMENTATION_PLAN.md` now needs a person or a real iPhone. On 2026-12-23 the owner asked Claude to finish the roadmap overnight on its own judgment. Decisions 22 to 32 come from that night and are the owner's to change.
- All POH data is `unverified` until an instructor checks it.
- Seen in the walkthrough: a swipe that starts on a slider may not scroll the page. Check how that feels on a real iPhone.
- OU's 28 aircraft on the Aircraft page (decision 33) and a new app icon were merged into `main` on 2026-12-23, at the owner's word and without a complete screen test (see `VALIDATION_REPORT.md`). The app file is on branch `app-file`.

## Next steps for `main`
1. Done on 2026-12-23, as the owner reported: installed on the iPhone. Updates: `INSTALL.md`, last section. The app file is on branch `app-file`, and a copy is in the owner's Jude Vault, `Files/Pilot100i rev 2.ipa`. Each new build gets the next rev number (`INSTALL.md`).
2. Try everything on the iPhone: sliders, keyboard, airports without a connection, text size, VoiceOver.
3. The instructor checks the POH data with the check sheet.

## Open questions for the owner
1. Answered yes on 2026-12-22, see decision 15. The instructor's check sheet is made with `python -X utf8 Tools/make_check_sheet.py <output.html>`. Print it or save it as PDF, and make a new one whenever the dataset changes.
2. For the instructor: does the "Archer III" label on Fig. 5-43 matter (U9), and which cruise speed is right (U1)?
3. Cloud-sync preparation and range and endurance graphs were in the brief, are not on the roadmap and are not built. The other suggestions of 2026-12-22 were settled by decisions 23, 28, 29 and 30.

Climb graphs are rebuilt with `python -X utf8 Tools/digitize_climb.py <POH pdf> <empty work folder>`, a few seconds.

## How the owner works
- Not a programmer. Wants plain language, short answers, and pictures of the app.
- Uses the ponytail skill at level ultra: smallest complete change, question parts that are not needed.
- Will not pay for anything (decision 12).
- Signs in to accounts and enters passwords themselves.

## Building on the owner's iMac (since 2026-12-29)
2017 Intel iMac, macOS 15.8.5, Xcode 26.3, iOS 26.3.1 simulator, iPhone 17 Pro. Never update macOS there without asking the owner. Everything runs through `Tools/imac.sh`.
- **`testXWidget` is left out there:** the simulator's own Home Screen (SpringBoard) crashes when the widget is added, in Apple's animation code (`SBHRippleSimulation`). The same 4 out of 4 times, on iPhone 17 Pro and iPhone 16e, also with Reduce Motion. The preview before that shows the flight correctly. The test also covers removing a flight by swipe and the Siri help page. Both worked on 2026-12-29 but are now only covered on GitHub.
- **The app sometimes does not come to rest.** On 2026-12-29, in the first run, every step on the cruise page waited 60 seconds, 20 minutes in all, until the test left the page. The second run had none of it. Same symptom as at da4eed3 on Weight and balance. Cause unknown: 40 more tries of typing and tapping Done did not bring it back, and no code of the app animates on that page. The app kept answering every tap. When it happens in `Tools/imac.sh shots`, `/tmp/shots/log-stall-*.txt` records what the app was doing.
- The first run after a new simulator fails while it sets itself up. Run it again.

## Things that cost time
- Smart App Control blocks Swift on the PC. Leave it on. The iMac and GitHub's Macs compile. To see why a GitHub run failed: open its job page while signed in and fetch the `data-log-url` of the failed `check-step`.
- The repository is public since 2026-12-23, and GitHub does not charge public repositories for its standard Mac runners. On 2026-12-23 the Apple-chip runners (`macos-latest`) were full, and jobs failed after 15 minutes with "not acquired by Runner". So CI and the app file use `macos-26-intel`, where installing XcodeGen alone takes 12 minutes. The walkthrough needs `macos-latest`, about 13 minutes: on Intel the simulator is so slow that typed digits get lost and it fails. Put `[skip ci]` in documentation-only commits.
- A fast compile check without touching `shots`: push a throwaway branch `feature/...` whose `ci.yml` says `macos-latest`. About 2 minutes when Apple-chip Macs are free. Delete the branch afterwards.
- `shots` and `screenshots` are shared by all sessions. The last run to finish wins.
- A passing walkthrough does not mean the screens look right. Look at the pictures.
- The POH is `100ipoh.pdf` in the owner's Downloads folder. PDF page = printed page + 144 in Section 5. Never commit it or images of its pages.
- The project folder is `Documents\Pilot100i` since 2026-12-23. Its Git settings already hold the right commit name and address: keep them. Start new branches from `origin/main`. Never push or merge a branch from an older copy of the project.
- If git says "Filename too long", add `-c core.longpaths=true`.

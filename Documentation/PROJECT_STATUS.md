# Project status, 2026-12-23

Read this first in a new session, then `CLAUDE.md`. Details live in the other documents and are not repeated here.

## Flight Outlook 2.0: where the work stopped
Branch `feature/flight-outlook`, started from `main` at 68d51fd. **Not merged**: that needs the owner's yes. The owner's app is still the version on `main`.

- **Phase:** 1 of the plan in `IMPLEMENTATION_PLAN.md`, the whole path from a reservation to the flight day.
- **Written:** schedule, next flight, Siri, calendar connection, weather and forecasts, Flight Outlook, OU rules, FRAT preparation, personal minimums, checklist, practice areas, "Plan this flight", five tabs.
- **Tested:** see the first rows of `VALIDATION_REPORT.md`.
- **Not verified:** `ou-policy.json` against OU's documents by a second person, Siri and calendar on a real iPhone, iPad layout.
- **New files:** `Core/Sources/Assessment`, `Core/Sources/Models/{PlannedFlight,Schedule,SchoolPolicy}.swift`, `Core/Sources/Weather/Forecast.swift`, `Core/Sources/Calculation/Sun.swift`, `App/Services`, `App/Components/OutlookViews.swift`, `App/Features/{Today,Schedule,Weather,Frat,School}*.swift`.

### Next action
1. Run the walkthrough with this branch (`CLAUDE.md`, App pictures), fix what fails in `UITests/WalkthroughTests.swift` or the app, and look at every picture from `40-` to `57-`.
2. Session "Pilot 100i app updates" has a test commit c749fab (the owner's five iPhone checks) that also changes `WalkthroughTests.swift`. Its tab names must become the new ones when the two meet.
3. Show the owner the pictures and ask about the merge and a new app file.
4. Then the High items in `TASK_BACKLOG.md`.

### Waiting for the owner
- Connect Flight Schedule Pro to Google Calendar and show one event as it appears there.
- Ask the instructor the six questions at the end of `AVIATION_RULES.md`, and whether this app may be used for homework weight and balance. OU forbids generative AI for coursework (procedures p. 8) and wants ForeFlight as the flight app (p. 44).

## The version on `main`
- Public repository since 2026-12-23, no license, by the owner's choice: https://github.com/Emilyismyname/pilot100i, branch `main`. Everything is pushed. CI also runs on `feature/` branches.
- Every open item in `IMPLEMENTATION_PLAN.md` now needs a person or a real iPhone. On 2026-12-23 the owner asked Claude to finish the roadmap overnight on its own judgment. Decisions 22 to 32 come from that night and are the owner's to change.
- All POH data is `unverified` until an instructor checks it.
- Seen in the walkthrough: a swipe that starts on a slider may not scroll the page. Check how that feels on a real iPhone.
- OU's 28 aircraft on the Aircraft page (decision 33) and a new app icon were merged into `main` on 2026-12-23, at the owner's word and without a complete screen test (see `VALIDATION_REPORT.md`). The app file is on branch `app-file`.

## Next steps for `main`
1. Done on 2026-12-23, as the owner reported: installed on the iPhone. Updates: `INSTALL.md`, last section. The app file is on branch `app-file`, and a copy is in the owner's Jude Vault, `Files/Pilot100i.ipa`.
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

## Things that cost time
- Smart App Control blocks Swift on the PC. Leave it on. GitHub's Mac is the compiler. To see why a run failed: open its job page while signed in and fetch the `data-log-url` of the failed `check-step`.
- The repository is public since 2026-12-23, and GitHub does not charge public repositories for its standard Mac runners. On 2026-12-23 the Apple-chip runners (`macos-latest`) were full, and jobs failed after 15 minutes with "not acquired by Runner". So CI and the app file use `macos-26-intel`, where installing XcodeGen alone takes 12 minutes. The walkthrough needs `macos-latest`, about 13 minutes: on Intel the simulator is so slow that typed digits get lost and it fails. Put `[skip ci]` in documentation-only commits.
- A fast compile check without touching `shots`: push a throwaway branch `feature/...` whose `ci.yml` says `macos-latest`. About 2 minutes when Apple-chip Macs are free. Delete the branch afterwards.
- `shots` and `screenshots` are shared by all sessions. The last run to finish wins.
- A passing walkthrough does not mean the screens look right. Look at the pictures.
- The POH is `100ipoh.pdf` in the owner's Downloads folder. PDF page = printed page + 144 in Section 5. Never commit it or images of its pages.
- The project folder is `Documents\Pilot100i` since 2026-12-23. Its Git settings already hold the right commit name and address: keep them. Start new branches from `origin/main`. Never push or merge a branch from an older copy of the project.
- If git says "Filename too long", add `-c core.longpaths=true`.

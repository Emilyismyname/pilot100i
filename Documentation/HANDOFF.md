# Handoff, 2026-12-23

Read this first in a new session, then `CLAUDE.md`. Details live in the other documents and are not repeated here.

## Where things stand
- Public repository since 2026-12-23, no license, by the owner's choice: https://github.com/Emilyismyname/pilot100i, branch `main`. Everything is pushed. CI also runs on `feature/` branches.
- Every open item in `ROADMAP.md` now needs a person or a real iPhone. On 2026-12-23 the owner asked Claude to finish the roadmap overnight on its own judgment. Decisions 22 to 32 come from that night and are the owner's to change.
- All POH data is `unverified` until an instructor checks it.
- Seen in the walkthrough: a swipe that starts on a slider may not scroll the page. Check how that feels on a real iPhone.
- Branch `feature/ou-fleet` holds the current update: OU's 28 aircraft on the Aircraft page (decision 33) and a new app icon. Not merged yet. The owner checks it on the iPhone in place of a complete screen test. Merge it into `main` once they say it works. The app file is on branch `app-file`.
- Next, planned by the owner: a large new section of the app, in a new chat, from a master prompt. Merge first, so it builds on this update. A 7-day forecast was considered and dropped.

## Next steps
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
- A passing walkthrough does not mean the screens look right. Look at the pictures.
- The POH is `100ipoh.pdf` in the owner's Downloads folder. PDF page = printed page + 144 in Section 5. Never commit it or images of its pages.
- Commit as `simpsonjood` with the `-c user.name` and `-c user.email` flags, using the address in `git log origin/main`. Start new branches from `origin/main`. The other local branches are out of date: never push or merge them.
- If git says "Filename too long", add `-c core.longpaths=true`.

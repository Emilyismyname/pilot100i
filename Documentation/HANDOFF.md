# Handoff, 2026-12-22

Read this first in a new session, then `CLAUDE.md`. Details live in the other documents and are not repeated here.

## Where things stand
- Private repository: https://github.com/Emilyismyname/pilot100i, branch `main`. Everything is pushed. CI also runs on `feature/` branches.
- Working: weight and balance, cruise, wind, atmosphere, reference, aircraft profiles, dashboard, settings, takeoff and landing distances, climb and descent, fuel planning.
- Fuel planning is on `feature/fuel-planning` and not in `main` until the owner says yes. Core tests pass at d06ac72. The walkthrough there showed every fuel number right but failed one check, the landing weight on the weight and balance screen (the dashboard had it right). 54e7003 moves that check and shortens a cut-off label. Look at its walkthrough result and picture `16i-weight-from-plan` first.
- Not built: METAR and airport data, and the smaller open items in `ROADMAP.md`. Compared with the owner's full brief on 2026-12-22: about 67% of the listed features existed before fuel planning.
- All POH data is `unverified` until an instructor checks it.
- The last walkthrough passed (commit 4f09654, 29 pictures) and the climb, descent, cruise and dashboard pictures were looked at.

## Next steps
1. The small open items in `ROADMAP.md`: runway left over and percentage used, climb gradient, custom margin, chosen runway on the dashboard. Then METAR.
2. When the owner is at the iMac: make the project open directly in Xcode (synced folders and a committed project, or XcodeGen there), replace the placeholder bundle ID, then install with a free Apple ID.

## Open questions for the owner
1. Answered yes on 2026-12-22, see decision 15. The instructor's check sheet is made with `python -X utf8 Tools/make_check_sheet.py <output.html>`. Print it or save it as PDF, and make a new one whenever the dataset changes.
2. For the instructor: does the "Archer III" label on Fig. 5-43 matter (U9), and which cruise speed is right (U1)?
3. Suggested but never answered: drop the airport database, dashboard rearranging, custom increments, calculation history, unit switching, cloud-sync preparation, and range and endurance graphs. Until answered they stay in the requirements.

Climb graphs are rebuilt with `python -X utf8 Tools/digitize_climb.py <POH pdf> <empty work folder>`, a few seconds.

## How the owner works
- Not a programmer. Wants plain language, short answers, and pictures of the app.
- Uses the ponytail skill at level ultra: smallest complete change, question parts that are not needed.
- Will not pay for anything (decision 12).
- Signs in to accounts and enters passwords themselves.

## Things that cost time
- Smart App Control blocks Swift on the PC. Leave it on. GitHub's Mac is the compiler.
- The free GitHub plan includes $12 of build time a month, about 190 Mac minutes (checked 2026-12-22). A walkthrough takes about 6, a push to `main` about 2. Put `[skip ci]` in documentation-only commits. Whether a payment card is on the account was not checked.
- A passing walkthrough does not mean the screens look right. Look at the pictures.
- The POH is `100ipoh.pdf` in the owner's Downloads folder. PDF page = printed page + 144 in Section 5. Never commit it or images of its pages.
- Commit as `simpsonjood` with the `-c user.name` and `-c user.email` flags, using the address in `git log`.

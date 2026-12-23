# Handoff, 2026-12-22

Read this first in a new session, then `CLAUDE.md`. Details live in the other documents and are not repeated here.

## Where things stand
- Private repository: https://github.com/Emilyismyname/pilot100i, branch `main`. Everything is pushed. CI also runs on `feature/` branches.
- Working: weight and balance, cruise, wind, atmosphere, reference, aircraft profiles, dashboard, settings, takeoff and landing distances.
- Not built: climb, descent, fuel planning, METAR and airport data, custom margin percentage.
- All POH data is `unverified` until an instructor checks it.
- The last walkthrough passed (commit 1f50dd0, 26 pictures) and the takeoff, landing, cruise and dashboard pictures were looked at.

## Next steps
1. Merge branch `feature/labels` (label wording, "Got it", landing below the graph, decisions 16 and 17) (tested) into `main` when the owner agrees. Then add decision 16 and the `trace.warnings` / `trace.notes` rule to `CLAUDE.md`, with the owner's OK.
2. Climb and descent: Figs. 5-15, 5-17, 5-37. `Tools/digitize_charts.py` is written for the six distance graphs. Its grid and line tracing can be reused, but these graphs have a different layout.
3. Fuel planning after that. Mind U6 in `POH_DATA_INVENTORY.md`: the climb fuel chart already includes start, taxi and takeoff.
4. When the owner is at the iMac: make the project open directly in Xcode (synced folders and a committed project, or XcodeGen there), replace the placeholder bundle ID, then install with a free Apple ID.

## Open questions for the owner
1. Answered yes on 2026-12-22, see decision 15. Offered but not asked for yet: a check sheet for the instructor with the app's numbers beside each POH page.
2. For the instructor: does the "Archer III" label on Fig. 5-43 matter (U9), and which cruise speed is right (U1)?
3. Suggested but never answered: drop the airport database, dashboard rearranging, custom increments, calculation history, unit switching, cloud-sync preparation, and range and endurance graphs. Until answered they stay in the requirements.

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

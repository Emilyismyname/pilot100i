# Roadmap

States: **done** (compiled and tested), **simulator** (used in an automated walkthrough, never on a real iPhone), **planned**.

## Phase 1, discovery and foundation
- [x] Environment, POH review, data inventory, architecture, documentation, test strategy

## Phase 2, interface and infrastructure
- Simulator: navigation, input component, dashboard, aircraft profiles, shared flight, calculation details, settings
- Done: saving and loading of state (in the core)
- [x] Entry units (°F, hPa), larger slider steps, dashboard order, recent airports, saved flights, default margin and reserve
- [x] Dashboard: chosen runway, current weather
- [x] First CI run on a Mac
- [x] Launch the app and look at its screens
- OU's 28 aircraft on the Aircraft page (decision 33)

## Phase 3, core calculations
- Done: atmosphere, wind, strict interpolation, input validation, weight and balance

## Phase 4, aircraft performance
- Done: cruise from the three POH tables (transcription cross-checked, data not independently verified)
- [x] Digitize Figs. 5-7, 5-9, 5-11, 5-13 (takeoff) and 5-41, 5-43 (landing)
- [x] Takeoff and landing modules, with the pilot's own margin and runway length
- [x] Labelled graph-edge distances (decision 15)
- [x] Digitize Figs. 5-15, 5-17 (climb) and 5-37 (descent)
- [x] Check every digitized chart against its printed example and hand readings, with a stated tolerance
- [x] Climb and descent module
- [x] Takeoff and landing: runway left over and percentage of runway used
- [x] Climb gradient, kept apart from the POH figures
- Dropped: pictures of the POH graphs, copyright (decision 32)

## Phase 5, flight planning
- [x] Fuel planning with reserves, groundspeed, time en route, endurance and range
- [x] Custom margin percentage
- [x] METAR with age shown, weather refresh setting
- [x] Airport data: elevation, variation, runways

## Phase 6, refinement
- [ ] Accessibility, light and dark mode, performance, error handling on real devices

## Phase 7, verification and deployment
- [ ] Independent comparison of every dataset with the POH
- [x] Install on the owner's iPhone with a free Apple ID (stops opening after 7 days, no paid account). GitHub builds the file with `app-file.yml`. The iMac is too old for this project
- [ ] Physical iPhone test

# Flight Outlook 2.0

The owner's master prompt of 2026-12-23. Order: first the whole path from a reservation to the flight day, then depth. Details and priorities: `TASK_BACKLOG.md`.

| Phase | Content | State |
|---|---|---|
| 0 | Audit, documents, sources, what Flight Schedule Pro and Apple allow | Done |
| 1 | Schedule, next flight, Siri, calendar, OU rules, TAF, Flight Outlook, FRAT preparation, checklist, link to performance | Simulator |
| 1b | Smart FRAT with the sheet for paper, flight hours, usual numbers | Simulator |
| 2 | Reminders, better times nearby | Simulator, reminders never seen to arrive |
| 2b | Weather along the route | Planned |
| 3 | Instrument depth: freezing level, icing, winds aloft, approach minimums entered by hand | Planned |
| 4 | Lesson and checkride preparation, debrief, currency | Debrief note and lesson brief from the pilot's own syllabus done, rest planned |
| 5 | Siri: complete the FRAT, automatic check, numbers, aircraft and fuel. Widget | Simulator, Siri itself never spoken to |
| 5b | Briefing to share, offline package | Planned |
| Blocked | iCloud sync, push, NOTAMs, direct Flight Schedule Pro | See `INTEGRATION_STATUS.md` |

# Roadmap

States: **done** (compiled and tested), **simulator** (used in an automated walkthrough, never on a real iPhone), **planned**.

## Phase 1, discovery and foundation
- [x] Environment, POH review, data inventory, architecture, documentation, test strategy

## Phase 2, interface and infrastructure
- Simulator: navigation, input component, dashboard, aircraft profiles, shared flight, calculation details, settings
- Done: saving and loading of state (in the core)
- Planned: units, input increments, dashboard order, recent airports and calculations, default margin, default reserve
- [ ] Dashboard: chosen runway, fuel on board, current weather
- [x] First CI run on a Mac
- [x] Launch the app and look at its screens

## Phase 3, core calculations
- Done: atmosphere, wind, strict interpolation, input validation, weight and balance

## Phase 4, aircraft performance
- Done: cruise from the three POH tables (transcription cross-checked, data not independently verified)
- [x] Digitize Figs. 5-7, 5-9, 5-11, 5-13 (takeoff) and 5-41, 5-43 (landing)
- [x] Takeoff and landing modules, with the pilot's own margin and runway length
- [x] Labelled graph-edge distances (decision 15)
- [x] Digitize Figs. 5-15, 5-17 (climb) and 5-37 (descent)
- [ ] Check every digitized chart against its printed example and hand readings, with a stated tolerance
- [x] Climb and descent module
- [ ] Takeoff and landing: runway left over and percentage of runway used (now only a warning when it is too short)
- [ ] Climb gradient, kept apart from the POH figures
- [ ] Cruise: groundspeed, time en route, fuel for a distance, range, endurance
- [ ] Source chart display if copyright allows

## Phase 5, flight planning
- [ ] Fuel planning with reserves
- [ ] Custom margin percentage
- [ ] METAR with age shown, weather refresh setting
- [ ] Airport data

## Phase 6, refinement
- [ ] Accessibility, light and dark mode, performance, error handling on real devices

## Phase 7, verification and deployment
- [ ] Independent comparison of every dataset with the POH
- [ ] Install on the owner's iPhone from their iMac with a free Apple ID (stops opening after 7 days, no paid account)
- [ ] Physical iPhone test

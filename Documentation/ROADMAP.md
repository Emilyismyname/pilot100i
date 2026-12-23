# Roadmap

States: **done** (compiled and tested), **untested** (written, never compiled or run), **planned**.

**No Swift in this project has been compiled yet.** See VALIDATION.

## Phase 1, discovery and foundation
- [x] Environment, POH review, data inventory, architecture, documentation, test strategy

## Phase 2, interface and infrastructure
- Untested: navigation, input component, dashboard, aircraft profiles, shared flight, calculation details, settings, saving and loading
- Planned: units, input increments, dashboard order, recent airports and calculations
- [ ] First CI run on a Mac: compiles the app and runs the core tests. **Next step**

## Phase 3, core calculations
- Untested: atmosphere, wind, strict interpolation, input validation, weight and balance

## Phase 4, aircraft performance
- Untested: cruise from the three POH tables (transcription cross-checked, data not independently verified)
- [ ] Digitize Figs. 5-7, 5-9, 5-11, 5-13 (takeoff) and 5-41, 5-43 (landing)
- [ ] Digitize Figs. 5-15, 5-17 (climb) and 5-37 (descent)
- [ ] Check every digitized chart against its printed example and hand readings, with a stated tolerance
- [ ] Takeoff, landing and climb modules, source chart display if copyright allows

## Phase 5, flight planning
- [ ] Fuel planning, planning margins, METAR, airport data

## Phase 6, refinement
- [ ] Accessibility, light and dark mode, performance, error handling on real devices

## Phase 7, verification and deployment
- [ ] Independent comparison of every dataset with the POH
- [ ] Apple Developer Program account and signing, needed to install through TestFlight without a Mac
- [ ] Physical iPhone test, repeatable release process

# Validation status

**Not validated for operational use.**

| What | Status on 2026-12-24 |
|---|---|
| Fewer blank lines on the sheet (decisions 52 to 54) | Core tests pass and the app compiles (66c283f, 2026-12-28). Winds aloft compared with a separate calculation from Open-Meteo's data for one flight: the same. Seen in the simulator: winds aloft on the sheet and on paper, "Update this flight", the takeoff "or less" label. The walkthrough at 66c283f had one failed check, because its expected number was wrong: the app's 1,468 ft is right by hand. The number was corrected and the walkthrough not run again. **Not seen on screen:** the altimeter setting from an earlier report, more than five warnings on their own page |
| Flight Outlook and smart FRAT, core | All core tests pass on GitHub (commit e975084, 2026-12-24). Expected values come from OU's documents and form, 14 CFR, the U.S. Naval Observatory, the POH and hand calculation |
| The same on screen | All four walkthrough tests pass in the iPhone simulator (new screens at e975084, older screens at b15c045, 2026-12-24), and the pictures were looked at. One run at da4eed3 got stuck: the app did not come to rest for 20 minutes on Weight and balance. 3 later runs of the same test passed without it, two of them with the processor load recorded. The cause is not known. **Never tried on a real iPhone or iPad:** Siri, the calendar, reminders, printing |
| OU rules, FRAT and airport list (`ou-policy.json`) | Copied by Claude from the documents and page pictures. The FRAT was compared row by row with OU's own PDF of 15-Oct-2025, and the 84 airports and their fuel marks with the text of the list. **Not checked by a second person** |
| Front of the form | Weights, arms and moments worked by hand for the POH's loading example, distances from `Tools/check_maths.py`, VO by hand. **Not compared with a sheet filled in by a person** |
| Reading of forecasts | Tested with answers saved from the real services on 2026-12-23 and 24, from KOUN, KOKC and airports with snow, wind shear and changing weather |
| The same app code with the corrected test, on the iMac (2026-12-29, branch `feature/imac-fixes`) | All 117 core tests and all 5 screen tests that run there pass in 28 minutes, without a stall. The pictures were looked at, the calendar page too. Not run: `testXWidget` |
| Everything at daccba8 on the owner's iMac (2026-12-29) | All 117 core tests pass, the app compiles, the app file has the same list of files as GitHub's. Screen test: 5 of 6 pass (flights, lesson brief, calculators, sliders, large text) and the pictures were looked at. **`testXWidget` failed:** the simulator's Home Screen crashed. The calendar picture was taken too early and shows the page before. The app file was not tried on an iPhone |
| Swift core and its tests | Compiled, all tests pass on GitHub's macOS runner (commit c0a2c29, 53 test functions) |
| SwiftUI app | The three walkthrough tests pass in the iPhone simulator (commit 7140e7a). Its pictures were looked at there or in the run before: entries, results worked by hand, warnings, refusals, airport and live weather, fuel, sliders, °F, dark mode, restart, editing and deleting aircraft, dashboard order. An earlier run froze in the simulator: a freshly started app froze too, and it did not happen again. **Not tested on a real iPhone**, only installed there. Not seen on screen: hPa entry, too little fuel, the low taxi fuel warning, airports without a connection |
| Walkthrough of the update with the OU fleet and the new icon | **Passed completely on 2026-12-24 (44202c0).** Before that: at 4ff5a94 the main test passed every check in 13 minutes, over its time limit of then, and the other two were cut off. At c0a2c29, same app code, on a very slow Intel Mac: the large text test passed, the main test lost a typed digit and stopped, and the sliders test then failed where it needed the main test's entries. The owner approved the merge on 2026-12-23 without reporting any single iPhone check |
| Accessibility | Apple's check runs on seven screens at a large text size. It still reports low contrast (mostly gray notes and what shows through the tab bar), some text it considers clipped, and labels that grow only partly. Long titles are cut off at that size. VoiceOver was not tried |
| App file for the iPhone | Built by `app-file.yml` at c0a2c29 and opened on the PC: right platform, new icon, and the same aircraft and fleet data as the repository. The version before it is on the owner's iPhone, as the owner reported on 2026-12-23. This one is not reported as installed yet |
| Weather and airport data | Answers saved from aviationweather.gov are read correctly in core tests. The real service was used in the simulator for KOUN: elevation, variation, runway 18, METAR and the wind from it were right by hand. Runway directions from the service are true, not magnetic: at 361 U.S. airports (769 runways) they differ from the runway number by 3° (median) read as true and 8° read as magnetic, and none is over 20° off (2026-12-23). Elevations are rounded to a metre |
| Labelled graph-edge distances (decision 15) | Tested on all six graphs: each gives exactly the value at the limit, with the label. Only the headwind label was seen on screen, the sea level and 2,000 lb labels were not |
| "Got it" and landing below the graph (decisions 16, 17) | Tested in the core and the walkthrough, including after a restart. Not seen on screen: the shorter crosswind and ramp weight texts |
| OU fleet list (decision 33) | Weights and moments match the owner's copy of Flight Schedule Pro, 2026-12-22, and its arms to 0.002 in. **Not compared with any aircraft's own record.** Core tests pass (commit c0a2c29). Seen in the simulator: the list, picking N240U, its warning, and its takeoff weight and CG, right by hand (2,186 lb, 87.1 in) |
| Formulas, dataset and expected test values | Agree with outside references in a separate Python implementation (`Tools/check_maths.py`) |
| Takeoff and landing graphs | Measured by `Tools/digitize_charts.py`. Typical scatter of the measured points around the stored lines is at most 1.3 ft. The final lines were drawn over all six scans and reviewed by eye. More weight, altitude, heat or tailwind never gave a shorter distance in 36,681 comparisons |
| Climb and descent graphs | Measured by `Tools/digitize_climb.py`. Typical scatter around the stored lines: at most 0.4 ft/min, 0.05 min, 0.02 gal and 0.07 nm. The lines were drawn over the scans and reviewed by eye |
| Cruise table transcription | Matches a second reading from the PDF's text: RPM, TAS, fuel flow, temperatures (`Tools/check_cruise_tables.py`) |
| Independent check of any dataset by an instructor | **Not done** |

## Reference cases
| Case | Source | Tolerance | Why |
|---|---|---|---|
| Pressure altitude at four pressures | ICAO standard atmosphere table | 2 ft | table rounding |
| Density altitude, two standard days | ICAO temperatures | 5 ft | table rounding |
| Density altitude, 8,000 ft at 16.64 °C = 10,000 ft | ICAO pressure and density ratios | 10 ft | ratios to 4 digits |
| Loading example: 2558 lb, 226,656 lb-in, 225,896 lb-in | POH Fig. 6-9 | 1 lb-in | POH rounds each line |
| 65% at 7375 ft ISA = 2487 RPM | POH Fig. 5-19, separate from the tables used | 5 RPM | tables printed to 5 RPM |
| Six printed takeoff and landing examples | POH Figs. 5-7 to 5-13, 5-41, 5-43 | 1% | examples are drawn by hand along the lines |
| Twelve corners of the same graphs at 2550 lb, no wind | read by eye before the graphs were traced | 1% | reading by eye |
| Printed rate of climb example, 487 ft/min | POH Fig. 5-15 | 5 ft/min | a quarter of a small square |
| Printed climb and descent examples, both readings of each | POH Figs. 5-17, 5-37 | 1 min, 0.5 gal (climb), 0.1 gal (descent), 1 nm (climb), 1.5 nm (descent) | printed in whole numbers, arrows drawn beside the curves |
| Fig. 5-17 at two grid lines, and two altitude lines at ISA | read by eye off an enlarged scan after it was traced | 0.5 min, 0.15 gal, 0.5 nm, 0.05 grid line | reading by eye. Not independent: the reader knew the stored values |
| Three corners of Fig. 5-15 and the top of the descent curves | read by eye before the graphs were traced | 5 ft/min, 0.5 min, 0.1 gal, 1 nm | reading by eye |
| One flight added up by hand from the printed climb and descent examples plus one hour of 65% cruise | POH Figs. 5-17, 5-23, 5-37 | 0.5 gal, 3 min | the examples are printed in whole numbers |
| Seven published cruise cells | POH Figs. 5-21, 5-23, 5-25 | exact | |

Swift tests also cover refusal of out-of-range, missing and impossible inputs, true and magnetic wind, saving, and unreadable files.

## Before a dataset can be marked `independentlyVerified`
1. An instructor compares the values with the POH, using the sheet from `Tools/make_check_sheet.py`. Tables and limits are listed in full, graphs are sampled at 6 or 7 points each. The sheet's data version must match the dataset.
2. For graphs, readings at grid points and between them, across the whole chart, are within a tolerance stated beforehand.
3. Record name, date, document revision and result here, then change `verification` in the dataset.

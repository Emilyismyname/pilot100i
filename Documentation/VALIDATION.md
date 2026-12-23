# Validation status

**Not validated for operational use.**

| What | Status on 2026-12-22 |
|---|---|
| Swift core and its tests | Compiled, 20 of 20 tests pass on GitHub's macOS runner (run 51211699055, commit ebfe7a2) |
| SwiftUI app | Automated walkthrough passes in the iPhone simulator (commit a567e1a) and its pictures were reviewed: typing, results worked by hand, over-limit warnings, dark mode, restart. **Never run on a real iPhone.** Not covered: dragging sliders, editing or deleting aircraft, gusts, the destination airport, larger text sizes, VoiceOver |
| Formulas, dataset and expected test values | Agree with outside references in a separate Python implementation (`Tools/check_maths.py`) |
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
| Seven published cruise cells | POH Figs. 5-21, 5-23, 5-25 | exact | |

Swift tests also cover refusal of out-of-range, missing and impossible inputs, true and magnetic wind, saving, and unreadable files.

## Before a dataset can be marked `independentlyVerified`
1. An instructor compares every value with the POH.
2. For graphs, readings at grid points and between them, across the whole chart, are within a tolerance stated beforehand.
3. Record name, date, document revision and result here, then change `verification` in the dataset.

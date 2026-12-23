# Decisions

| # | Decision | Why |
|---|---|---|
| 1 | All logic in a Foundation-only Swift package, thin SwiftUI on top | The owner works on Windows without a Mac. It keeps the maths testable anywhere Swift runs |
| 2 | Saving as one JSON file instead of SwiftData | SwiftData does not exist off Apple platforms, so it could only be tested in a simulator. The data is small. Revisit if history grows |
| 3 | XcodeGen makes the Xcode project | A readable 30-line file instead of a generated project nobody here can open. Build tool only, not in the app |
| 4 | GitHub Actions macOS runner builds the app and runs the core tests | No Mac, and Smart App Control blocks Swift on the owner's PC |
| 5 | Plain `Double` with units in the names | Simpler to check by hand than unit types. Revisit if a unit mix-up ever gets past the tests |
| 6 | Pressure altitude from the standard atmosphere, 1,000 ft per inch shown beside it | The rule is off by about 8% |
| 7 | Cruise interpolates in ISA deviation, then altitude, and only where both neighbouring altitudes publish that deviation | Matches the tables' own row labels and refuses the full-throttle corner instead of guessing |
| 8 | POH and page images stay out of the repository | Copyright |

## Waiting for the owner
- **A. CG exactly on the limit.** Now: caution when it passes only after the POH's rounding to 0.1 in. Alternative: treat it as exceeded.
- **B. Cruise speed conflict (U1).** Now: slower table value with a warning.
- **C. Private GitHub repository**, needed for the first real app build.
- **D. Who verifies the data.** A second person, ideally an instructor, has to compare each dataset with the POH.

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
| 9 | A CG that meets the limit only after rounding to 0.1 in shows as a caution, not exceeded | Owner's decision, 2026-12-22. The POH accepts it in Fig. 6-9 |
| 10 | An instructor verifies each dataset against the POH | Owner's decision, 2026-12-22 |
| 11 | A pass against unverified POH limits shows neutral, not green | The brief reserves neutral for unverified status |
| 12 | Nothing that costs money: no paid Apple account, TestFlight or App Store | Owner's decision, 2026-12-22. An iMac on macOS 15.6 or later is available later for a free install |
| 13 | Distance graphs are measured from the scan by a script kept in `Tools` | Anyone with the POH can repeat every number |
| 14 | Between altitude lines, distances are interpolated at the same ISA deviation | Makes the whole printed area usable. Same method as cruise |
| 15 | Takeoff and landing below sea level pressure altitude, over 15 kt headwind or under 2,000 lb use the value at the graph's edge, labelled with the limit and the entered value | Owner's decision, 2026-12-22. The real distance should be shorter there, so the edge errs on the long side. Everything else off the graph is still refused |
| 16 | A landing shown to be no longer than the bottom of its graph's scale (1,200 ft over 50 ft, 600 ft ground roll) shows that bottom as "or less" | Owner's decision, 2026-12-22. Common in headwinds. Where the graph does not prove it, the app still refuses |
| 17 | Only notes that are the same on every flight can be put away with "Got it". The dashboard always keeps one line saying the data is unverified | Owner's decision, 2026-12-22. A dismissed warning about one flight could be missed on the next |
| 18 | Climb and descent subtract the graph's reading at the airport from the one at cruise altitude | The POH's own method in Figs. 5-17 and 5-37. Start, taxi and takeoff fuel stays in the weight and balance entry only |
| 19 | A new flight starts with a 45 minute reserve at cruise fuel flow, always labelled as the pilot's choice | Owner's decision, 2026-12-22 |
| 20 | The cruise headwind also slows the climb and descent. A tailwind counts in cruise only | The POH gives those distances without wind. Both choices err toward more fuel |
| 21 | An empty flight fuel burn is taken from the fuel plan. A typed one always wins | One entry less, and the landing weight follows the plan |

## Waiting for the owner
- **B. Cruise speed conflict (U1).** Now: slower table value with a warning.

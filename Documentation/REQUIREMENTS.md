# Requirements

Condensed from the owner's brief. Numbers in brackets are the brief's sections.

## Product
- Native SwiftUI iPhone app, offline for all essential calculations, few dependencies. [4, 24]
- Every numeric input has a synchronized slider and text field, results update without a Calculate button. [5]
- Modules: dashboard, takeoff, landing, climb, cruise, weight and balance, fuel, wind, atmosphere, reference, aircraft, settings, sharing one flight session. [6, 7]
- Multiple tail numbers, separate from aircraft-type data. More aircraft types by adding data, not rewriting the engine. [18]
- METAR from AviationWeather.gov, airport and runway data with source and currency, manual override always possible. [16, 17]
- Colors: green within a threshold, amber caution, red exceeded or invalid, neutral informational. Green never implies safe. [5]

## Data and calculation
- The supplied POH is the only source of aircraft performance. Nothing invented, nothing borrowed from other models. [20]
- Every result shows inputs, source, revision, page, method, intermediate steps, assumptions, warnings and verification status. [22]
- Published, interpolated, corrected, user-margin and unsupported results stay distinguishable. [21]
- No silent extrapolation, clamping or substitution. [21, 27]
- Planning margins for takeoff and landing (none, 10, 25, 50, custom %) shown apart from the POH result. [23]
- Wind: true and magnetic never mixed without conversion. [14]
- Fuel: no double counting between phases, planning reserves distinct from regulations. [13]

## Verification
- Automated tests per module with independently sourced expected values. [26]
- Independent aviation validation before operational reliance. Passing tests is not validation. [26, 27]

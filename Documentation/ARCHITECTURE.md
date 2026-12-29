# Architecture

    App (SwiftUI, iOS 17+)  ->  PerformanceCore (Swift package, Foundation only)  ->  dataset JSON

- **Dataset** (`AircraftDataset`): one JSON file per POH revision, with source pages. Adding an aircraft or revision means adding a file.
- **Calculations** (`Atmosphere`, `Wind`, `Cruise`, `Travel`, `Distance`, `FuelPlan`, `WeightAndBalance`): pure functions. They take inputs, return a result with a `CalculationTrace`, or throw `PerformanceError`.
- **Interpolation**: one strict straight-line function. Each chart composes it in the way that chart is read.
- **State** (`AppState`): profiles, selection, current flight and preferences, saved by `StateStore` as one JSON file. An unreadable file is moved aside, never overwritten.
- **App**: `AppModel` holds `AppState` and the dataset. Views bind to it and call the core on every change.

## Takeoff and landing charts
Each graph has three stages: temperature and pressure altitude, then weight, then wind. The dataset holds the digitized curves of each stage. The engine follows the guide lines from the reference line, as the POH example arrows do, rather than fit one formula to the whole chart.

## Weather and airports
`AviationWeather` in the core makes the addresses and reads the answers. `AppModel` downloads them and fills `AirportConditions`. Calculators never call the network and do not know where a value came from.

## Schedule and Flight Outlook
- **`PlannedFlight`**: one flight, with its checklist, FRAT answers, outcome, changes and outlook history. Nil means not known. It lives in `AppState`.
- **`AppState.merge`**: brings the schedule in line with calendar entries. Pure, so it is tested without a calendar. It marks what disappeared and never deletes. `noteChanges` decides which finished work a new time, aircraft or airport undoes.
- **`StationWeather`**: everything downloaded for one airport, kept with its times. What fails to download keeps the old value and is named. Only advisories become unknown.
- **`SchoolPolicy`**: OU's rules and FRAT from `ou-policy.json`, each with its page.
- **`OutlookEngine`**: fixed rules, no scores and no AI. Input: flight, weather, policy, personal minimums, the time. Output: factors with value, limit, source and status. See `AVIATION_RULES.md`.
- **App services**: `CalendarReader` (EventKit, read only), `FlightSync` (what to download and when), `Shortcuts` (Siri). Siri and the screens share `AppModel.shared`, so neither overwrites the other.
- **Siri, automatic check, widget**: `Spoken.swift` in the core makes every sentence and the widget's list of moments, so they are tested. `Shared/` belongs to the app and the widget. The widget reads one small file without anything from the risk form.
- **Syllabus**: `SyllabusFiles` keeps the pilot's PDFs and takes the text off each page with PDFKit, left column before right when nothing is printed down the middle. `Syllabus` in the core splits the lines into lessons by the printed headings. A flight keeps a `SyllabusLink` (file, page, heading), so nothing of the text is in `AppState`.
- **Performance**: `AppState.prepare` puts a scheduled flight into the existing calculators. Their formulas did not change.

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

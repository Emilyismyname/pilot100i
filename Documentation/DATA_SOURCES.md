# Data sources

All free, no account, no key. The app sends only an airport code or its position, and for winds aloft the hour of the flight.

| Data | Source | How long it is good | In the app |
|---|---|---|---|
| Airports, runways | aviationweather.gov `airport` (FAA) | 28 days, then a warning | `AviationWeather.airport` |
| Current weather | aviationweather.gov `metar` | 70 minutes | `AviationWeather.metar` |
| Airport forecast | aviationweather.gov `taf` | 8 hours after issue, then "Old" | `AviationWeather.taf`. KOUN has its own TAF |
| Winds aloft | api.open-meteo.com `gfs`, pressure levels | For the hour of the start, again with every update after 10 minutes | `WindsAloft`. Not official. Levels in between by height, never beyond |
| G-AIRMET | aviationweather.gov `gairmet?fore=all` | 3 hours after download | Five pictures, 3 hours apart, up to 12 hours ahead. Without `fore=all` only the current one comes |
| SIGMET | aviationweather.gov `airsigmet` | 3 hours after download | Outline compared with the airport and four points 25 nm around it |
| General forecast, about 7 days | api.weather.gov `points`, then `gridpoints` | hourly values | Temperature, wind, gusts, heat index, wind chill, rain, thunder. **Ceiling and visibility are empty at KOUN**, so they stay unknown beyond the TAF |
| Sunrise and sunset | NOAA's published formulas, in `Sun.swift` | | Within a minute of the U.S. Naval Observatory on three dates |
| OU rules, practice areas, FRAT | see `DOCUMENT_INVENTORY.md` | until a new edition or PRF | `ou-policy.json` |
| Regulations | 14 CFR 91.155, 91.169, read at Cornell Law School on 2026-12-23. eCFR refused the reader, so **not confirmed as current** | | `ou-policy.json` |

Not covered by any source here: NOTAMs, TFRs, PRFs, pilot reports, radar, icing and turbulence products, approach minimums, airport services. The app lists these under "Check these yourself".

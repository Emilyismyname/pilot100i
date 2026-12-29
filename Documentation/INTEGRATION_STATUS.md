# Integration status

## Flight Schedule Pro: no direct connection
Read on its official pages, 2026-12-23.
- The API is read only, needs a school subscription and a manager's rights, and its keys open the whole school's data. The documentation rules out mobile apps: "Flight Schedule Pro does not support client-side usage of our API's or using API keys in mobile apps."
- Students can connect a Google Calendar to their account. That is the automatic route.
- No scraping, no stored login, no private interfaces.

Sources: developer.flightschedulepro.com/templates/documentation.html, flightschedulepro.com/platform/flight-school-management-system-integrations

## Ways in that are built
| Way | State |
|---|---|
| By hand | Built |
| Siri and the Shortcuts app: "Schedule a flight in Pilot 100i", "Next flight in Pilot 100i", "Prepare my next flight in Pilot 100i", "FRAT progress in Pilot 100i", "Complete my FRAT", "Check my next flight in Pilot 100i", "Takeoff numbers in Pilot 100i", "Change my aircraft in Pilot 100i", "Change my fuel in Pilot 100i" | Built. **Never spoken to on a real iPhone** |
| Calendar: Flight Schedule Pro to Google Calendar to iPhone Calendar to the app | Built and tested with made-up events. **What Flight Schedule Pro really writes in an event is unknown**, and so are its delay and what it does with a canceled reservation. One real event would settle the first |

A flight given to Siri and the same one from the calendar (start within 15 minutes) become one.

## OU's risk form
A paper form. OU's public pages have no online version, no login and nowhere to send it, so the app makes a sheet to copy from and never submits anything.

## Winds aloft
The free government tables were switched off in 2026 with the model behind them (aviationweather.gov answers with that notice). Since 2026-12-27 the app fills in a computer forecast from Open-Meteo (its GFS forecast, no account), labelled as such. Its terms were read that day: free for private apps without ads or subscriptions, under 10,000 calls a day, named with CC BY 4.0. The pilot can type over it from the briefing.

## Apple, with a free Apple ID
| Feature | Possible |
|---|---|
| Calendar reading, Shortcuts | Yes |
| Widgets with shared data (App Groups) | Yes by Apple's table. Built. AltStore's code gives the app and the widget a shared group when the file asks for one, which `app-file.yml` takes care of. **Not tried on a real iPhone.** The widget needs a second App ID of the free account's ten |
| Local notifications | Yes, built. The device shows them by itself at set times. The app cannot watch the weather by itself while it is closed. An automation in the Shortcuts app can run "Check my next flight" at set times |
| iCloud sync, push notifications, WeatherKit | No, needs the paid program |

From Apple's table of supported capabilities for iOS, column for a free account, read 2026-12-23.

## Building
| | |
|---|---|
| Windows PC | Smart App Control blocks Swift. Editing, Python checks and Git only |
| Owner's iMac (macOS 15.8.5, Xcode 26.3) | Compiles, tests, photographs and builds the app file with `Tools/imac.sh`. Used first. Not for the widget test |
| GitHub's Macs | Backup. Compile, test, photograph and build the app file, free for a public repository |
| Oldest iOS | 17.0, unchanged |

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
| Siri and the Shortcuts app: "Schedule a flight in Pilot 100i", "Next flight in Pilot 100i" | Built. **Never spoken to on a real iPhone** |
| Calendar: Flight Schedule Pro to Google Calendar to iPhone Calendar to the app | Built and tested with made-up events. **What Flight Schedule Pro really writes in an event is unknown**, and so are its delay and what it does with a canceled reservation. One real event would settle the first |

A flight given to Siri and the same one from the calendar (start within 15 minutes) become one.

## Apple, with a free Apple ID
| Feature | Possible |
|---|---|
| Calendar reading, Shortcuts | Yes |
| Widgets with shared data (App Groups) | Yes by Apple's table, not tried with AltStore |
| Local notifications | Yes |
| iCloud sync, push notifications, WeatherKit | No, needs the paid program |

From Apple's table of supported capabilities for iOS, column for a free account, read 2026-12-23.

## Building
| | |
|---|---|
| Windows PC | Smart App Control blocks Swift. Editing, Python checks and Git only |
| Owner's iMac (macOS 13.7) | Too old for the Xcode this project needs |
| GitHub's Macs | Compile, test, photograph and build the app file, free for a public repository |
| Oldest iOS | 17.0, unchanged |

# Smart FRAT

From the owner's prompt "Flight Outlook 2.1, Automated OU FRAT Integration" (ChatGPT, read 2026-12-24) and their words: open the scheduled flight, see the outlook, let the app fill in the form, then copy it onto the real sheet of paper.

## The real form
Public on OU's student resources page: `risk-management-and-weight-balance.pdf`, two pages, on the site since 2025-11-06, SHA-256 `b4623549d4bc13bfa14823dc86617aab8d5a2d65ccfc499268cbc9d73912bc89`. The back is the FRAT of 15-Oct-2025, the same as in the supplement p. 24, compared row by row. It is paper: no portal, no fillable fields, nothing to send. So the app shows a sheet to copy from.

## Who fills what
| Field | How |
|---|---|
| **Front** Aircraft, date | From the flight |
| Weight and balance table | Calculated. Pilot, passengers and fuel are entered. The Pilot 100i has no baggage station in its POH, so those lines say so |
| Forward and aft limits | From the POH envelope at takeoff weight |
| Personal minimums | From the pilot's own list |
| Altimeter, pressure and density altitude, temperature, wind | Report within an hour of the flight, or forecast. The altimeter is never forecast: on the day of the flight the newest report's is used, with a label (decision 53) |
| Winds aloft 3,000, 6,000, 9,000 ft | Computer forecast by Open-Meteo for the hour of the start, labelled, until the pilot types what the briefing says (decision 54) |
| Cruise power, TAS, RPM | From the cruise calculator |
| Va | VO from the POH, interpolated for weight as the POH allows |
| Airports: wind, runway, takeoff and landing distance, times 1.5, longer than the runway? | Calculated, over 50 ft |
| Passenger and takeoff briefing | Reminder only |
| **Back** Crew | From the flight, to confirm |
| Heat index, flight type, visibility, ceiling, winds, crosswind | Worst in the forecast during the flight, to confirm. No box on the form means no suggestion |
| Day or night | Day is suggested. At night the pilot looks up the moon |
| Hours in type, last 90 days, total time | From the pilot's own entry, to confirm. Older than 14 days: ask again |
| Destination | Familiar only if the pilot marked the airport |
| OU variant aircraft | Only for numbers printed on the form |
| Rest, sleep, health, medicine, alcohol, stressors | Only the pilot, and again on the day of the flight |
| WX stability, maintenance status, NOTAMs and PRF | Only the pilot |
| Signatures, CFI name, PRF number | On paper only |

## Rules
- Nothing is suggested from an airport forecast older than 8 hours, the same limit as in the outlook.
- Every warning that belongs to a number (edge of a POH graph, outside the weight limits, unchecked aircraft record) also stands on the printed and the shared sheet.
- Usual numbers and newer weather: decisions 50 and 51.
- A suggestion counts only once confirmed. If the forecast later says something else, the row asks for another look. Nothing changes silently.
- The score uses the printed points and areas. One 5 is yellow, two are red, whatever the total.
- Personal answers are never copied from another flight, never read out by Siri and never shown in a notification. They are deleted once the flight has an outcome.
- Preparation progress is not readiness to fly.

## Still open
- What the owner's own screenshots show beyond this form
- Whether the instructor wants the distance over 50 ft or the ground roll on the front
- Which box the Pilot 100i takes under "OU variant aircraft". The form names Crimson 1-11, 13, 37-40, 75 and "TAA"

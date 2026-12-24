# Aviation rules in the Flight Outlook

The numbers and their pages are in `Core/Sources/Resources/ou-policy.json`. This page says how they are used. All of it is **unverified** until a second person has compared it with the documents.

## Which weather minimum applies
| Flight | Ceiling, visibility | Source |
|---|---|---|
| Solo pattern | 1,500 ft, 3 SM | Procedures p. 30 |
| Other solo | 2,500 ft, 5 SM | Procedures p. 30 |
| Solo cross-country | 2,500 ft, 10 SM | Procedures p. 30 |
| Dual, except instrument lessons | 1,500 ft, 3 SM | Procedures p. 30 |
| Instrument lesson under VFR | 1,000 ft, 3 SM | 14 CFR 91.155(c), (d) |
| IFR | 600 ft, 2 SM, below that the Chief or Assistant Chief approves | Procedures p. 30 |

Wind with gusts: solo 25 kt, dual 35 kt, spread 15 kt, crosswind the POH's demonstrated value (Procedures p. 31). Heat index over 105 °F and wind chill under 0 °F stop flying (p. 30). Hours p. 42. Personal minimums are added, the strictest decides.

## How the status is found
1. A limit broken by what prevails during the flight: **unfavorable**.
2. Otherwise anything needed that is missing, old or does not reach the flight: **not enough information**.
3. Otherwise a limit broken only by TEMPO or PROB, only in the hour before or after, or nearly reached: **marginal**.
4. Otherwise **favorable**.

Everything found stays in the list, whatever the status.

- "More than 6 SM" does not prove 10 SM, so a solo cross-country stays at "not enough information" until the day's observation.
- Before the TAF reaches the flight, the general forecast can only give marginal hints. It never makes the outlook green or red.
- An observation counts only from an hour before the flight.
- Crosswind is worked out for the runway most into the wind. A variable wind counts as all crosswind.
- A cross-country destination must be on OU's approved list of 1/3/2025.
- Accelerated stalls need 3,000 ft AGL (supplement p. 65) plus 500 ft below clouds. Too little room is marginal, because the rest of the lesson can still be flown.

## This app's own choices, labelled so on screen
Closeness that counts as marginal: 500 ft, 1 SM, 3 kt, 5 °F. The hour before and after the flight. A TAF over 8 hours old is old. Thunder chance from 20%. Thunderstorms, freezing rain, hail and SIGMETs are unfavorable. Snow, wind shear and G-AIRMETs are marginal.

## Conflicts between the documents
They are in `ou-policy.json` under `conflicts` and in the app under More, School rules. Ask an instructor:
1. Dual from midnight to 2 AM: "no operations" (2025, p. 37) or "full stop landing" (2026, p. 42)?
2. Practice area 12 Purcell: out by way of Yankee or to the southeast?
3. First call coming back: Approach or Tower?
4. Areas 19 and 20: "stay west of I-35" does not fit Lexington, east of Highway 77.
5. FRAT: is the Pilot 100i a "TAA"? The form has no boxes for some values, such as a crosswind of 11 to 16 kt.
6. FRAT front: takeoff and landing distance over 50 ft or ground roll?
7. The asterisk at "all flights except Instrument*" has no footnote.

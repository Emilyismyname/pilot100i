# POH data inventory

| | |
|---|---|
| Document | Piper PA-28-181 Piper Pilot POH and FAA Approved AFM, report VB-2960 |
| Issued / revision | November 16, 2020 / Rev. 1 (PR210217), February 17, 2021 |
| Applies to | SN 28020001 and up, with Garmin G3X. Covers both Pilot 100 and Pilot 100i (pages naming each) |
| File | 276 PDF pages, SHA-256 `ae25fc67b49f4a6fa15d309759a4ac14bbdd19e40357875e6dd420fc5b9aacfe` |
| Blank | Serial and registration number: this is a generic copy, not a specific aircraft's POH |

Whether Rev. 1 is still current has not been checked. Only supplement in this copy: AMSAFE seat restraints.

## Performance charts (Section 5)
PDF page = printed page number + 144. Printed examples are the reference cases for digitizing.

| Fig. | Content | Page | Type | Inputs | Fixed conditions | Printed example | State |
|---|---|---|---|---|---|---|---|
| 5-1 | Temperature conversion | 5-11 | graph | | | | not needed |
| 5-3 | Airspeed calibration | 5-12 | graph | KIAS, flaps | 2550 lb | none | to digitize |
| 5-5 | Stall speed | 5-13 | graph | weight, bank, flaps | power off | 2350 lb, 40° bank, flaps up: 56 KIAS | to digitize |
| 5-7 | Takeoff over 50 ft, flaps up | 5-14 | graph | OAT, PA, weight, wind | paved, level, dry, full throttle before brake release | 2000 ft, 23 °C, 2400 lb, 8 kt head: 1907 ft | **digitized** |
| 5-9 | Takeoff over 50 ft, flaps 25° | 5-15 | graph | same | same | same inputs: 1674 ft | **digitized** |
| 5-11 | Takeoff ground roll, flaps up | 5-16 | graph | same | same | same inputs: 1073 ft | **digitized** |
| 5-13 | Takeoff ground roll, flaps 25° | 5-17 | graph | same | same | same inputs: 1071 ft | **digitized** |
| 5-15 | Rate of climb | 5-18 | graph | OAT, PA | 2550 lb, 76 KIAS, flaps up | 4000 ft, 19 °C: 487 ft/min | **digitized** |
| 5-17 | Time, fuel, distance to climb | 5-19 | graph | OAT, PA | 2550 lb, 76 KIAS | 2000 ft 23 °C to 6000 ft 15 °C: 9 min, 2 gal, 12 nm | **digitized** |
| 5-19 | RPM for power at ISA | 5-20 | graph | PA, power | ISA | 65%, 7375 ft: 2487 RPM | used as a test of 5-23 |
| 5-21 | Cruise 55%, 8.2 gal/h | 5-21 | **table** | PA, OAT | 2550 lb, best economy | | **transcribed** |
| 5-23 | Cruise 65%, 9.5 gal/h | 5-22 | **table** | same | same | | **transcribed** |
| 5-25 | Cruise 75%, 11.0 gal/h | 5-23 | **table** | same | same | | **transcribed** |
| 5-27 | Speed power | 5-25 | graph | PA, power | ISA, 2550 lb | 65%, 7375 ft: 117 KTAS | see U1 |
| 5-29, 5-31 | Range, without and with 45 min reserve | 5-26, 5-27 | graph | PA, power | 48 gal, 2550 lb | 65%, 6000 ft: 547 / 472 nm | to digitize |
| 5-33, 5-35 | Endurance, without and with reserve | 5-28, 5-29 | graph | PA, power | same | 65%, 6000 ft: 4.7 / 4.1 h | to digitize |
| 5-37 | Time, fuel, distance to descend | 5-30 | graph | OAT, PA | 2550 lb, 122 KIAS, 2500 RPM | 6000 ft 15 °C to 2500 ft 21 °C: 10 min, 1.9 gal, 20 nm | **digitized** |
| 5-39 | Glide range | 5-31 | graph | PA | 2250 lb, 76 KIAS, no wind | 6000 ft: 11.2 nm | to digitize |
| 5-41 | Landing over 50 ft | 5-32 | graph | OAT, PA, weight, wind | 40° flaps, 66 KIAS, power off, max braking, paved, level, dry | 2500 ft, 21 °C, 2240 lb, 5 kt head: 1290 ft | **digitized** |
| 5-43 | Landing ground roll | 5-33 | graph | same | same | same inputs: 820 ft | **digitized** |

Chart limits seen: takeoff to 8000 ft and ISA-15 to ISA+35. Landing to 7000 ft, ISA-15 to ISA+35 over 50 ft but only ISA+30 for ground roll. Wind to 15 kt head and about 5 kt tail. All performance is unfactored (page 5-1), and extrapolation is not to be used for planning.

## Transcribed from Sections 1, 2, 4 and 6
Weights, seats, fuel, V-speeds, CG limits, station arms, taxi allowance, demonstrated crosswind. Read from page images, since the PDF's text layer scrambles columns.

Climb graphs: to 13,000 ft (rate) and 12,000 ft (time, fuel, distance), ISA-15 to ISA+35, cut off at -25 °C. Descent to 10,000 ft, but its curves end where that line crosses ISA, so a colder 10,000 ft is refused.

## Uncertain or missing
| | Finding | Handling |
|---|---|---|
| U1 | Cruise tables and the Speed Power chart disagree. At 65%, 7375 ft, ISA the chart example says 117 KTAS, the table interpolates to 114.6. The chart says to subtract 3 KTAS without wheel pants. The tables have a stray `**` beside "Knots" in the PDF text with no visible footnote, which may be related | App shows the slower table value with a note. Needs an answer from Piper or an instructor |
| U2 | The POH's own loading example gives a takeoff CG of 88.587 in, a hair forward of the 88.6 in limit. It passes only after rounding to 0.1 in | Shown as a caution |
| U3 | No CG limits above 2550 lb, although ramp weight may be 2558 lb | Ramp CG shown without a verdict |
| U4 | No baggage station, arm, limit or placard anywhere | Baggage cannot be entered |
| U5 | Fig. 6-5 mentions a 2138 lb Utility Category, but the airplane is approved in Normal Category only | Ignored |
| U6 | Climb fuel chart includes start, taxi and takeoff fuel. The weight and balance form also allows 8 lb for taxi | The climb screen subtracts the reading at the airport, as the POH example does, so the allowance (1.23 gal on the graph at sea level) drops out |
| U7 | No corrections for slope, grass, wet or contaminated runways, and no weight correction for climb or cruise | Unsupported, to be stated in the app |
| U8 | Cruise tables print TAS only for the coldest and warmest row at each altitude | Straight line between them, disclosed in the details |
| U9 | Fig. 5-43, landing ground roll, carries a small "Archer III" label | Shown as a note with the result. Ask Piper or an instructor whether it applies to the Pilot 100i |
| U10 | The drawn example lines on Figs. 5-41 and 5-43 fall slightly faster than the printed lines beside them, so the printed answers are 7 to 9 ft shorter than the graph gives | The app follows the printed lines, which is the longer distance |
| M1 | Each aircraft's empty weight, moment and record date | Entered per tail number, no default. For OU's 28 aircraft, copied from Flight Schedule Pro (2026-12-22, `ou-fleet.json`) with a warning until a record date is entered. N460U: listed useful load and empty weight disagree by 1 lb |
| M2 | Which seats and wheel pants each aircraft has | Rear seat is in the profile. Wheel pants wait on U1 |

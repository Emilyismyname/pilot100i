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
| 12 | Nothing that costs money: no paid Apple account, TestFlight or App Store | Owner's decision, 2026-12-22. Corrected 2026-12-23: the iMac is a 2017 model on macOS 13.7, too old for the Xcode this project needs. GitHub builds the app file instead (`app-file.yml`) |
| 13 | Distance graphs are measured from the scan by a script kept in `Tools` | Anyone with the POH can repeat every number |
| 14 | Between altitude lines, distances are interpolated at the same ISA deviation | Makes the whole printed area usable. Same method as cruise |
| 15 | Takeoff and landing below sea level pressure altitude, over 15 kt headwind or under 2,000 lb use the value at the graph's edge, labelled with the limit and the entered value | Owner's decision, 2026-12-22. The real distance should be shorter there, so the edge errs on the long side. Everything else off the graph is still refused |
| 16 | A landing shown to be no longer than the bottom of its graph's scale (1,200 ft over 50 ft, 600 ft ground roll) shows that bottom as "or less" | Owner's decision, 2026-12-22. Common in headwinds. Where the graph does not prove it, the app still refuses |
| 17 | Only notes that are the same on every flight can be put away with "Got it". The dashboard always keeps one line saying the data is unverified | Owner's decision, 2026-12-22. A dismissed warning about one flight could be missed on the next |
| 18 | Climb and descent subtract the graph's reading at the airport from the one at cruise altitude | The POH's own method in Figs. 5-17 and 5-37. Start, taxi and takeoff fuel stays in the weight and balance entry only |
| 19 | A new flight starts with a 45 minute reserve at cruise fuel flow, always labelled as the pilot's choice | Owner's decision, 2026-12-22 |
| 20 | The cruise headwind also slows the climb and descent. A tailwind counts in cruise only | The POH gives those distances without wind. Both choices err toward more fuel |
| 21 | An empty flight fuel burn is taken from the fuel plan. A typed one always wins | One entry less, and the landing weight follows the plan |
| 22 | The safety margin is one entry from 0 to 100% instead of a list of 10, 25 and 50 | Covers the list and any other number with one control |
| 23 | Airports, runways and weather come from one service, aviationweather.gov | Free, U.S. government, no account. It has elevation, variation, runway directions and lengths, and METARs |
| 24 | Another airport empties every value of the old one. A report also empties what it does not contain | An old value next to a new airport would look right and be wrong |
| 25 | Weather changed by hand is never refreshed by itself. A runway heading more than 20° off the runway's number is not used | The pilot's entry wins, and a wrong direction would turn a headwind into a tailwind |
| 26 | No weather from a nearby station when the airport has none | Which station is close enough is the pilot's judgment |
| 27 | The runway length is the whole pavement, said so on screen | The source has no displaced thresholds or declared distances |
| 28 | Saved flights instead of a list of past calculations | Opening one brings back every calculation, worked out anew |
| 29 | °F and hPa for entries only. Weights, fuel, distances and calculation details stay in the POH's units | Fewer conversions to get wrong, and details can be compared with the POH |
| 30 | One switch for five times larger slider steps instead of a step for each field | Exact values are typed anyway |
| 31 | The climb gradient is an average over the whole climb without wind, from the pressure altitudes | Needs no figure the POH does not give. Said on screen not to be for obstacles |
| 32 | No pictures of the POH's graphs in the app | Copyright. Every result names its figure and page |
| 33 | OU's 28 aircraft are offered on the Aircraft page with weights from Flight Schedule Pro, never presented as the aircraft's own record. Useful load, serial numbers and equipment are left out | Owner's request, 2026-12-23. The warning goes once a record date is entered. Some serial numbers and useful loads in the source contradict each other, and the app needs none of them |
| 34 | Siri and the calendar bring flights in. No direct connection to Flight Schedule Pro | Its documentation rules out phone apps. The owner suggested Siri on 2026-12-23 |
| 35 | Five tabs: Today, Flights, Weather, Performance, More. The old dashboard is "Flight summary" under Performance | The master prompt. No calculator changed |
| 36 | A missing forecast is never favorable, and a known violation shows even when other data is missing | The master prompt |
| 37 | Broken only by TEMPO, PROB or in the hour before or after the flight is marginal, not unfavorable | A temporary limit is a reason to talk to the instructor, not a sure no |
| 38 | 17 kt crosswind counts as a limit in the Flight Outlook only | OU makes the POH's demonstrated value its maximum (procedures p. 31). The calculators still call it demonstrated |
| 39 | FRAT: the app suggests only where the form prints a box, and the pilot accepts each one. Answers are deleted once the flight has an outcome | The form has gaps, and the answers are about health and rest |
| 40 | A flight that disappears from the calendar is marked, never deleted. A finished time is not taken as flown | Work on it stays, and only the pilot knows |
| 41 | Weather for scheduled flights refreshes whenever the app opens, at most every 10 minutes | An old outlook is worse than a download. The switch in Settings is for the calculators |
| 42 | A new installation starts in dark mode, and the app also runs on iPad | The master prompt. An existing choice stays |
| 43 | OU's paper form is followed line by line on one screen, front and back, as a sheet to copy from. It says "draft" and is never sent anywhere | The owner's words, 2026-12-24: fill it in, show it cleanly, copy it to paper |
| 44 | A filled-in FRAT row counts only when confirmed. If the facts change later, it asks for another look and changes nothing | The owner's smart FRAT prompt: never alter a reviewed answer silently |
| 45 | Rest, sleep, health, medicine, alcohol, stressors and NOTAMs are never suggested, and count only when answered on the day of the flight | Same prompt. Yesterday's answer says nothing about today |
| 46 | Flight hours are the pilot's own entry and are used for 14 days | Same prompt: never count hours from the schedule. The 14 days are this app's own choice |
| 47 | Distances on the front are over 50 ft. The form does not say which | The longer one errs on the safe side. Also a question for the instructor |
| 48 | A cross-country to an airport that is not on OU's list is unfavorable | Procedures: only approved destinations. The list is from 1/3/2025 |
| 49 | Reminders only after the pilot says yes, and without any answers in them | A lock screen can be read by others |
| 50 | "My usual numbers" fill weight, fuel, taxi fuel, burn, flaps and cruise into a new flight. The sheet then says to compare the fuel with what is on board | One entry instead of many on every flight. They are the pilot's own numbers |
| 51 | Newer weather replaces only what the pilot did not touch. Two days ahead the wind comes from the general forecast | Old weather on the sheet would be wrong, and typed values must win |
| 52 | A takeoff below the lowest printed line of its graph shows the value on that line as "or less", labelled. Landing keeps decision 16 | Owner's decision, 2026-12-27. Before, flaps-up distances were blank below about 20 °C at training weights. A shorter distance stays shorter through the graph, so the real one cannot be longer |
| 53 | On the day of the flight the newest report's altimeter setting is used when none is from within an hour of the start or end. Its time goes with every number that uses it | Owner's decision, 2026-12-27. Otherwise the landing half of the sheet stayed blank until the flight was nearly over |
| 54 | Winds aloft come from Open-Meteo, labelled as a computer forecast to compare with the briefing. Typed values win. Nothing within 1,500 ft of the ground | Owner's decision, 2026-12-27. The official U.S. tables ended on 2026-11-03. Free for private apps without ads or subscriptions, if named (CC BY 4.0) |
| 55 | "Complete my FRAT" by Siri goes through the whole form in the app. The pilot answers the personal rows, one tap each. There is no "all normal" button | Owner's request, 2026-12-28. Answers about rest and health only count when they are thought about |
| 56 | The outlook may stand in a notification and on the Home Screen, answers and score never. Siri reads numbers only together with their warnings, and changes an aircraft or fuel only after a yes | Owner's choice of features, 2026-12-28. The limits are Claude's, in line with 36, 37 and 49 |
| 57 | Automatic checks run through the owner's own automation in Apple's Shortcuts app | The only free way to look at the weather at set times while the app is closed |
| 58 | Takeoff and landing colder than the graph use its coldest temperature, labelled. A landing below the lowest printed line shows the most it can be, like a takeoff (replaces the refusal in 16 and 52) | Owner's decision, 2026-12-28. Every line of the six graphs gets shorter when colder and none cross, so the real distance cannot be longer. Before, all distances were blank below about -2 °C at Norman |
| 59 | The syllabus is the pilot's own PDF, read on the device each time and never saved as text, sent or put in the repository. Only its own words are shown, and missing parts are named | Owner's rules, 2026-12-28. Tests and pictures use a made-up syllabus |
| 60 | The next lesson is suggested after a completed flight, the same one again after any other outcome. The pilot always chooses | Owner's request, 2026-12-28. The second half is Claude's |
| 61 | Build and test on the owner's iMac first, GitHub second | Owner's decision, 2026-12-29, to save time. The iMac now has macOS 15 and Xcode 26.3, which replaces what decision 12 says about it. It is never a GitHub runner, because the repository is public |

Decisions 22 to 32 were made by Claude on 2026-12-23. The owner had asked it to finish the roadmap on its own judgment, and can change any of them. Decisions 35 to 51 were also made by Claude, from the owner's prompts of 2026-12-23 and 24.

## Waiting for the owner
- **B. Cruise speed conflict (U1).** Now: slower table value with a warning.

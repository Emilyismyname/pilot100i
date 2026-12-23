# Changelog

## Unreleased
- OU's 28 Pilot 100i aircraft are listed on the Aircraft page. Tapping one adds it with its empty weight and moment from Flight Schedule Pro. A warning stays with its results until you enter a record date.
- Airport and weather: type a four-letter code to fill in elevation, variation, runways and the current METAR from aviationweather.gov. The report and its age are shown, also on the dashboard. Pull the dashboard down for new weather, or have it refresh when the app opens. Recent airports work without a connection.
- Takeoff and landing: runway left over and percentage used. The safety margin can be any number from 0 to 100%.
- Climb gradient, averaged over the climb in still air.
- Save flights and open them again. Start a new flight with your own margin and reserve.
- Settings: °F and hPa for entries, larger slider steps, dashboard order.
- App icon: a compass ring with a heading arrow. A tailwind is marked on the dashboard too. The keyboard closes when an airport is fetched, and number fields grow with the text size.
- Fuel planning: fuel needed, fuel on landing and above your reserve, trip time, groundspeed, endurance and range. New flights start with a 45 minute reserve. The planned burn fills in weight and balance unless you type your own. Fuel is on the dashboard.
- Climb and descent: time, fuel and distance between the airport and cruise altitude, and rate of climb, from POH Figs. 5-15, 5-17 and 5-37. Also on the dashboard.
- Notes that are the same on every flight have a "Got it" button. They return when the aircraft data changes or preferences are reset. Warnings about the current flight have no button.
- Landing distances below the bottom of the POH graph show "1,200 ft or less" (600 ft for ground roll) instead of refusing.
- Shorter caution labels, and fewer repeats on the dashboard and distance screens.
- Takeoff and landing below sea level pressure altitude, over 15 kt headwind or under 2,000 lb show the distance at the edge of the POH graph, labelled, instead of refusing.
- Takeoff and landing distances from POH Figs. 5-7, 5-9, 5-11, 5-13, 5-41 and 5-43, with an optional own margin and runway length.
- Project foundation: calculation core, first POH dataset, app shell, CI workflow, documentation.

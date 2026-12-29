import XCTest

/// Uses the app like a pilot would and photographs each screen into /tmp/shots on the Mac.
/// The aircraft is the POH's own loading example (Fig. 6-9). Expected results are worked by hand.
@MainActor
final class WalkthroughTests: XCTestCase {
    private let app = XCUIApplication()

    func testWalkthrough() throws {
        app.launch()
        shot("01-first-launch")

        more("Aircraft")
        app.buttons["Add aircraft"].tap()
        app.textFields["Tail number"].tap()
        app.typeText("SAMPLE")
        enter("Basic empty weight, lb", "1582")
        enter("Empty moment, lb-in", "136843")
        shot("02-aircraft-editor")
        app.buttons["Save"].tap()
        shot("03-aircraft-list")

        open("Weight and balance")
        shot("04-weight-empty")
        enter("Pilot, lb", "180")
        enter("Front passenger, lb", "160")
        enter("Usable fuel, gal", "40")
        enter("Taxi fuel, lb", "8")
        enter("Flight fuel burn, gal", "20")
        shot("05-weight-inputs")
        toTop()
        expect("2,154 lb, 86.5 in") // 1582 + 340 + 240 - 8 lb; (136843 + 340 × 80.5 + 232 × 95) / 2154
        expect("2,034 lb") // 20 gal less
        shot("06-weight-result")
        app.swipeUp()
        shot("07-weight-result-more")
        find(app.buttons["Calculation details"]).tap()
        shot("08-details")
        back()
        back()

        open("Cruise performance")
        enter("Pressure altitude, ft", "6000")
        enter("Indicated OAT, °C", "3")
        toTop()
        expect("2,470 RPM") // printed in Fig. 5-23
        expect("The slower one is shown")
        shot("09-cruise")
        app.buttons["Got it"].firstMatch.tap()
        app.buttons["Got it"].firstMatch.tap()
        XCTAssertFalse(app.buttons["Got it"].firstMatch.waitForExistence(timeout: 2), "acknowledged notes must go away")
        shot("09b-cruise-acknowledged")
        app.swipeUp()
        shot("10-cruise-more")
        back()

        open("Wind components")
        enter("Runway heading, °M", "270")
        enter("Wind from, °", "290")
        enter("Variation, east +, west -, °", "-10")
        enter("Wind speed, kt", "20")
        toTop()
        expect("17 kt") // 290° true is 300° magnetic, 30° off: 20 × cos 30° and 20 × sin 30°
        expect("10 kt")
        shot("11-wind")
        back()

        open("Atmosphere")
        enter("Elevation, ft", "1000")
        enter("Altimeter, inHg", "28.8557")
        enter("Temperature, °C", "30")
        toTop()
        expect("2,000 ft") // ICAO table: 28.8557 inHg is 1,000 ft
        shot("12-atmosphere")
        back()

        open("Takeoff")
        expect("Choose takeoff flaps")
        find(app.buttons["Flaps 25°"]).tap()
        toTop()
        expect("789 ft") // 17 kt headwind, the graph ends at 15. Tools/check_maths.py at 15 kt
        expect("1,240 ft")
        expect("Graph stops at 15 kt headwind")
        shot("13-takeoff-edge")
        back()
        summary()
        _ = find(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Graph stops at 15 kt'")).firstMatch)
        expect("Graph stops at 15 kt headwind")
        shot("13b-dashboard-edge")
        open("Takeoff")
        find(app.buttons["Runway and wind"]).tap()
        enter("Runway heading, °M", "90")
        back()
        toTop()
        expect("outside the supported range") // 17 kt tailwind, the graph ends at 5
        shot("13c-takeoff-refused")
        find(app.buttons["Runway and wind"]).tap()
        enter("Runway heading, °M", "270")
        enter("Wind speed, kt", "10")
        back()
        enter("My safety margin, %", "50")
        enter("Runway available, ft", "1500")
        toTop()
        expect("878 ft") // Tools/check_maths.py: 2,000 ft, 30 °C, 2,154 lb, 8.66 kt
        expect("1,360 ft")
        shot("14-takeoff")
        app.swipeUp()
        shot("15-takeoff-more")
        back()

        open("Landing")
        find(app.buttons["Airport and temperature"]).tap()
        enter("Elevation, ft", "1500")
        enter("Altimeter, inHg", "28.8557")
        enter("Temperature, °C", "21")
        back()
        find(app.buttons["Runway and wind"]).tap()
        enter("Runway heading, °M", "360")
        enter("Wind from, °", "360")
        enter("Variation, east +, west -, °", "0")
        enter("Wind speed, kt", "5")
        back()
        toTop()
        expect("755 ft") // Tools/check_maths.py: 2,500 ft, 21 °C, 2,034 lb, 5 kt
        expect("marked Archer III") // not acknowledged, so still there
        shot("16-landing")
        find(app.buttons["Runway and wind"]).tap()
        enter("Wind speed, kt", "15")
        back()
        toTop()
        expect("1,200 ft or less. The graph stops here.") // Tools/check_maths.py: 1,039 ft, below the printed scale
        expect("610 ft")
        shot("16b-landing-below-graph")
        back()

        open("Climb")
        expect("7 min") // Tools/check_maths.py: 2,000 ft 30 °C to 6,000 ft 3 °C is 7.07 min, 1.76 gal, 10.0 nm
        expect("1.8 gal")
        expect("10 nm")
        shot("16c-climb")
        app.swipeUp()
        expect("436 ft/min")
        expect("400 ft/nm") // 4,000 ft in 10.0 nm
        shot("16d-climb-more")
        back()
        open("Descent")
        expect("10 min") // 6,000 ft 3 °C to 2,500 ft 21 °C is 9.72 min, 1.97 gal, 20.3 nm
        expect("2.0 gal")
        expect("20 nm")
        shot("16e-descent")
        back()

        open("Fuel planning")
        expect("Enter trip distance")
        enter("Trip distance, nm", "100")
        enter("Headwind, tailwind -, kt", "10")
        toTop()
        expect("18.8 gal") // Tools/check_maths.py: fuel((2000, 30), (6000, 3), (2500, 21), 65, 100, 10, 45, 40, 8)
        expect("28.3 gal")
        expect("59 min")
        shot("16f-fuel")
        app.swipeUp()
        expect("3 h 12 min")
        expect("332 nm")
        shot("16g-fuel-more")
        back()
        open("Weight and balance")
        enter("Flight fuel burn, gal", XCUIKeyboardKey.delete.rawValue)
        expect("Using 10.4 gal from the fuel plan")
        shot("16h-burn-from-plan")
        toTop()
        shot("16i-weight-from-plan")
        back()

        summary()
        app.navigationBars.buttons["Saved plans"].tap()
        app.buttons["Save this flight"].tap()
        app.buttons["Start a new flight"].tap()
        app.buttons["Start new"].firstMatch.tap()
        shot("16j-flights")
        back()
        expect("Enter pilot weight") // a new flight has nothing filled in

        // The real service. Only what never changes is checked.
        open("Airport and weather")
        app.textFields["Airport code"].tap()
        app.typeText("koun")
        app.buttons["Get airport and weather"].tap()
        XCTAssertTrue(app.buttons["Get again"].waitForExistence(timeout: 30), "no airport data")
        expect("1,181 ft") // the FAA's 1,182 ft, rounded to metres by the service
        shot("16k-airport")
        find(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Runway'")).firstMatch).tap()
        app.buttons["18"].firstMatch.tap()
        expect("5,199 ft, asphalt")
        app.swipeUp()
        expect("Observed")
        shot("16l-runway-weather")
        find(app.buttons["Runway and wind"]).tap()
        shot("16m-wind-from-metar")
        back()
        back()
        summary()
        expect("Runway 18")
        shot("16n-dashboard-weather")
        app.navigationBars.buttons["Saved plans"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'My flight'")).firstMatch.tap()
        app.buttons["Open flight"].firstMatch.tap()
        back()
        expect("2,154 lb")

        open("Aircraft reference")
        shot("17-reference")
        back()
        more("Settings")
        shot("18-settings")
        find(app.buttons["Dashboard order"]).tap()
        shot("18b-dashboard-order")
        back()
        summary()
        toTop()
        expect("not independently verified") // stays here although acknowledged elsewhere
        expect("2,092 lb") // 2,154 lb less 10.35 gal, the burn from the fuel plan
        shot("19-dashboard")
        app.swipeUp()
        shot("20-dashboard-more")
        app.swipeUp()
        expect("28.3 gal")
        shot("20b-dashboard-fuel")

        more("Settings")
        toTop()
        find(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Temperature'")).firstMatch).tap()
        app.buttons["°F"].firstMatch.tap()
        shot("20c-settings-units")
        open("Atmosphere")
        XCTAssertEqual(find(app.textFields["Temperature, °F"]).value as? String, "86") // 30 °C
        shot("20d-fahrenheit")
        back()
        more("Settings")
        toTop()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Appearance'")).firstMatch.tap()
        app.buttons["Dark"].tap()
        app.terminate()
        app.launch()
        summary()
        expect("2,154 lb") // the flight and the dark setting survive a restart
        shot("21-dark-after-restart")
        open("Cruise performance")
        expect("2,470 RPM")
        XCTAssertFalse(app.buttons["Got it"].firstMatch.exists, "acknowledged notes must stay away after a restart")
        back()

        // Typing over old values must replace them. 1582 + 551 + 160 + 288 - 8 = 2573 lb, the maximum is 2550.
        open("Weight and balance")
        enter("Usable fuel, gal", "48")
        enter("Pilot, lb", "551")
        toTop()
        expect("23.0 lb over the maximum")
        shot("22-overweight-dark")
    }

    /// The schedule, the outlook and the risk form with a flight tomorrow. The weather is real, so only what never changes is checked.
    func testAFlightOutlook() throws {
        app.launchEnvironment["TZ"] = "America/Chicago"
        app.launch()
        expect("No flight on the schedule")
        shot("40-today-empty")
        app.buttons["Add a flight"].tap()
        choose("Lesson", "Commercial maneuvers")
        choose("Flight rules", "VFR")
        choose("Crew", "Dual")
        shot("41-new-flight")
        find(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'OU aircraft'")).firstMatch).tap()
        let plane240 = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'OUA15, N240U'")).firstMatch
        XCTAssertTrue(plane240.waitForExistence(timeout: 5))
        shot("41b-choose-aircraft")
        plane240.tap()
        app.buttons["Save"].tap()
        expect("Commercial maneuvers")
        expect("N240U")
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Weather from'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 60), "no weather")
        sleep(5)
        shot("42-today")
        app.swipeUp()
        shot("43-today-prepare")
        toTop()
        find(card).tap()
        expect("Flight Outlook")
        shot("44-outlook")
        find(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'School hours'")).firstMatch).tap()
        shot("45-outlook-more")
        app.swipeUp()
        _ = find(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'NOTAMs'")).firstMatch) // further down in bad weather
        expect("NOTAMs")
        shot("46-outlook-checks")
        back()

        find(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Risk form'")).firstMatch).tap()
        expect("0 of 22 rows done")
        shot("47-frat")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Confirm '")).firstMatch.tap()
        shot("47b-frat-confirm")
        _ = find(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Compare each'")).firstMatch)
        expect("Compare each")
        find(app.buttons.matching(NSPredicate(format: "label ENDSWITH 'are right'")).firstMatch).tap()
        expect("more on the day of the flight")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Answer '")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 3))
        app.buttons["Skip"].tap()
        shot("47c-frat-question")
        app.buttons["Close"].tap()
        find(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Rest in last 24 hours'")).firstMatch).tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '<4 hours'")).firstMatch.tap()
        toTop()
        // One 5 makes it yellow, the form says, and two make it red. Real bad weather can bring the second.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Yellow' OR label CONTAINS 'Red'")).firstMatch.waitForExistence(timeout: 3))
        shot("47d-frat-yellow")
        find(app.buttons["Copy to paper"]).tap()
        app.buttons["Fill in from the forecast"].tap()
        expect("lines are still empty")
        shot("47e-paper-front")
        app.swipeUp()
        shot("47f-paper-front-more")
        app.swipeUp()
        shot("47g-paper-front-end")
        toTop()
        _ = find(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Computer forecast'")).firstMatch)
        expect("Computer forecast")
        shot("47g2-winds-aloft")
        toTop()
        app.segmentedControls.buttons["Back"].tap()
        expect("Points, from top to bottom")
        shot("47h-paper-back")
        _ = find(app.staticTexts["The total appears once every row is answered and current."])
        find(app.buttons["See, print or share both pages"]).tap()
        sleep(2)
        shot("47i-paper-pdf")
        app.swipeUp()
        shot("47j-paper-pdf-back")
        back()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        back()
        find(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Checklist'")).firstMatch).tap()
        app.buttons["Get an official weather briefing"].tap()
        shot("48-checklist")
        back()
        expect("1 of 14")
        find(app.buttons["Maneuver heights"]).tap()
        expect("ft on the altimeter")
        shot("48b-maneuvers")
        back()
        toTop()
        find(app.buttons["Update this flight"]).tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Filled in at'")).firstMatch.waitForExistence(timeout: 60), "says what it filled in")
        shot("48b2-updated")
        // What "Hey Siri, complete my FRAT" opens.
        find(app.buttons["Complete my FRAT"]).tap()
        let option = app.buttons.matching(NSPredicate(format: "label ENDSWITH ' points'")).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 90), "asks the first question")
        shot("48d-run-question")
        for _ in 0..<22 where app.staticTexts["The words and points are the form's own."].waitForExistence(timeout: 2) { option.tap() }
        let right = app.buttons.matching(NSPredicate(format: "label ENDSWITH 'are right'")).firstMatch
        if right.waitForExistence(timeout: 2) { find(right).tap() } // only if the forecast changed since
        expect("more on the day of the flight")
        expect("Front of the sheet")
        shot("48e-run-result")
        app.buttons["Done"].firstMatch.tap()
        toTop()
        find(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Performance,'")).firstMatch).tap()
        shot("48c-performance")
        app.buttons["Flight summary"].firstMatch.tap()
        expect("N240U")
        shot("49-planned-summary")

        open("Weight and balance")
        enter("Pilot, lb", "180")
        enter("Front passenger, lb", "160")
        enter("Usable fuel, gal", "40")
        enter("Taxi fuel, lb", "8")
        enter("Flight fuel burn, gal", "15")
        back()
        open("Takeoff")
        find(app.buttons["Flaps 25°"]).tap()
        back()
        open("Atmosphere")
        enter("Altimeter, inHg", "30.07")
        root("Today")
        find(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Performance,'")).firstMatch).tap()
        find(app.buttons["Make these my usual numbers"]).tap()
        expect("These are my usual numbers")
        shot("49b-usual-numbers")
        back()
        find(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Risk form'")).firstMatch).tap()
        find(app.buttons["Copy to paper"]).tap()
        expect("Compare it with what is really on board")
        shot("49c-paper-filled")
        for number in 1...4 {
            app.swipeUp()
            shot("49d-paper-filled-\(number)")
        }
        find(app.buttons["See, print or share both pages"]).tap()
        sleep(2)
        shot("49e-paper-pdf-filled")

        root("Flights")
        expect("Commercial maneuvers")
        shot("50-flights")
        find(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Calendar connection'")).firstMatch).tap()
        XCTAssertTrue(app.navigationBars["Calendar connection"].waitForExistence(timeout: 5), "the calendar page did not open")
        shot("51-calendar")
        root("Weather")
        shot("52-weather")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'KOUN'")).firstMatch.tap()
        expect("Airport forecast")
        shot("53-station")
        app.swipeUp()
        shot("54-station-more")
        more("Personal minimums")
        shot("55-minimums")
        more("My flight hours")
        enter("Total time, hr", "60")
        expect("Checked")
        shot("55b-hours")
        more("Approved airports")
        expect("Ada")
        shot("55c-airports")
        more("School rules")
        shot("56-rules")
        more("Practice areas")
        shot("57-areas")

        // Leaves nothing behind for the other tests.
        root("Flights")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Commercial maneuvers'")).firstMatch
        showActions(row)
        app.buttons["Remove"].firstMatch.tap()
        app.buttons["Remove flight"].firstMatch.tap()
        expect("Nothing scheduled")
        more("Settings")
        choose("Color", "Crimson")
        shot("58-crimson")
        choose("Color", "Blue")
        find(app.buttons["Reset preferences"]).tap()
        find(app.buttons["Clear current flight"]).tap()
        app.buttons["Clear flight"].firstMatch.tap()
        more("Aircraft")
        let plane = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'N240U'")).firstMatch
        showActions(plane)
        app.buttons["Delete"].firstMatch.tap()
        let delete = app.buttons.matching(identifier: "Delete")
        delete.element(boundBy: delete.count - 1).tap()
    }

    /// Runs after that and goes on from the walkthrough's flight.
    /// With a made-up syllabus in the layout of OU's. The real one never goes to GitHub.
    func testBLessonBrief() throws {
        let file = "/tmp/made-up-syllabus.pdf"
        try madeUpSyllabus().write(to: URL(fileURLWithPath: file))
        app.launchEnvironment["SYLLABUS_PDF"] = file
        app.launch()
        app.buttons["Add a flight"].tap()
        choose("Lesson", "Commercial maneuvers")
        choose("Flight rules", "VFR")
        choose("Crew", "Dual")
        app.buttons["Save"].tap()
        find(app.buttons["Add your syllabus"]).tap()
        app.buttons["Add a syllabus PDF"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '3 lessons found, STAGE X'")).firstMatch.waitForExistence(timeout: 20))
        expect("MADE-UP FLYING (0000)")
        shot("70-syllabus")
        app.buttons["Add a syllabus PDF"].tap()
        expect("already in the app")
        app.alerts.buttons["OK"].tap()
        back()
        expect("Suggested next")
        shot("71-lesson-suggested")
        openLessons()
        expect("STAGE X FLIGHT LESSON 2 SOLO-LOCAL, page 3")
        shot("72-lesson-list")
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'STAGE X FLIGHT LESSON 1'")).firstMatch.tap()
        find(app.buttons["Lesson brief"]).tap()
        expect("Fold a paper airplane")
        expect("first exactly, then quickly.") // the wrapped line is put together again
        expect("Sharp creases")
        shot("73-brief")
        app.swipeUp()
        expect("within one finger's width.")
        expect("No notes yet")
        shot("74-brief-more")
        find(app.buttons["See syllabus page 2"]).tap()
        sleep(2)
        shot("75-syllabus-page")
        back()
        back()
        openLessons()
        find(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'STAGE X FLIGHT LESSON 3'")).firstMatch).tap()
        find(app.buttons["Lesson brief"]).tap()
        expect("Runs on to the next page") // the page after it has no heading
        _ = find(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Not found under this heading'")).firstMatch)
        expect("Not found under this heading")
        shot("76-brief-missing")
        app.terminate()
        app.launch()
        find(app.buttons["Lesson brief"]).tap()
        expect("STAGE X FLIGHT LESSON 3") // kept after a restart
        more("My syllabus")
        showActions(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '3 lessons found'")).firstMatch)
        app.buttons["Remove"].firstMatch.tap()
        app.buttons["Remove syllabus"].firstMatch.tap()
        root("Today")
        find(app.buttons["Lesson brief"]).tap()
        expect("is not in the app any more")
        root("Flights")
        showActions(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Commercial maneuvers'")).firstMatch)
        app.buttons["Remove"].firstMatch.tap()
        app.buttons["Remove flight"].firstMatch.tap()
    }

    private func openLessons() {
        find(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Lesson' OR label BEGINSWITH 'Lesson,'")).firstMatch).tap()
    }

    private func madeUpSyllabus() -> Data {
        let page = CGRect(x: 0, y: 0, width: 792, height: 612), line = String(repeating: "_", count: 60)
        let pages: [(left: [String], right: [String])] = [
            (["MADE-UP FLYING (0000)", "FLIGHT TRAINING SYLLABUS 2026-JAN-01"], []),
            (["Dual  Solo  Pre  GI", "1.0  0.5", "STAGE X FLIGHT LESSON 1 DUAL-LOCAL", "LESSON OBJECTIVE:", "Fold a paper airplane and fly it across the room,", "first exactly, then quickly.", "CONTENT:", "Lesson Review", "    Sharp creases", "    Smooth throws"],
             ["COMPLETION STANDARDS:", "The paper airplane lands on the table", "within one finger's width.", "INSTRUCTOR NOTES:", line, line]),
            (["STAGE X FLIGHT LESSON 2 SOLO-LOCAL", "LESSON OBJECTIVE:", "Fly it alone.", "CONTENT:", "Longer throws"], ["COMPLETION STANDARDS:", "It comes back."]),
            (["STAGE X FLIGHT LESSON 3 QUIZ", "LESSON OBJECTIVE: Tell how it was folded.", "CONTENT:", "Paper sizes"], []),
            (["Runs on to the next page"], []),
        ]
        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            for content in pages {
                context.beginPage()
                for (x, lines) in [(40.0, content.left), (420.0, content.right)] {
                    for (row, text) in lines.enumerated() { (text as NSString).draw(at: CGPoint(x: x, y: 40 + Double(row) * 18), withAttributes: [.font: UIFont.systemFont(ofSize: 11)]) }
                }
            }
        }
    }

    /// Puts the widget on the simulator's Home Screen.
    func testXWidget() throws {
        app.launch()
        if app.buttons["Add a flight"].waitForExistence(timeout: 5) { // there already if the test before stopped halfway
            app.buttons["Add a flight"].tap()
            choose("Lesson", "Commercial maneuvers")
            choose("Flight rules", "VFR")
            choose("Crew", "Dual")
            app.buttons["Save"].tap()
        }
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Weather from'")).firstMatch.waitForExistence(timeout: 60), "no weather")
        sleep(5)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        sleep(2)
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).press(forDuration: 2)
        if home.buttons["Edit"].waitForExistence(timeout: 5) { home.buttons["Edit"].tap() }
        shot("60-home-edit")
        let add = home.buttons["Add Widget"].firstMatch
        if add.waitForExistence(timeout: 5) { add.tap() }
        let search = home.searchFields.firstMatch
        if search.waitForExistence(timeout: 10) { search.tap(); home.typeText("Pilot") }
        sleep(2)
        shot("61-widget-search")
        let found = home.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Pilot 100i'")).allElementsBoundByIndex.last { $0.isHittable }
        found?.tap()
        sleep(3)
        shot("62-widget-gallery")
        let place = home.buttons.matching(NSPredicate(format: "label ENDSWITH 'Add Widget'")).firstMatch
        if place.waitForExistence(timeout: 5) { place.tap() }
        sleep(2)
        if home.buttons["Done"].exists { home.buttons["Done"].tap() }
        sleep(4)
        shot("63-widget")
        XCTAssertTrue(home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Commercial maneuvers'")).firstMatch.waitForExistence(timeout: 10), "the widget shows the flight")
        app.activate()
        root("Flights")
        showActions(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Commercial maneuvers'")).firstMatch)
        app.buttons["Remove"].firstMatch.tap()
        app.buttons["Remove flight"].firstMatch.tap()
        more("Settings")
        find(app.buttons["Siri and automatic checks"]).tap()
        expect("Complete my FRAT")
        shot("64-siri-help")
    }

    func testYSlidersAircraftAndPreferences() throws {
        app.launch()
        open("Weight and balance")
        enter("Usable fuel, gal", "40")
        enter("Pilot, lb", "180")
        back()

        open("Takeoff")
        find(app.buttons["Runway and wind"]).tap()
        enter("Runway heading, °M", "90")
        enter("Wind speed, kt", "5")
        enter("Gust, kt", "20")
        toTop()
        expect("Tailwind")
        expect("Gust Tailwind")
        shot("23-gust-tailwind")
        let slider = find(app.sliders["Wind speed"])
        slider.adjust(toNormalizedSliderPosition: 0.6)
        var typed: Double { Double(find(app.textFields["Wind speed, kt"]).value as? String ?? "") ?? -1 }
        if abs(typed - 30) > 3 { slider.adjust(toNormalizedSliderPosition: 0.6) } // the simulated finger sometimes stops short
        XCTAssertEqual(typed, 30, accuracy: 3, "the field must follow the slider")
        shot("23b-slider")
        enter("Wind speed, kt", "5")
        back()
        toTop()
        find(app.buttons["Flaps up"]).tap()
        toTop()
        expect("1,196 ft") // Tools/check_maths.py: flaps up, 2,000 ft, 30 °C, 2,154 lb, 4.33 kt tailwind
        expect("2,007 ft")
        shot("24-flaps-up-tailwind")
        find(app.buttons["Airport and temperature"]).tap()
        enter("Temperature, °F", "25") // the walkthrough left it in °F. -3.9 °C
        back()
        toTop()
        // Off Fig. 5-7 by hand: about 1,953 ft at 2,550 lb is below the lowest line, which is at 1,247 ft at 2,154 lb. 4.33 kt tailwind makes that 1,468 ft.
        expect("1,468 ft or less")
        shot("24b-takeoff-or-less")
        back()

        more("Aircraft")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'SAMPLE'")).firstMatch
        row.press(forDuration: 1.2)
        app.buttons["Duplicate"].firstMatch.tap()
        let copy = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'SAMPLE copy'")).firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 3))
        showActions(copy)
        app.buttons["Edit"].firstMatch.tap()
        enter("Basic empty weight, lb", "1600")
        shot("25-edit-aircraft")
        app.buttons["Save"].tap()
        XCTAssertTrue(copy.waitForExistence(timeout: 3))
        showActions(copy)
        app.buttons["Delete"].firstMatch.tap()
        shot("25b-delete-aircraft")
        let delete = app.buttons.matching(identifier: "Delete") // the last one is in the question
        delete.element(boundBy: delete.count - 1).tap()
        XCTAssertTrue(copy.waitForNonExistence(timeout: 3), "the copy must be gone")
        XCTAssertTrue(row.exists, "the original must stay")
        find(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'N240U'")).firstMatch).tap()
        toTop()
        shot("25c-fleet")
        open("Weight and balance")
        _ = find(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'from Flight Schedule Pro'")).firstMatch)
        expect("from Flight Schedule Pro")
        shot("25d-fleet-weight")
        back()
        more("Aircraft")
        toTop()
        row.tap()

        more("Settings")
        find(app.buttons["Dashboard order"]).tap()
        let handleX = app.frame.width * 0.89, corner = app.coordinate(withNormalizedOffset: .zero)
        let fuel = app.staticTexts["Fuel"].firstMatch.frame.midY, aircraft = app.staticTexts["Aircraft"].firstMatch.frame.midY
        corner.withOffset(CGVector(dx: handleX, dy: fuel)).press(forDuration: 0.8, thenDragTo: corner.withOffset(CGVector(dx: handleX, dy: aircraft - 10)))
        XCTAssertLessThan(app.staticTexts["Fuel"].firstMatch.frame.midY, app.staticTexts["Departure"].firstMatch.frame.midY, "Fuel must have moved up")
        shot("26-order-changed")
        back()
        summary()
        toTop()
        expect("Usable fuel on board") // the fuel section, now near the top
        shot("26b-dashboard-reordered")
        more("Settings")
        toTop()
        find(app.buttons["Reset preferences"]).tap()
        open("Cruise performance")
        XCTAssertTrue(app.buttons["Got it"].firstMatch.waitForExistence(timeout: 3), "a reset brings notes back")
        shot("27-notes-back")
    }

    /// Runs last (tests go by name) and uses the flight the walkthrough left behind.
    func testZLargeTextAndAccessibility() throws {
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        try audit("29-today")
        summary()
        try audit("30-dashboard")
        for (number, name) in ["Takeoff", "Fuel planning", "Wind components", "Weight and balance", "Airport and weather"].enumerated() {
            open(name)
            try audit("\(31 + number)-\(name)")
            back()
        }
        more("Settings")
        try audit("36-settings")
    }

    /// Lists what Apple's own accessibility check finds in the log, without failing.
    private func audit(_ name: String) throws {
        sleep(1) // until the screen has stopped moving
        shot("\(name)-large")
        try app.performAccessibilityAudit { issue in
            print("AUDIT \(name): \(issue.compactDescription) [\(issue.element?.label ?? "")]")
            return true
        }
    }

    override func setUp() { continueAfterFailure = true }

    private func tab(_ name: String) { app.tabBars.buttons[name].tap() }
    private func back() { app.navigationBars.buttons.element(boundBy: 0).tap() }
    private func toTop() { for _ in 0..<3 { app.swipeDown(velocity: .fast) } }

    /// To the tab's first screen, whatever was open in it.
    private func root(_ name: String) {
        tab(name)
        for _ in 0..<4 where !app.navigationBars[name].exists { back() }
    }

    private func open(_ calculator: String) {
        root("Performance")
        find(app.buttons[calculator]).tap()
    }

    private func summary() { open("Flight summary") }

    private func more(_ screen: String) {
        root("More")
        find(app.buttons[screen]).tap()
    }

    private func choose(_ picker: String, _ option: String) {
        let menu = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", picker)).firstMatch, choice = app.buttons[option].firstMatch
        find(menu).tap()
        if !choice.waitForExistence(timeout: 5) { menu.tap() } // a busy Mac sometimes misses the first tap
        _ = choice.waitForExistence(timeout: 5)
        choice.tap()
    }

    private func find(_ element: XCUIElement) -> XCUIElement {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        return element
    }

    /// A short swipe. A full one sets off the first action.
    private func showActions(_ row: XCUIElement) {
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).press(forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)))
    }

    private func enter(_ field: String, _ text: String) {
        find(app.textFields[field]).tap()
        app.typeText(text)
        app.buttons["Done"].firstMatch.tap()
    }

    private func expect(_ text: String, line: UInt = #line) {
        let match = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 3), "\"\(text)\" is not on screen", line: line)
    }

    private func shot(_ name: String) {
        let folder = URL(fileURLWithPath: "/tmp/shots")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
        } catch { XCTFail("Could not save \(name): \(error)") }
    }
}

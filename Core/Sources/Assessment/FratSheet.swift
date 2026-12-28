import Foundation

/// The front of the school's form, "Single engine performance", ready to copy down. Line by line in the order of the paper.
public struct FratSheet: Equatable, Sendable {
    public struct Line: Hashable, Sendable {
        public let label: String
        /// Nil when it cannot be filled in. `note` then says what is missing.
        public let value: String?
        public let note: String?
    }
    public struct Load: Hashable, Sendable { public let label, weight, arm, moment: String }
    public struct Block: Hashable, Sendable {
        public let title: String
        /// In a few words, for "Needs winds aloft".
        public let name: String
        public let lines: [Line]
    }

    public let loads: [Load]
    /// Why the table is empty.
    public let loadProblem: String?
    public let isWithinLimits: Bool?
    public let blocks: [Block]
    /// Belong to the numbers above and go wherever they go, also on paper.
    public let warnings: [String]
    public var missing: Int { (loadProblem == nil ? 0 : 1) + blocks.flatMap(\.lines).filter { $0.value == nil }.count }

    /// The parts that still have empty lines.
    public var needs: [String] {
        (loadProblem == nil ? [] : ["weights"]) + blocks.filter { $0.lines.contains { $0.value == nil } }.map(\.name).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    /// Uses the calculators' entries, which must belong to this flight.
    public static func front(_ flight: PlannedFlight, state: AppState, dataset: AircraftDataset, fleet: Fleet?, zone: TimeZone) throws -> FratSheet {
        guard state.session.plannedFlightID == flight.id else { throw PerformanceError.missingData("The calculators are not filled in for this flight yet.") }
        let session = state.session
        func line(_ label: String, _ note: String? = nil, _ value: () throws -> String) -> Line {
            do { return Line(label: label, value: try value(), note: note) } catch { return Line(label: label, value: nil, note: error.localizedDescription) }
        }
        func entered(_ label: String, _ value: Double?, _ unit: String, _ hint: String, _ note: String? = nil) -> Line {
            Line(label: label, value: value.map { "\(whole($0)) \(unit)" }, note: value == nil ? hint : note)
        }
        let format = DateFormatter()
        (format.locale, format.timeZone, format.dateFormat) = (Locale(identifier: "en_US_POSIX"), zone, "MM/dd/yyyy")
        let plane = fleet?.aircraft.first { $0.tailNumber == flight.tailNumber }
        var blocks = [Block(title: "Top", name: "aircraft", lines: [
            Line(label: "Aircraft", value: flight.tailNumber.map { [plane?.number, $0].compactMap { $0 }.joined(separator: " / ") }, note: flight.tailNumber == nil ? "Enter the tail number in the flight." : nil),
            Line(label: "Date", value: format.string(from: flight.start), note: nil)])]

        var loads: [Load] = [], loadProblem: String?, isWithinLimits: Bool?, warnings: [String] = []
        var takeoff, landing: LoadPoint?
        do {
            guard let profile = state.selectedProfile, profile.tailNumber == flight.tailNumber else { throw PerformanceError.missingData("Select this flight's aircraft.") }
            let loading = try state.loading(dataset), result = try WeightAndBalance.evaluate(dataset, profile: profile, loading: loading)
            guard let empty = profile.emptyWeightLb, let emptyMoment = profile.emptyMomentLbIn else { throw PerformanceError.missingData("Enter the aircraft's empty weight and moment.") }
            func row(_ label: String, _ weight: Double, _ moment: Double) -> Load {
                Load(label: label, weight: whole(weight), arm: weight == 0 ? "" : tenth(moment / weight), moment: whole(moment))
            }
            let stations = dataset.loading, front = loading.frontSeatsLb, rear = loading.rearSeatLb, fuel = loading.fuelGal * stations.fuelLbPerGal
            loads = [row("Basic empty weight", empty, emptyMoment), row("Pilot & front pass", front, front * stations.frontSeatArmIn), row("Rear passengers", rear, rear * stations.rearSeatArmIn),
                     Load(label: "Baggage area 1", weight: "None", arm: "", moment: ""), Load(label: "Baggage area 2", weight: "None", arm: "", moment: ""),
                     row("Zero fuel weight", empty + front + rear, emptyMoment + front * stations.frontSeatArmIn + rear * stations.rearSeatArmIn),
                     row("Fuel", fuel, fuel * stations.fuelArmIn), row("Ramp weight", result.ramp.weightLb, result.ramp.momentLbIn),
                     row("(Taxi & take off)", 0 - loading.taxiFuelLb, 0 - loading.taxiFuelLb * stations.fuelArmIn), row("Take off weight", result.takeoff.weightLb, result.takeoff.momentLbIn)]
            if let forward = try dataset.envelope.forwardLimitIn(atLb: result.takeoff.weightLb) {
                let aft = dataset.envelope.aftLimitIn, weight = result.takeoff.weightLb
                loads.append(Load(label: "Fwd & aft limits", weight: "", arm: "\(tenth(forward)) to \(tenth(aft))", moment: "\(whole(forward * weight)) to \(whole(aft * weight))"))
            }
            isWithinLimits = result.rampStatus.isAcceptable && result.takeoffStatus.isAcceptable && result.landingStatus.isAcceptable && result.burnExcursion == nil
            if isWithinLimits == false { warnings.append("Weight and balance is outside the limits.") }
            warnings += result.trace.warnings
            (takeoff, landing) = (result.takeoff, result.landing)
        } catch { loadProblem = error.localizedDescription }

        let own = MinimumsProfile.of(flight).flatMap { state.minimums?[$0.rawValue] }, hint = "Set it under More, Personal minimums."
        blocks.append(Block(title: "Personal minimums", name: "personal minimums", lines: [
            entered("Head wind", own?.windKt, "kt", hint, "Your limit for wind with gusts."), entered("X-wind", own?.crosswindKt, "kt", hint), entered("Ceiling", own?.ceilingFt, "ft", hint),
            Line(label: "Visibility", value: own?.visibilitySM.map { "\($0.formatted()) SM" }, note: own?.visibilitySM == nil ? hint : nil)]))

        let here = session.departure
        let kind = here.metar == nil && here.oatC != nil ? "Forecast" : nil
        blocks.append(Block(title: here.identifier.isEmpty ? "Conditions" : "Conditions at \(here.identifier)", name: "weather", lines: [
            Line(label: "Alt set", value: here.altimeterInHg.map { String(format: "%.2f inHg", $0) }, note: here.altimeterInHg == nil ? "Never forecast. Take it from the ATIS or a report." : here.altimeterNote),
            line("Surface wind", kind) { try wind(here) }, line("Pressure alt") { "\(whole(try here.pressureAltitudeFt())) ft" },
            line("Headwind") { try headwind(here) }, line("Temperature", kind) {
                guard let oat = here.oatC else { throw PerformanceError.missingData("Enter temperature.") }
                return "\(whole(oat)) °C"
            },
            line("X-wind") { "\(whole(abs(try here.windComponents().crosswindKt))) kt" }, line("Density alt") {
                guard let oat = here.oatC else { throw PerformanceError.missingData("Enter temperature.") }
                return "\(whole(try Atmosphere.densityAltitude(pressureAltitudeFt: here.pressureAltitudeFt(), oatC: oat))) ft"
            }]))

        blocks.append(Block(title: "Wind and temp aloft", name: "winds aloft", lines: WindsAloft.levels.map { level -> Line in
            guard let wind = flight.windAloft(level) else { return Line(label: level, value: nil, note: "Look it up in your briefing and type it in.") }
            return Line(label: level, value: wind.text, note: wind.isForecast ? "Computer forecast. Compare with your briefing." : nil)
        }))
        if WindsAloft.levels.contains(where: { flight.windAloft($0)?.isForecast == true }) {
            warnings.append("Winds aloft are a computer forecast by Open-Meteo, not an official one. Compare them with your briefing.")
        }

        let cruise = Result { () throws -> CruiseResult in
            guard let altitude = session.cruiseAltitudeFt, let oat = session.cruiseOATC else { throw PerformanceError.missingData("Enter cruise altitude and temperature.") }
            return try Cruise.performance(dataset, percentPower: session.cruisePower, pressureAltitudeFt: altitude, oatC: oat)
        }
        blocks.append(Block(title: "Cruise", name: "cruise", lines: [
            line("%BHP") { "\(try cruise.get().percentPower)" }, line("TAS") { "\(whole(try cruise.get().tasKt)) kt" }, line("RPM") { whole(try cruise.get().rpm) },
            line("Va", "VO at takeoff weight, POH p. \(dataset.maneuveringSpeed.source.page)") {
                guard let takeoff else { throw PerformanceError.missingData("Needs the takeoff weight.") }
                return "\(whole(try dataset.maneuveringSpeed.kias(atLb: takeoff.weightLb).rounded(.down))) KIAS"
            }]))

        // Both ends, each with takeoff and landing. The burn is settled first, so it stays the same for both.
        // Back at the same airport the weather may have changed, which makes it a second block.
        var both = state
        both.session.flightBurnGal = try? state.loading(dataset).flightBurnGal
        let isSamePlace = session.destination.identifier == session.departure.identifier
        for (name, airport) in session.destination == session.departure ? [("departure", session.departure)] : [("departure", session.departure), ("arrival", session.destination)] {
            (both.session.departure, both.session.destination) = (airport, airport)
            let title = airport.identifier.isEmpty ? "the \(name)" : airport.identifier + (isSamePlace && session.destination != session.departure ? ", \(name)" : "")
            func distance(_ label: String, _ phase: AircraftDataset.Phase) -> [Line] {
                let result = Result { try Distance.forFlight(dataset, both, phase, over50Ft: true) }
                let weight = (phase == .takeoff ? takeoff : landing).map { " at \(whole($0.weightLb)) lb" } ?? ""
                let edges = (try? result.get())?.trace.warnings.filter { $0 != airport.altimeterNote } ?? [], notes = ["Over 50 ft\(weight)."] + edges
                warnings += edges.map { "\(label), \(title): \($0)" }
                return [line(label, notes.joined(separator: " ")) { "\(whole(try result.get().distanceFt)) ft" },
                        line("x 1.5") { "\(whole(try result.get().withMargin(percent: 50))) ft" },
                        line("Gt rwy lngth?") {
                            guard let runway = airport.runwayLengthFt else { throw PerformanceError.missingData("Choose a runway.") }
                            return try result.get().withMargin(percent: 50) > runway ? "Y, longer than the runway" : "N"
                        }]
            }
            if let note = airport.altimeterNote.map({ "\(airport.identifier): \($0)" }), !warnings.contains(note) { warnings.append(note) }
            blocks.append(Block(title: "Airport of intended use: \(title)", name: "distances", lines: [
                line("Hd wnd", airport.runwayName.map { "Runway \($0)" }) { try headwind(airport) }, line("X-wnd") { "\(whole(abs(try airport.windComponents().crosswindKt))) kt" },
                Line(label: "Rwy lngth", value: airport.runwayLengthFt.map { "\(whole($0)) ft" }, note: airport.runwayLengthFt == nil ? "Choose a runway." : nil)]
                + distance("T/O dist", .takeoff) + distance("Lndg dist", .landing)))
        }
        return FratSheet(loads: loads, loadProblem: loadProblem, isWithinLimits: isWithinLimits, blocks: blocks, warnings: warnings)
    }

    private static func headwind(_ airport: AirportConditions) throws -> String {
        let knots = try airport.windComponents().headwindKt
        return knots < -0.5 ? "\(whole(-knots)) kt TAILWIND" : "\(whole(abs(knots))) kt"
    }

    private static func wind(_ airport: AirportConditions) throws -> String {
        guard let speed = airport.windSpeedKt else { throw PerformanceError.missingData("Enter the wind.") }
        if speed == 0 { return "Calm" }
        return "\(airport.windFromDeg.map { String(format: "%03.0f°", $0) } ?? "Variable") at \(whole(speed))\(airport.gustKt.map { " G\(whole($0))" } ?? "") kt"
    }

    static func whole(_ value: Double) -> String { value.rounded().formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "en_US"))) }
    private static func tenth(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en_US"))) }

    /// Plain text to share or print.
    public static func text(_ front: FratSheet?, _ draft: Frat.Draft, flight: PlannedFlight) -> String {
        var lines = ["DRAFT to copy from. Not the official form.", "\(flight.name), \(flight.start.formatted(date: .abbreviated, time: .shortened))", "", "FRONT"]
        if let front {
            lines += front.loads.map { "\($0.label): \([$0.weight, $0.arm, $0.moment].filter { !$0.isEmpty }.joined(separator: " | "))" }
            if let problem = front.loadProblem { lines.append("Weight and balance: \(problem)") }
            if !front.warnings.isEmpty { lines += ["", "WARNINGS"] + front.warnings }
            for block in front.blocks { lines += ["", block.title.uppercased()] + block.lines.map { "\($0.label): \($0.value ?? "____")" } }
        } else { lines.append("Not filled in yet.") }
        lines += ["", "BACK"] + draft.entries.map { entry in "\(entry.row.title): \(entry.status == .done ? entry.answer.map { "\($0.points) (\($0.text))" } ?? "____" : "____")" }
        lines += ["TOTAL: \(draft.isComplete ? "\(draft.score.total)" : "____")"]
        return lines.joined(separator: "\n")
    }
}

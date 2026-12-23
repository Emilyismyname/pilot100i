import XCTest
@testable import PerformanceCore

/// Answers saved from aviationweather.gov on 2026-12-23. Fields this app does not use were left out.
final class WeatherTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_798_008_300)

    private func airport(_ json: String) throws -> Airport? { try AviationWeather.airport(from: Data(json.utf8), retrieved: now) }
    private func metar(_ json: String) throws -> Metar? { try AviationWeather.metar(from: Data(json.utf8)) }

    private let norman = #"[{"icaoId":"KOUN","name":"NORMAN/UNIVERSITY OF OKLAHOMA WESTHEIMER ","source":"FAA","elev":360,"magdec":"03E","runways":[{"id":"03/21","dimension":"4748x100","surface":"A","alignment":36},{"id":"18/36","dimension":"5199x100","surface":"A","alignment":180}]}]"#
    private let normanMetar = #"[{"icaoId":"KOUN","obsTime":1798007700,"temp":7.6,"dewp":6.5,"wdir":300,"wspd":11,"visib":"10+","altim":998.4,"rawOb":"METAR KOUN 230635Z AUTO 30011KT 10SM OVC007 08/07 A2948 RMK AO2 T00760065"}]"#

    func testAirport() throws {
        let place = try XCTUnwrap(airport(norman))
        XCTAssertEqual(place.elevationFt, 1_182, accuracy: 2) // field elevation on the FAA chart
        XCTAssertEqual(place.variationEastDeg, 3)
        XCTAssertEqual(place.runways.map(\.name), ["03", "21", "18", "36"])
        XCTAssertEqual(place.runways.map(\.magneticDeg), [33, 213, 177, 357]) // true less 3° east
        XCTAssertEqual(place.runways.map(\.lengthFt), [4_748, 4_748, 5_199, 5_199])
        XCTAssertEqual(place.runways[0].surface, "Asphalt")
    }

    func testWestVariationMissingHeadingAndHelipad() throws {
        let west = try XCTUnwrap(airport(#"[{"icaoId":"KJFK","name":"NEW YORK","source":"FAA","elev":4,"magdec":"13W","runways":[{"id":"04L/22R","dimension":"12079x200","surface":"C","alignment":31}]}]"#))
        XCTAssertEqual(west.runways.map(\.magneticDeg), [44, 224])
        let austin = try XCTUnwrap(airport(#"[{"icaoId":"KEDC","name":"AUSTIN","source":"FAA","elev":189,"magdec":"05E","runways":[{"id":"13/31","dimension":"6025x100","surface":"A","alignment":null},{"id":"16/34","dimension":"1550x25","surface":"A","alignment":166},{"id":"H1","dimension":"50x50","surface":"C","alignment":null}]}]"#))
        XCTAssertEqual(austin.runways.map(\.magneticDeg), [nil, nil, 161, 341])
        // A heading that does not fit the runway's number is not passed on.
        let wrong = try XCTUnwrap(airport(#"[{"icaoId":"KXXX","name":"X","elev":0,"magdec":"05E","runways":[{"id":"09/27","dimension":"3000x50","surface":"Z","alignment":0}]}]"#))
        XCTAssertEqual(wrong.runways.map(\.magneticDeg), [nil, nil])
        let noVariation = try XCTUnwrap(airport(#"[{"icaoId":"KXXX","name":"X","elev":0,"magdec":null,"runways":null}]"#))
        XCTAssertNil(noVariation.variationEastDeg)
        XCTAssertEqual(noVariation.runways, [])
    }

    func testMetar() throws {
        let report = try XCTUnwrap(metar(normanMetar))
        XCTAssertEqual(report.altimeterInHg, 29.48) // A2948
        XCTAssertEqual(report.tempC, 7.6)
        XCTAssertNil(report.gustKt)
        XCTAssertEqual(report.observed, ISO8601DateFormatter().date(from: "2026-12-23T06:35:00Z"))
        XCTAssertFalse(report.isOld(at: now))
        XCTAssertTrue(report.isOld(at: now.addingTimeInterval(3_660)))
    }

    func testVariableWindAndMissingValuesStayEmpty() throws {
        let variable = try XCTUnwrap(metar(#"[{"icaoId":"KUNV","obsTime":1798007700,"temp":4,"wdir":"VRB","wspd":3,"altim":1021.8,"rawOb":"METAR KUNV 230635Z AUTO VRB03KT 10SM CLR 04/M03 A3017 RMK AO2"}]"#))
        XCTAssertTrue(variable.windIsVariable)
        XCTAssertNil(variable.windFromDeg)
        XCTAssertEqual(variable.altimeterInHg, 30.17)
        let bare = try XCTUnwrap(metar(#"[{"icaoId":"KMLP","obsTime":1798005180,"temp":null,"altim":null,"rawOb":"METAR KMLP"}]"#))
        var conditions = AirportConditions()
        conditions.oatC = 20
        conditions.altimeterInHg = 30
        conditions.windSpeedKt = 5
        conditions.use(bare)
        XCTAssertNil(conditions.oatC)
        XCTAssertNil(conditions.altimeterInHg)
        XCTAssertNil(conditions.windSpeedKt)
        XCTAssertThrowsError(try conditions.windComponents())
    }

    func testUnknownAndUnreadable() throws {
        XCTAssertNil(try airport(""))
        XCTAssertNil(try airport("[]"))
        XCTAssertNil(try metar(""))
        XCTAssertThrowsError(try metar("<html>"))
        XCTAssertThrowsError(try metar(#"[{"icaoId":"KOUN"}]"#))
        for code in ["", "OUN", "KOUNX", "K&id", "KÖUN"] { XCTAssertThrowsError(try AviationWeather.metarURL(code), code) }
        XCTAssertEqual(try AviationWeather.metarURL(" koun ").absoluteString, "https://aviationweather.gov/api/data/metar?ids=KOUN&format=json")
    }

    func testFillingInConditions() throws {
        let place = try XCTUnwrap(airport(norman)), report = try XCTUnwrap(metar(normanMetar))
        var conditions = AirportConditions()
        conditions.oatC = 35 // belongs to some other airport
        conditions.gustKt = 30
        conditions.use(place)
        XCTAssertNil(conditions.oatC)
        XCTAssertNil(conditions.runway)
        conditions.use(report)
        conditions.use(place.runways[3])
        XCTAssertEqual(conditions.runway?.name, "36")
        XCTAssertNil(conditions.gustKt)
        // 300° true against runway 36's 360° true: 60° off to the left. 11 × cos 60° and 11 × sin 60°.
        XCTAssertEqual(try conditions.windComponents().headwindKt, 5.5, accuracy: 0.01)
        XCTAssertEqual(try conditions.windComponents().crosswindKt, -9.53, accuracy: 0.01)
        XCTAssertTrue(conditions.weatherIsFromMetar)
        conditions.use(place) // the same airport again keeps the runway and the weather
        XCTAssertEqual(conditions.runway?.name, "36")
        XCTAssertTrue(conditions.weatherIsFromMetar)
        conditions.windSpeedKt = 12
        XCTAssertFalse(conditions.weatherIsFromMetar)
        conditions.runwayMagneticDeg = 90
        XCTAssertNil(conditions.runway, "the name no longer fits the heading")
        XCTAssertEqual(try JSONDecoder().decode(AirportConditions.self, from: JSONEncoder().encode(conditions)), conditions)
    }

    func testRecentAirports() throws {
        let place = try XCTUnwrap(airport(norman))
        var state = AppState()
        for index in 0..<25 { state.remember(Airport(id: "K\(index)", name: "", elevationFt: 0, variationEastDeg: nil, runways: [], retrieved: now)) }
        state.remember(place)
        state.remember(place)
        XCTAssertEqual(state.recentAirports?.count, 20)
        XCTAssertEqual(state.recentAirports?.first, place)
        XCTAssertEqual(state.recentAirports?.filter { $0.id == "KOUN" }.count, 1)
    }
}

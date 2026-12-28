import XCTest
@testable import PerformanceCore

/// Answers saved from aviationweather.gov and api.weather.gov on 2026-12-23 and 24. Fields this app does not use were left out.
final class ForecastTests: XCTestCase {
    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    private func taf(_ groups: String) throws -> Taf {
        try XCTUnwrap(AviationWeather.taf(from: Data(#"[{"rawTAF":"TAF","issueTime":"2026-12-23T23:34:00.000Z","validTimeFrom":1798070400,"validTimeTo":1798156800,"fcsts":[\#(groups)]}]"#.utf8)))
    }

    func testPrevailingAndTemporary() throws {
        let forecast = try taf(#"{"timeFrom":1798070400,"timeTo":1798084800,"timeBec":null,"fcstChange":null,"probability":null,"wdir":120,"wspd":5,"wgst":null,"wshearHgt":2000,"visib":"6+","vertVis":null,"wxString":null,"clouds":[{"cover":"SCT","base":2500,"type":null},{"cover":"BKN","base":5000,"type":null}]},{"timeFrom":1798074000,"timeTo":1798084800,"fcstChange":"TEMPO","probability":null,"wdir":null,"wspd":null,"visib":"","wxString":null,"clouds":[{"cover":"BKN","base":2500,"type":null}]},{"timeFrom":1798084800,"timeTo":1798156800,"fcstChange":"FM","wdir":"VRB","wspd":3,"visib":0.75,"vertVis":800,"wxString":"-SN BR","clouds":[{"cover":"OVX","base":null,"type":null}]},{"timeFrom":1798146000,"timeTo":1798153200,"fcstChange":"PROB","probability":30,"visib":5,"wxString":"-RA -SN","clouds":[]}"#)
        XCTAssertEqual(forecast.issued, date("2026-12-23T23:34:00Z"))
        XCTAssertEqual(forecast.periods.map(\.isPrevailing), [true, false, true, false])
        XCTAssertEqual(forecast.periods.map(\.label), [nil, "TEMPO", nil, "30% chance"])
        XCTAssertEqual(forecast.periods.map(\.sky), [.ceiling(5_000), .ceiling(2_500), .ceiling(800), .unknown])
        XCTAssertEqual(forecast.periods[0].visibilitySM, 6)
        XCTAssertTrue(forecast.periods[0].visibilityIsMore)
        XCTAssertTrue(forecast.periods[0].hasWindShear)
        XCTAssertNil(forecast.periods[1].visibilitySM)
        XCTAssertNil(forecast.periods[1].windSpeedKt)
        XCTAssertTrue(forecast.periods[2].windIsVariable)
    }

    func testBecomingKeepsWhatItDoesNotMention() throws {
        // BECMG 2404/2405 with only a new wind.
        let forecast = try taf(#"{"timeFrom":1798070400,"timeTo":1798084800,"wdir":160,"wspd":15,"wgst":25,"visib":4.97,"wxString":"-RA","clouds":[{"cover":"OVC","base":800,"type":null}]},{"timeFrom":1798084800,"timeTo":1798099200,"timeBec":1798088400,"fcstChange":"BECMG","wdir":150,"wspd":20,"wgst":null,"visib":null,"wxString":null,"clouds":[]}"#)
        XCTAssertEqual(forecast.periods[0].to, date("2026-12-24T05:00:00Z"), "until the change is complete either can be true")
        XCTAssertEqual(forecast.periods[1].windSpeedKt, 20)
        XCTAssertNil(forecast.periods[1].gustKt)
        XCTAssertEqual(forecast.periods[1].sky, .ceiling(800))
        XCTAssertEqual(forecast.periods[1].visibilitySM, 4.97)
    }

    func testNoForecastAndUnreadable() throws {
        XCTAssertNil(try AviationWeather.taf(from: Data()))
        XCTAssertThrowsError(try AviationWeather.taf(from: Data("<html>".utf8)))
        XCTAssertEqual(TafPeriod(from: .now, to: .now).sky, .unknown)
    }

    func testMetarSkyAndVisibility() throws {
        let clear = try XCTUnwrap(AviationWeather.metar(from: Data(#"[{"icaoId":"KOUN","obsTime":1798080480,"temp":-2,"wdir":280,"wspd":6,"visib":"10+","altim":1017,"rawOb":"METAR KOUN 240248Z 28006KT 10SM CLR M02/M08 A3003","cover":"CLR","clouds":[],"fltCat":"VFR"}]"#.utf8)))
        XCTAssertEqual(clear.category, "VFR")
        XCTAssertEqual(TafPeriod(clear).sky, .noCeiling)
        XCTAssertEqual(TafPeriod(clear).visibilitySM, 10)
    }

    /// Open-Meteo's answer of 2026-12-27 for Norman, 8 PM the next day in UTC. Expected values worked out separately.
    private func aloft(_ time: Int = 1798488000, windUnit: String = "kn") -> Data {
        let levels: [(Int, Double, Double, Double, Double)] = [(1000, 196, 342, 18.2, 10.9), (950, 621, 342, 29.6, 7.2), (925, 839, 342, 30.8, 5), (900, 1062, 343, 31.5, 3.3), (850, 1523, 349, 35.8, 1.3),
                                                               (800, 2009, 341, 33.9, -1), (750, 2521, 328, 34, -4.1), (700, 3061, 322, 30.6, -7.3), (650, 3633, 315, 32.3, -11.2)]
        let units = levels.map { "\"geopotential_height_\($0.0)hPa\":\"m\",\"wind_direction_\($0.0)hPa\":\"°\",\"wind_speed_\($0.0)hPa\":\"\(windUnit)\",\"temperature_\($0.0)hPa\":\"°C\"" }
        let values = levels.map { "\"geopotential_height_\($0.0)hPa\":[\($0.1)],\"wind_direction_\($0.0)hPa\":[\($0.2)],\"wind_speed_\($0.0)hPa\":[\($0.3)],\"temperature_\($0.0)hPa\":[\($0.4)]" }
        return Data("{\"hourly_units\":{\"time\":\"unixtime\",\(units.joined(separator: ","))},\"hourly\":{\"time\":[\(time)],\(values.joined(separator: ","))}}".utf8)
    }

    func testWindsAloft() throws {
        let airport = try Samples.airport(.now)
        let start = date("2026-12-28T20:30:00Z")
        XCTAssertEqual(WindsAloft.url(airport, at: start)?.absoluteString.hasPrefix("https://api.open-meteo.com/v1/gfs?latitude=35.2456&longitude=-97.4721&wind_speed_unit=kn&timeformat=unixtime&start_hour=2026-12-28T20:00&end_hour=2026-12-28T20:00&hourly=wind_speed_1000hPa,"), true)
        let found = try WindsAloft.forecast(from: aloft(), for: airport, at: start, retrieved: start)
        XCTAssertEqual(found.levels, ["030": "3431+04", "060": "3435+00", "090": "3333-05"])
        XCTAssertThrowsError(try WindsAloft.forecast(from: aloft(), for: airport, at: start.addingTimeInterval(3_600), retrieved: start), "another hour")
        XCTAssertThrowsError(try WindsAloft.forecast(from: aloft(windUnit: "km/h"), for: airport, at: start, retrieved: start), "another unit")
        XCTAssertThrowsError(try WindsAloft.forecast(from: Data("{}".utf8), for: airport, at: start, retrieved: start))
        let high = try XCTUnwrap(AviationWeather.airport(from: Data(#"[{"icaoId":"KHIG","name":"HIGH","source":"FAA","elev":600,"lat":35,"lon":-97,"runways":[]}]"#.utf8), retrieved: .now)) // 1,969 ft
        XCTAssertNil(try WindsAloft.forecast(from: aloft(), for: high, at: start, retrieved: start).levels["030"], "too close to the ground")

        XCTAssertEqual(WindsAloft.text(fromDeg: 270, speedKt: 15, celsius: 8), "2715+08")
        XCTAssertEqual(WindsAloft.text(fromDeg: -2, speedKt: 105, celsius: -12), "8605-12")
        XCTAssertEqual(WindsAloft.text(fromDeg: 40, speedKt: 4, celsius: 0), "9900+00")

        var flight = PlannedFlight(start: start, end: start.addingTimeInterval(7_200))
        flight.aloftForecast = found
        XCTAssertEqual(flight.windAloft("060")?.isForecast, true)
        flight.windsAloft["060"] = "3320-02"
        XCTAssertEqual(flight.windAloft("060")?.text, "3320-02", "the pilot's own wins")
        flight.start = start.addingTimeInterval(3_600)
        XCTAssertNil(flight.windAloft("030"), "the flight was moved")
    }

    func testGeneralForecast() throws {
        let place = try GeneralForecast.place(from: Data(#"{"properties":{"forecastGridData":"https://api.weather.gov/gridpoints/OUN/98,84","timeZone":"America/Chicago"}}"#.utf8))
        XCTAssertEqual(place.url.absoluteString, "https://api.weather.gov/gridpoints/OUN/98,84")
        XCTAssertThrowsError(try GeneralForecast.place(from: Data(#"{"properties":{"forecastGridData":"https://example.com/x"}}"#.utf8)))
        XCTAssertEqual(GeneralForecast.pointURL(try Samples.airport(.now))?.absoluteString, "https://api.weather.gov/points/35.2456,-97.4721")
        let hours = try GeneralForecast.hours(from: Data(#"{"properties":{"temperature":{"uom":"wmoUnit:degC","values":[{"validTime":"2026-12-23T12:00:00+00:00/PT2H","value":2},{"validTime":"2026-12-23T14:00:00+00:00/PT1H","value":null}]},"windDirection":{"uom":"wmoUnit:degree_(angle)","values":[{"validTime":"2026-12-23T12:00:00+00:00/PT1H","value":330}]},"windSpeed":{"uom":"wmoUnit:km_h-1","values":[{"validTime":"2026-12-23T12:00:00+00:00/P1DT1H","value":18.52}]},"heatIndex":{"uom":"wmoUnit:degC","values":[{"validTime":"2026-12-23T12:00:00+00:00/P7DT13H","value":null}]},"windChill":{"uom":"wmoUnit:degC","values":[{"validTime":"2026-12-23T12:00:00+00:00/PT1H","value":-5}]}}}"#.utf8))
        XCTAssertEqual(hours.map(\.time), [date("2026-12-23T12:00:00Z"), date("2026-12-23T13:00:00Z")])
        XCTAssertEqual(try XCTUnwrap(hours[0].windSpeedKt), 10, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(hours[0].windChillF), 23, accuracy: 0.001)
        XCTAssertNil(hours[0].heatIndexF)
        XCTAssertNil(hours[1].windFromDeg)
        XCTAssertThrowsError(try GeneralForecast.hours(from: Data(#"{"properties":{"temperature":{"uom":"wmoUnit:degF","values":[{"validTime":"2026-12-23T12:00:00+00:00/PT2H","value":2}]}}}"#.utf8)), "another unit")
    }

    func testAdvisoriesNearTheAirport() throws {
        let around = #"[{"lat":"36","lon":"-98"},{"lat":"36","lon":"-97"},{"lat":"34","lon":"-97"},{"lat":"34","lon":"-98"}]"#
        // 0.3 degrees of latitude south of the airport is 18 nm, 1.2 degrees is 72 nm.
        let close = #"[{"lat":34.9,"lon":-98},{"lat":34.9,"lon":-97},{"lat":34,"lon":-97},{"lat":34,"lon":-98}]"#, far = #"[{"lat":34.0,"lon":-98},{"lat":34.0,"lon":-97},{"lat":33,"lon":-97},{"lat":33,"lon":-98}]"#
        let gairmets = #"[{"validTime":"2026-12-24T03:00:00.000Z","hazard":"ICE","geometryType":"AREA","due_to":null,"coords":\#(around)},{"validTime":"2026-12-24T15:00:00.000Z","hazard":"FZLVL","geometryType":"LINE","coords":\#(around)}]"#
        func sigmet(_ area: String) -> String { #"[{"validTimeFrom":1798080900,"validTimeTo":1798084500,"airSigmetType":"SIGMET","hazard":"CONVECTIVE","rawAirSigmet":"X","coords":\#(area)}]"# }
        let airport = try Samples.airport(.now)
        let found = try XCTUnwrap(AviationWeather.advisories(gairmets: Data(gairmets.utf8), sigmets: Data(sigmet(close).utf8), near: airport))
        XCTAssertEqual(found.found.map(\.hazard), ["CONVECTIVE", "ICE"])
        XCTAssertEqual(found.found[1].from, date("2026-12-24T01:30:00Z"))
        XCTAssertEqual(found.until, date("2026-12-24T16:30:00Z"))
        XCTAssertEqual(try AviationWeather.advisories(gairmets: Data(gairmets.utf8), sigmets: Data(sigmet(far).utf8), near: airport)?.found.map(\.hazard), ["ICE"])
        XCTAssertNil(try AviationWeather.advisories(gairmets: Data("[]".utf8), sigmets: Data("[]".utf8), near: airport), "no G-AIRMETs at all means something is wrong")
    }
}

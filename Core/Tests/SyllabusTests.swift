import XCTest
@testable import PerformanceCore

/// Everything here is made up. The school's syllabus never goes into the repository.
final class SyllabusTests: XCTestCase {
    private let id = UUID()

    private func syllabus() -> Syllabus {
        Syllabus(id: id, fileName: "file.pdf", pages: [
            ["MADE-UP FLYING (0000)", "FLIGHT TRAINING  SYLLABUS 2026-JAN-01", "Text"],
            ["STAGE X", "STAGE OBJECTIVE", "Learn to fold."],
            ["Dual Solo GI", "1.0", "STAGE X FLIGHT LESSON 1 \u{200B} DUAL-LOCAL", "LESSON OBJECTIVE:", "Fold a paper", "airplane.", "CONTENT:", "\u{200B} Creases", "Content of the box", "COMPLETION STANDARDS:", "It flies.", "INSTRUCTOR NOTES:", "____ ____", "3"],
            ["STAGE X FLIGHT LESSON 2 QUIZ", "LESSON OBJECTIVE: Tell how", "it is done.", "CONTENT:", "Paper"],
            ["Scissors", "COMPLETION STANDARDS", "All right."],
            ["STAGE XI", "STAGE OBJECTIVE", "Fly far."],
            ["STAGE XI GROUND LESSON 1", "CONTENT:", "Wind"],
            ["HEADER", "STAGE XI, GROUND LESSON 1 (CONTINUED)", "Rain", "COMPLETION STANDARDS:", "Dry."],
            ["STAGE XI GROUND LESSON 1 AGAIN", "LESSON OBJECTIVE:", "Same number twice."],
        ])
    }

    func testReadsOnlyWhatIsThere() {
        let made = syllabus()
        XCTAssertEqual(made.title, "MADE-UP FLYING (0000) FLIGHT TRAINING SYLLABUS 2026-JAN-01")
        XCTAssertEqual(made.stages, ["STAGE X", "STAGE XI"])
        XCTAssertEqual(made.lessons.map(\.heading), ["STAGE X FLIGHT LESSON 1 DUAL-LOCAL", "STAGE X FLIGHT LESSON 2 QUIZ", "STAGE XI GROUND LESSON 1", "STAGE XI GROUND LESSON 1 AGAIN"])
        XCTAssertEqual(made.lessons.map(\.page), [3, 4, 7, 9])
        XCTAssertEqual(Set(made.lessons.map(\.id)).count, 4)
        XCTAssertEqual(made.lessons[0].parts, [.init(heading: "LESSON OBJECTIVE", lines: ["Fold a paper", "airplane."]), .init(heading: "CONTENT", lines: ["Creases", "Content of the box"]), .init(heading: "COMPLETION STANDARDS", lines: ["It flies."])])
        XCTAssertEqual(made.lessons[1].parts.map(\.lines), [["Tell how", "it is done."], ["Paper", "Scissors"], ["All right."]], "words next to a heading, and a page without one")
        XCTAssertEqual(made.lessons[2].parts.map(\.lines), [["Wind", "Rain"], ["Dry."]])
        XCTAssertEqual(made.lessons.map(\.missing), [[], [], ["LESSON OBJECTIVE"], ["CONTENT", "COMPLETION STANDARD"]])
        XCTAssertTrue(Syllabus(id: id, fileName: "scan.pdf", pages: [[], ["A letter"]]).lessons.isEmpty)
        XCTAssertEqual(Syllabus(id: id, fileName: "scan.pdf", pages: []).title, "scan.pdf")
    }

    func testPiecesBecomeLines() {
        XCTAssertEqual(Syllabus.lines([("below", 10, 500), ("LOCAL", 200, 700.5), ("LESSON 1", 10, 700)]), ["LESSON 1 LOCAL", "below"])
    }

    func testSuggestsTheNextLessonOrTheSameAgain() throws {
        let made = syllabus(), now = Date(timeIntervalSince1970: 1_800_000_000)
        var state = AppState()
        func flight(_ day: Double, _ lesson: Int? = nil) -> PlannedFlight {
            var flight = PlannedFlight(start: now.addingTimeInterval(day * 86_400), end: now.addingTimeInterval(day * 86_400 + 7_200))
            flight.syllabusLesson = lesson.map { SyllabusLink(made, made.lessons[$0]) }
            return flight
        }
        let next = flight(9)
        XCTAssertEqual(state.suggestedLesson(for: next, in: [made])?.heading, made.lessons[0].heading, "nothing flown yet")
        XCTAssertNil(state.suggestedLesson(for: next, in: [made, made]), "which course is not known")
        var last = flight(1, 0)
        try state.schedule(last)
        try state.schedule(flight(20, 3)) // a later one says nothing about this one
        XCTAssertEqual(state.suggestedLesson(for: next, in: [made])?.lesson, made.lessons[1].id)
        for outcome in FlightOutcome.allCases {
            last.finish(outcome)
            state[flight: last.id] = last
            XCTAssertEqual(state.suggestedLesson(for: next, in: [made])?.lesson, made.lessons[outcome == .completed ? 1 : 0].id, outcome.rawValue)
        }
        XCTAssertNil(state.suggestedLesson(for: next, in: []), "removed")
        XCTAssertNil(state.suggestedLesson(for: flight(30), in: [made]), "that was the last lesson")
        XCTAssertNil(state.lastDebrief(before: next))
        last.debrief = "Flare later."
        state[flight: last.id] = last
        XCTAssertEqual(state.lastDebrief(before: next)?.debrief, "Flare later.")
        XCTAssertNil(state.lastDebrief(before: last))
    }

    func testFlightsFromBeforeTheSyllabusStillOpen() throws {
        var state = AppState()
        try state.schedule(PlannedFlight(start: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 7_200)))
        let old = try JSONEncoder().encode(state)
        XCTAssertFalse(String(decoding: old, as: UTF8.self).contains("syllabusLesson"), "the same as a file from the version before")
        XCTAssertEqual(try JSONDecoder().decode(AppState.self, from: old), state)
        var flight = state.plannedFlights[0]
        flight.syllabusLesson = SyllabusLink(syllabus(), syllabus().lessons[0])
        state[flight: flight.id] = flight
        XCTAssertEqual(try JSONDecoder().decode(AppState.self, from: JSONEncoder().encode(state)), state)
    }
}

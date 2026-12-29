import Foundation

/// A course's syllabus as read from the pilot's own PDF. Every word is the document's. Nothing here is saved or written by the app.
public struct Syllabus: Identifiable, Equatable, Sendable {
    public struct Part: Equatable, Sendable {
        /// As printed, such as "LESSON OBJECTIVE".
        public let heading: String
        public internal(set) var lines: [String]
    }
    public struct Lesson: Identifiable, Equatable, Sendable {
        /// Page and place on it, because a syllabus can use the same lesson number twice.
        public let id: String
        /// As printed, such as "STAGE X FLIGHT LESSON 6 SOLO-LOCAL".
        public let heading, stage: String
        let number: String
        /// Of the PDF file, counted from 1.
        public let page: Int
        public internal(set) var parts: [Part] = []

        /// The parts every lesson should have and this one lacks.
        public var missing: [String] { Syllabus.expected.filter { name in !parts.contains { $0.heading.hasPrefix(name) } } }
    }

    static let expected = ["LESSON OBJECTIVE", "CONTENT", "COMPLETION STANDARD"]
    static let headings = expected + ["TEXT REFERENCE", "INSTRUCTOR NOTES", "STUDENT NOTES", "EXAMINER NOTES"]

    public let id: UUID
    public let title: String
    public let lessons: [Lesson]
    /// In the order of the document.
    public var stages: [String] { lessons.map(\.stage).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }

    /// `pages`: the lines of each page in reading order. What stands before a page's lesson heading is a form or a page header and belongs to no lesson.
    public init(id: UUID, fileName: String, pages: [[String]]) {
        let pages = pages.map { $0.map(Self.clean).filter { !$0.isEmpty } }
        self.id = id
        let top = pages.first?.prefix(5) ?? []
        title = top.firstIndex { $0.uppercased().contains("SYLLABUS") }.map { top[...$0].joined(separator: " ") } ?? fileName
        var lessons: [Lesson] = [], lastPage = 0
        for (index, lines) in pages.enumerated() {
            let page = index + 1
            var isInLesson = false
            if !lines.contains(where: { Self.lesson($0) != nil }) {
                // A lesson can run on to a page without a heading. A stage has a page of its own.
                guard lastPage == page - 1, !lessons.isEmpty, !lines.contains(where: { $0.hasPrefix("STAGE ") }) else { continue }
                isInLesson = true
            }
            for line in lines where line != "\(page)" {
                if let found = Self.lesson(line) {
                    isInLesson = true
                    if line.contains("CONTINUED"), let last = lessons.last, (last.stage, last.number) == (found.stage, found.number) { continue }
                    lessons.append(Lesson(id: "\(page).\(lessons.filter { $0.page == page }.count)", heading: line, stage: found.stage, number: found.number, page: page))
                } else if isInLesson, let last = lessons.indices.last {
                    if let heading = Self.headings.first(where: line.hasPrefix) {
                        // Some have their first words on the same line.
                        let end = line.dropFirst(heading.count).firstIndex(of: ":") ?? line.endIndex, rest = end < line.endIndex ? Self.clean(String(line[line.index(after: end)...])) : ""
                        lessons[last].parts.append(Part(heading: String(line[..<end]), lines: rest.isEmpty ? [] : [rest]))
                    } else if let part = lessons[last].parts.indices.last {
                        lessons[last].parts[part].lines.append(line)
                    }
                }
            }
            if isInLesson { lastPage = page }
        }
        for index in lessons.indices { lessons[index].parts.removeAll { $0.lines.isEmpty } }
        self.lessons = lessons
    }

    /// Pieces of text with their place on the page, y growing upward, put into lines from top to bottom.
    public static func lines(_ pieces: [(text: String, x: Double, y: Double)]) -> [String] {
        var rows: [(y: Double, pieces: [(text: String, x: Double, y: Double)])] = []
        for piece in pieces.sorted(by: { $0.y > $1.y }) {
            if let last = rows.last, abs(last.y - piece.y) < 4 { rows[rows.count - 1].pieces.append(piece) } else { rows.append((piece.y, [piece])) }
        }
        return rows.map { $0.pieces.sorted { $0.x < $1.x }.map(\.text).joined(separator: " ") }
    }

    /// Only spaces, invisible characters and the lines to write on go.
    private static func clean(_ line: String) -> String {
        let text = line.unicodeScalars.filter { !["\u{200B}", "\u{FEFF}"].contains($0) }.reduce(into: "") { $0.unicodeScalars.append($1) }
        let words = text.split(whereSeparator: \.isWhitespace).filter { !$0.allSatisfy { $0 == "_" } }
        return words.joined(separator: " ")
    }

    private static func lesson(_ line: String) -> (stage: String, number: String)? {
        line.prefixMatch(of: #/STAGE ([IVXL]+|[0-9]+),? (?:(?:FLIGHT|GROUND) )?LESSON ([0-9]+)\b/#).map { ("STAGE \($0.output.1)", String($0.output.2)) }
    }
}

/// The lesson of one flight. Keeps the heading, so a flight still says what it was after its syllabus is removed.
public struct SyllabusLink: Codable, Hashable, Sendable {
    public let syllabus: UUID
    public let lesson, heading: String

    public init(_ syllabus: Syllabus, _ lesson: Syllabus.Lesson) { (self.syllabus, self.lesson, heading) = (syllabus.id, lesson.id, lesson.heading) }
}

extension AppState {
    /// The one after the last lesson before this flight, or the same one again when that flight was not completed. Only a suggestion.
    public func suggestedLesson(for flight: PlannedFlight, in syllabi: [Syllabus]) -> SyllabusLink? {
        guard let last = plannedFlights.last(where: { $0.id != flight.id && $0.start < flight.start && $0.syllabusLesson != nil }), let link = last.syllabusLesson else {
            return syllabi.count == 1 ? syllabi[0].lessons.first.map { SyllabusLink(syllabi[0], $0) } : nil
        }
        guard let syllabus = syllabi.first(where: { $0.id == link.syllabus }), let index = syllabus.lessons.firstIndex(where: { $0.id == link.lesson }) else { return nil }
        if last.isGoneFromCalendar || last.outcome.map({ $0 != .completed }) == true { return link }
        return index + 1 < syllabus.lessons.count ? SyllabusLink(syllabus, syllabus.lessons[index + 1]) : nil
    }

    /// The latest flight before this one with notes from the pilot.
    public func lastDebrief(before flight: PlannedFlight) -> PlannedFlight? {
        plannedFlights.last { $0.id != flight.id && $0.start < flight.start && !$0.debrief.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

import PDFKit
import PerformanceCore

/// The pilot's own syllabus files. They stay on this device, out of its backup too, and are never sent anywhere.
enum SyllabusFiles {
    private static let folder = URL.applicationSupportDirectory.appending(path: "Syllabi", directoryHint: .isDirectory)

    static func url(_ id: UUID) -> URL { folder.appending(path: "\(id.uuidString).pdf") }

    static func all() -> [Syllabus] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { file in UUID(uuidString: file.deletingPathExtension().lastPathComponent).flatMap { read(file, id: $0, name: "Syllabus") } }.sorted { $0.title < $1.title }
    }

    static func add(_ source: URL) throws {
        let isOutside = source.startAccessingSecurityScopedResource()
        defer { if isOutside { source.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: source)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for known in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where (try? Data(contentsOf: known)) == data {
            throw PerformanceError.invalid("This file is already in the app.")
        }
        let id = UUID()
        var file = url(id)
        try data.write(to: file, options: .atomic)
        guard let syllabus = read(file, id: id, name: source.lastPathComponent), !syllabus.lessons.isEmpty else {
            try? FileManager.default.removeItem(at: file)
            throw PerformanceError.missingData("No lessons were found in this file, so it was not added. The app looks for headings such as \"STAGE X FLIGHT LESSON 1\" and cannot read a scan.")
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? file.setResourceValues(values)
    }

    static func remove(_ id: UUID) throws { try FileManager.default.removeItem(at: url(id)) }

    private static func read(_ file: URL, id: UUID, name: String) -> Syllabus? {
        guard let document = PDFDocument(url: file) else { return nil }
        return Syllabus(id: id, fileName: name, pages: (0..<document.pageCount).map { document.page(at: $0).map(lines) ?? [] })
    }

    /// Left column, then right column, when nothing is printed down the middle of the page.
    private static func lines(_ page: PDFPage) -> [String] {
        let box = page.bounds(for: .mediaBox)
        func read(_ area: CGRect) -> [String] {
            Syllabus.lines((page.selection(for: area)?.selectionsByLine() ?? []).compactMap { line in
                let place = line.bounds(for: page)
                return line.string.map { (text: $0, x: Double(place.minX), y: Double(place.midY)) }
            })
        }
        let hasColumns = read(CGRect(x: box.midX - 5, y: box.minY, width: 10, height: box.height)).allSatisfy { $0.allSatisfy { $0.isWhitespace || $0 == "_" } }
        guard hasColumns else { return read(box) }
        let (left, right) = box.divided(atDistance: box.width / 2, from: .minXEdge)
        return read(left) + read(right)
    }
}

extension AppModel {
    func loadSyllabi() async { syllabi = await Task.detached { SyllabusFiles.all() }.value }

    func addSyllabus(_ file: URL) async {
        do { try await Task.detached { try SyllabusFiles.add(file) }.value } catch { problem = "The syllabus was not added. \(error.localizedDescription)" }
        await loadSyllabi()
    }

    func removeSyllabus(_ id: UUID) {
        do { try SyllabusFiles.remove(id) } catch { problem = "The syllabus could not be removed. \(error.localizedDescription)"; return }
        syllabi.removeAll { $0.id == id }
    }

    func lesson(_ link: SyllabusLink) -> Syllabus.Lesson? { syllabi.first { $0.id == link.syllabus }?.lessons.first { $0.id == link.lesson } }
}

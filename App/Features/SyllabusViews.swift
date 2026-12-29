import PDFKit
import PerformanceCore
import SwiftUI

struct SyllabusListView: View {
    @Environment(AppModel.self) private var model
    @State private var choosing = false
    @State private var isAdding = false
    @State private var removing: Syllabus?

    var body: some View {
        List {
            Section {
                ForEach(model.syllabi) { syllabus in
                    VStack(alignment: .leading) {
                        Text(syllabus.title).font(.headline)
                        Text("\(syllabus.lessons.count) lessons found, \(syllabus.stages.joined(separator: ", "))").font(.footnote).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .swipeActions { Button("Remove") { removing = syllabus }.tint(.red) }
                }
                if isAdding { ProgressView("Reading the file") } else { Button("Add a syllabus PDF", systemImage: "plus", action: choose) }
            } footer: {
                Text("It stays on this device and is not in its backup, so keep the file. Compare the number of lessons with the document. OU publishes its syllabi under [Student Resources](https://www.ou.edu/ags/aviation/resources/students). Ask your instructor which one is current.")
            }
        }
        .navigationTitle("My syllabus")
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.pdf]) { result in
            switch result {
            case let .success(file): add(file)
            case let .failure(error): model.problem = error.localizedDescription
            }
        }
        .confirmationDialog("Remove this syllabus?", isPresented: .init(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { syllabus in
            Button("Remove syllabus", role: .destructive) { model.removeSyllabus(syllabus.id) }
        } message: { _ in
            Text("Your flights keep the name of their lesson, but not its brief.")
        }
    }

    private func choose() {
        #if targetEnvironment(simulator)
        // The walkthrough cannot use the system's file picker.
        if let path = ProcessInfo.processInfo.environment["SYLLABUS_PDF"] { return add(URL(fileURLWithPath: path)) }
        #endif
        choosing = true
    }

    private func add(_ file: URL) {
        isAdding = true
        Task { await model.addSyllabus(file); isAdding = false }
    }
}

/// The lesson of a flight, chosen by the pilot.
struct LessonSection: View {
    @Environment(AppModel.self) private var model
    let flight: PlannedFlight

    var body: some View {
        Section("Syllabus lesson") {
            if model.syllabi.isEmpty, flight.syllabusLesson == nil {
                NavigationLink { SyllabusListView() } label: { Label("Add your syllabus", systemImage: "book") }
            } else {
                Picker("Lesson", selection: .init(get: { flight.syllabusLesson }, set: { model.state[flight: flight.id]?.syllabusLesson = $0 })) {
                    Text("Not chosen").tag(SyllabusLink?.none)
                    if let link = flight.syllabusLesson, model.lesson(link) == nil { Text("\(link.heading), syllabus removed").tag(Optional(link)) }
                    ForEach(model.syllabi) { syllabus in
                        ForEach(syllabus.stages, id: \.self) { stage in
                            Section("\(syllabus.title), \(stage)") {
                                ForEach(syllabus.lessons.filter { $0.stage == stage }) { Text("\($0.heading), page \($0.page)").tag(Optional(SyllabusLink(syllabus, $0))) }
                            }
                        }
                    }
                }
                .pickerStyle(.navigationLink)
                if flight.syllabusLesson == nil, let next = model.state.suggestedLesson(for: flight, in: model.syllabi) {
                    Button { model.state[flight: flight.id]?.syllabusLesson = next } label: {
                        VStack(alignment: .leading) {
                            Text("Use \(next.heading)")
                            Text("Suggested from your last lesson").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                if flight.syllabusLesson != nil { NavigationLink { LessonBriefView(id: flight.id) } label: { Label("Lesson brief", systemImage: "book") } }
            }
        }
    }
}

/// Only the syllabus's own words and the pilot's own notes.
struct LessonBriefView: View {
    @Environment(AppModel.self) private var model
    let id: UUID

    var body: some View {
        List {
            if let flight = model.state[flight: id], let link = flight.syllabusLesson {
                if let lesson = model.lesson(link) {
                    Section { Text(lesson.heading).font(.title3.bold()) } footer: { Text(model.syllabi.first { $0.id == link.syllabus }?.title ?? "") }
                    ForEach(lesson.parts.indices, id: \.self) { index in
                        let part = lesson.parts[index]
                        Section(part.heading) {
                            // A list keeps its lines. Running text is put together again, word for word.
                            if part.heading.hasPrefix("CONTENT") || part.heading.hasPrefix("TEXT") {
                                VStack(alignment: .leading, spacing: 6) { ForEach(part.lines.indices, id: \.self) { Text(part.lines[$0]) } }
                            } else {
                                Text(part.lines.joined(separator: " "))
                            }
                        }
                    }
                    ForEach(lesson.missing, id: \.self) { name in
                        Section(name) { WarningLabel(text: "Not found under this heading in the syllabus. Look at the page itself.") }
                    }
                    Section {
                        NavigationLink { PDFViewer(document: PDFDocument(url: SyllabusFiles.url(link.syllabus)), page: lesson.page).ignoresSafeArea(edges: .bottom).navigationTitle("Page \(lesson.page)").navigationBarTitleDisplayMode(.inline) } label: {
                            Label("See syllabus page \(lesson.page)", systemImage: "doc.text")
                        }
                    } footer: {
                        Text("The words above were read from this page by the app. The page itself counts. It is page \(lesson.page) of the PDF file.")
                    }
                } else {
                    Section { WarningLabel(text: "The syllabus of \"\(link.heading)\" is not in the app any more. Add it again and choose the lesson again.") }
                }
                Section("My last debrief") {
                    if let last = model.state.lastDebrief(before: flight) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(last.syllabusLesson?.heading ?? last.name), \(last.start.formatted(date: .abbreviated, time: .omitted))").font(.footnote).foregroundStyle(.secondary)
                            Text(last.debrief)
                        }
                    } else {
                        Text("No notes yet. Write them in a past flight, under Afterwards.").foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("No lesson is chosen for this flight.")
            }
        }
        .navigationTitle("Lesson brief").navigationBarTitleDisplayMode(.inline)
    }
}

struct PDFViewer: UIViewRepresentable {
    let document: PDFDocument?
    var page = 1

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        (view.autoScales, view.document) = (true, document)
        // Only once it has a size does it know where the page is.
        if page > 1, let target = document?.page(at: page - 1) { DispatchQueue.main.async { view.go(to: target) } }
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}

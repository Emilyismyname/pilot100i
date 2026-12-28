import PerformanceCore
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// Both sides of the school's paper form, in its own order, to copy down by hand.
struct FratSheetView: View {
    @Environment(AppModel.self) private var model
    @State private var side = 0
    let id: UUID

    var body: some View {
        List {
            if let flight = model.state[flight: id], let draft = model.fratDraft(for: flight) {
                let front = Result { try model.fratFront(for: flight) }
                Section {
                    Picker("Side", selection: $side) {
                        Text("Front").tag(0)
                        Text("Back").tag(1)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("A draft to copy from, not the official form.")
                }
                if side == 0 { self.front(front, flight) } else { back(draft) }
                Section {
                    NavigationLink { PaperPreview(paper: FratPDF(front: try? front.get(), draft: draft, flight: flight)) } label: { Label("See, print or share both pages", systemImage: "printer") }
                    ShareLink(item: FratSheet.text(try? front.get(), draft, flight: flight)) { Label("Share as text", systemImage: "square.and.arrow.up") }
                } footer: {
                    Text("This contains your answers about health and rest. Share it only with people who should see them.")
                }
            }
        }
        .navigationTitle("Copy to paper").navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func front(_ front: Result<FratSheet, Error>, _ flight: PlannedFlight) -> some View {
        switch front {
        case let .failure(problem):
            Section {
                Text(problem.localizedDescription)
                Button("Fill in from the forecast") { model.prepare(flight) }.bold()
            } footer: {
                Text("What is in the calculators now is saved under Saved plans first.")
            }
        case let .success(sheet):
            if model.state.hasNewerForecast(for: flight, weather: model.state.stationWeather ?? [:]) {
                Section {
                    WarningLabel(text: "There is newer weather than on this sheet.")
                    Button("Put in the newest weather") { model.prepare(flight) }.bold()
                }
            }
            if let usual = model.state.usualNumbers, usual.fuelGal != nil, usual.fuelGal == model.state.session.fuelGal {
                Section { WarningLabel(text: "Fuel is your usual \(usual.fuelGal?.shown(1) ?? "") gal. Compare it with what is really on board.") }
            }
            if sheet.missing > 0 {
                Section {
                    WarningLabel(text: "\(sheet.missing) lines are still empty. Each says what it needs.")
                    NavigationLink("Weights and fuel") { WeightAndBalanceView() }
                    NavigationLink("Airport, altimeter and runway") { AirportWeatherView() }
                    NavigationLink("Takeoff and flaps") { DistanceView(phase: .takeoff) }
                    NavigationLink("Cruise") { CruiseView() }
                    NavigationLink("Personal minimums") { MinimumsView() }
                }
            }
            if !sheet.warnings.isEmpty { Section("Warnings") { ForEach(sheet.warnings, id: \.self) { WarningLabel(text: $0) } } }
            if let top = sheet.blocks.first { lines(top) }
            Section("Weight and balance") {
                if let problem = sheet.loadProblem { missing(problem) } else {
                    ForEach(sheet.loads, id: \.self) { LoadRow(load: $0) }
                }
            }
            ForEach(sheet.blocks.dropFirst(), id: \.self) { block in
                if block.title.hasPrefix("Wind and temp") { aloft(block, flight) } else { lines(block) }
            }
            Section("Briefings, before you go") {
                Text("Passenger: seatbelts, exits, fire extinguisher, survival kit, anything else they need")
                Text("Before takeoff: engine failure before and after liftoff, who is pilot in command")
            }
        }
    }

    private func lines(_ block: FratSheet.Block) -> some View {
        Section(block.title) { ForEach(block.lines.indices, id: \.self) { SheetLine(line: block.lines[$0]) } }
    }

    private func aloft(_ block: FratSheet.Block, _ flight: PlannedFlight) -> some View {
        Section {
            ForEach(block.lines, id: \.label) { line in
                SheetLine(line: line)
                TextField("From your briefing, such as 2715+08", text: .init(get: { flight.windsAloft[line.label] ?? "" }, set: { model.state[flight: id]?.windsAloft[line.label] = $0 }))
                    .autocorrectionDisabled().accessibilityLabel("Wind and temperature at \(line.label) from your briefing")
            }
        } header: {
            Text(block.title)
        } footer: {
            Text("What you type replaces the computer forecast, which is for the hour the flight starts. Forecast by [Open-Meteo](https://open-meteo.com), CC BY 4.0.")
        }
    }

    private func missing(_ text: String) -> some View { Label(text, systemImage: "pencil.slash").foregroundStyle(.orange) }

    @ViewBuilder private func back(_ draft: Frat.Draft) -> some View {
        Section {
            ForEach(draft.entries) { entry in
                HStack {
                    VStack(alignment: .leading) {
                        Text(entry.row.title)
                        Text(entry.status == .done ? entry.answer?.text ?? "" : entry.status.title).font(.footnote).foregroundStyle(entry.status == .done ? Color.secondary : .orange)
                    }
                    Spacer()
                    Text(entry.status == .done ? "\(entry.answer?.points ?? 0)" : "__").font(.title2.monospacedDigit().bold())
                }
                .accessibilityElement(children: .combine)
            }
            LabeledContent("TOTAL RISK SCORE") { Text(draft.isComplete ? "\(draft.score.total)" : "__").font(.title.monospacedDigit().bold()) }
            if draft.isComplete {
                Label(draft.score.level.title, systemImage: draft.score.level.icon).foregroundStyle(draft.score.level.color)
            } else {
                Text("The total appears once every row is answered and current.").foregroundStyle(.secondary)
            }
        } header: {
            Text("Points, from top to bottom")
        } footer: {
            Text("Signatures, your instructor's name and the PRF number go on the paper only.")
        }
    }
}

private struct SheetLine: View {
    let line: FratSheet.Line

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(line.label)
                Spacer()
                Text(line.value ?? "____").font(.title3.monospacedDigit().bold()).multilineTextAlignment(.trailing)
            }
            if let note = line.note { Text(note).font(.footnote).foregroundStyle(line.value == nil ? Color.orange : .secondary) }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LoadRow: View {
    let load: FratSheet.Load

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(load.label)
            HStack {
                column("Weight", load.weight)
                column("Arm", load.arm)
                column("Moment", load.moment)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func column(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading) {
            Text(name).font(.caption2).foregroundStyle(.secondary)
            Text(value.isEmpty ? " " : value).font(.headline.monospacedDigit()).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PaperPreview: View {
    let paper: FratPDF

    var body: some View {
        PDFPage(data: FratPaper.pdf(front: paper.front, draft: paper.draft, flight: paper.flight))
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("Both pages").navigationBarTitleDisplayMode(.inline)
            .toolbar { ShareLink(item: paper, preview: SharePreview("FRAT draft")) }
    }
}

private struct PDFPage: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        (view.autoScales, view.document) = (true, PDFDocument(data: data))
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}

/// Made only when shared, and never left behind as a file.
private struct FratPDF: Transferable {
    let front: FratSheet?
    let draft: Frat.Draft
    let flight: PlannedFlight

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { await FratPaper.pdf(front: $0.front, draft: $0.draft, flight: $0.flight) }
            .suggestedFileName("FRAT draft.pdf")
    }
}

/// The printed version: two letter pages in black and white.
@MainActor
struct FratPaper: View {
    let title: String
    let columns: [[(String, String)]]
    let fontSize: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("DRAFT TO COPY FROM, NOT THE OFFICIAL FORM").font(.system(size: 9, weight: .bold))
            Text(title).font(.system(size: 14, weight: .bold))
            HStack(alignment: .top, spacing: 24) {
                ForEach(columns.indices, id: \.self) { column in
                    VStack(alignment: .leading, spacing: fontSize > 11 ? 8 : 3) {
                        ForEach(columns[column].indices, id: \.self) { row in
                            let label = columns[column][row].0, value = columns[column][row].1
                            HStack(alignment: .firstTextBaseline) {
                                Text(label).font(.system(size: fontSize, weight: value.isEmpty ? .bold : .regular))
                                Spacer(minLength: 4)
                                Text(value).font(.system(size: fontSize, weight: .semibold))
                            }
                            .padding(.top, value.isEmpty ? 6 : 0)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Spacer()
        }
        .foregroundStyle(.black).padding(36).frame(width: 612, height: 792, alignment: .topLeading).background(.white)
    }

    static func pdf(front: FratSheet?, draft: Frat.Draft, flight: PlannedFlight) -> Data {
        let name = "\(flight.name), \(flight.start.formatted(date: .abbreviated, time: .shortened))"
        var pages: [FratPaper] = []
        if let front {
            var left: [(String, String)] = [], airports: [(String, String)] = []
            for (number, block) in front.blocks.enumerated() {
                let rows = [(block.title, "")] + block.lines.map { ($0.label, $0.value ?? "____") }
                if block.title.hasPrefix("Airport") { airports += rows } else { left += rows }
                guard number == 0 else { continue }
                left.append(("Weight, arm, moment", ""))
                if let problem = front.loadProblem { left.append((problem, "____")) }
                left += front.loads.flatMap { load -> [(String, String)] in
                    // The limits have no weight, and are too long for one line.
                    if load.weight.isEmpty { return [(load.label, load.arm), ("The same as moments", load.moment)] }
                    return [(load.label, [load.weight, load.arm, load.moment].filter { !$0.isEmpty }.joined(separator: "  |  "))]
                }
            }
            // More than five do not fit under two airports, and none may be cut off.
            let warnings = [("WARNINGS", "")] + front.warnings.map { ($0, "") }, fits = front.warnings.count <= 5
            if !front.warnings.isEmpty { airports += fits ? warnings : [("WARNINGS", "Next page")] }
            pages.append(FratPaper(title: "Front. \(name)", columns: [left, airports], fontSize: 11))
            if !fits { pages.append(FratPaper(title: "Front, warnings. \(name)", columns: [warnings], fontSize: 13)) }
        }
        var back = draft.entries.map { ($0.row.title, $0.status == .done ? $0.answer.map { "\($0.text)   \($0.points)" } ?? "____" : "____") }
        back.append(("TOTAL RISK SCORE", draft.isComplete ? "\(draft.score.total), \(draft.score.level.title)" : "____"))
        pages.append(FratPaper(title: "Back, FRAT. \(name)", columns: [back], fontSize: 13))

        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data), let pdf = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        for page in pages {
            ImageRenderer(content: page).render { _, draw in
                pdf.beginPDFPage(nil)
                draw(pdf)
                pdf.endPDFPage()
            }
        }
        pdf.closePDF()
        return data as Data
    }
}

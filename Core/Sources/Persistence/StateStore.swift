import Foundation

/// Saves `AppState` as one JSON file.
public struct StateStore: Sendable {
    let url: URL

    public init(url: URL) { self.url = url }

    public func save(_ state: AppState) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(state).write(to: url, options: .atomic)
    }

    /// Starts fresh when there is no file. An unreadable file is moved aside, not overwritten, and `problem` says so.
    /// Throws if it cannot be moved: saving after that would destroy it.
    public func load() throws -> (state: AppState, problem: String?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (AppState(), nil) }
        let data = try Data(contentsOf: url)
        do {
            return (try JSONDecoder().decode(AppState.self, from: data), nil)
        } catch {
            let backup = url.appendingPathExtension("unreadable-\(UUID().uuidString.prefix(8))")
            try FileManager.default.moveItem(at: url, to: backup)
            return (AppState(), "Saved aircraft and flight data could not be read. The old file was kept as \(backup.lastPathComponent).")
        }
    }
}

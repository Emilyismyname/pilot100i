import PerformanceCore
import SwiftUI

extension OutlookStatus {
    var color: Color {
        switch self {
        case .favorable: .green
        case .marginal: .yellow
        case .unfavorable: .red
        case .insufficient: .gray
        }
    }

    var icon: String {
        switch self {
        case .favorable: "checkmark.circle.fill"
        case .marginal: "exclamationmark.triangle.fill"
        case .unfavorable: "xmark.octagon.fill"
        case .insufficient: "questionmark.circle.fill"
        }
    }
}

/// The one small file the app and its widget share.
enum WidgetStore {
    private static var url: URL? {
        let own = "group.com.example.pilot100i"
        // AltStore signs with a longer group name and writes it here.
        let group = (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String])?.first { $0.hasPrefix(own) } ?? own
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appending(path: "widget.json")
    }

    /// False when the device gives them no shared place. The app itself works without it.
    @discardableResult
    static func save(_ moments: [WidgetMoment]) -> Bool {
        guard let url, let data = try? JSONEncoder().encode(moments) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    static func load() -> [WidgetMoment] {
        url.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([WidgetMoment].self, from: $0) } ?? []
    }
}

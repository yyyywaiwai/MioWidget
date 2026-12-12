import Foundation

struct DebugResponseRecord: Codable, Identifiable {
    enum Category: String, Codable {
        case api = "API", scraping = "Scraping"
    }

    private(set) var id = UUID()
    let title, path: String
    let category: Category
    private(set) var capturedAt = Date()
    let rawText: String
    let formattedText: String?
}

enum DebugPrettyFormatter {
    static func utf8String(from data: Data) -> String {
        String(data: data, encoding: .utf8) ?? data.base64EncodedString()
    }

    static func prettyJSON(from data: Data) -> String? {
        guard let value = try? JSONSerialization.jsonObject(with: data) else { return nil }
        let pretty = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys])
        return pretty.flatMap { String(data: $0, encoding: .utf8) }
    }

    static func prettyJSONString<T: Encodable>(_ value: T) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try? String(decoding: encoder.encode(value), as: UTF8.self)
    }
}

final class DebugResponseStore {
    static let shared = DebugResponseStore()
    private let queue = DispatchQueue(label: "DebugResponseStore.queue")
    private let encoder = JSONEncoder()
    private let fileURL: URL?
    private var records: [DebugResponseRecord] = [] {
        didSet {
            guard let fileURL else { return }
            try? encoder.encode(records).write(to: fileURL, options: .atomic)
        }
    }

    private init() {
        let files = FileManager.default
        let container = files.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.identifier)
        fileURL = (container ?? files.urls(for: .cachesDirectory, in: .userDomainMask).first)?
            .appendingPathComponent("debug-responses.json")
        encoder.dateEncodingStrategy = .iso8601
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        records = (try? decoder.decode([DebugResponseRecord].self, from: data)) ?? []
    }

    func appendResponse(title: String, path: String, category: DebugResponseRecord.Category,
                        rawText: String, formattedText: String? = nil) {
        let record = DebugResponseRecord(title: title, path: path, category: category,
                                         rawText: truncate(rawText), formattedText: formattedText.map(truncate))
        queue.sync { records = Array(records.suffix(79)) + [record] }
    }

    func load() -> [DebugResponseRecord] { queue.sync { records.sorted { $0.capturedAt > $1.capturedAt } } }
    func clear() { queue.sync { records = [] } }

    private func truncate(_ text: String) -> String {
        let limit = 40_000, suffix = "\n…(truncated)"
        return text.count > limit ? String(text.prefix(limit - suffix.count)) + suffix : text
    }
}

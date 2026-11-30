import Foundation

struct StoryCaptions: Sendable {
    struct Cue: Sendable {
        let start: Double
        let end: Double
        let text: String
    }

    let cues: [Cue]

    init(_ source: String) {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        cues = lines.components(separatedBy: "\n\n").compactMap { block in
            let rows = block.components(separatedBy: "\n")
            guard let index = rows.firstIndex(where: { $0.contains(" --> ") }) else { return nil }
            let timing = rows[index].components(separatedBy: " --> ")
            guard timing.count == 2, let start = Self.seconds(timing[0]),
                  let endValue = timing[1].split(whereSeparator: \.isWhitespace).first,
                  let end = Self.seconds(String(endValue)), end > start
            else { return nil }
            let caption = rows.dropFirst(index + 1).joined(separator: "\n")
            return Cue(start: start, end: end, text: caption)
        }
    }

    func text(at seconds: Double) -> String {
        cues.filter { $0.start <= seconds && seconds < $0.end }.map(\.text).joined(separator: "\n")
    }

    private static func seconds(_ string: String) -> Double? {
        let parts = string.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard (2...3).contains(parts.count) else { return nil }
        var seconds = 0.0
        for part in parts {
            guard let value = Double(part), value.isFinite, value >= 0 else { return nil }
            seconds = seconds * 60 + value
        }
        return seconds
    }
}

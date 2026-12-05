import Foundation

/// Reads one day of a gift series pasted from an email, on the phone (nothing is sent anywhere),
/// and keeps only the parts about the person: the need, how it feels, the version for yourself,
/// what you really give yourself and the closing question. The rest of the email is dropped.
/// It looks for the headings such emails use, in Romanian or English; the result is always shown
/// in the editor before it is saved.
enum GiftParser {
    struct Result: Equatable, Sendable {
        var need: String?
        /// A need already in the book that the email's need matches.
        var matchedNeed: String?
        var feels: String?
        var title: String?
        var forYou: String?
        var message: String?
        var question: String?

        /// True when no heading was found: the editor then starts from the whole text.
        var isEmpty: Bool {
            need == nil && feels == nil && title == nil && forYou == nil && message == nil && question == nil
        }
    }

    private enum Part: CaseIterable {
        case need, feels, gift, forYou, message, question, other

        var headings: [String] {
            switch self {
            case .need: ["Nevoia de azi", "Nevoia zilei", "Today's need", "The need of the day"]
            case .feels: ["Cum se simte", "How it feels"]
            case .gift: ["Darul de azi", "Darul zilei", "Today's gift", "The gift of the day"]
            case .forYou: ["Varianta pentru tine", "The version for you", "For yourself"]
            case .message: ["Dincolo de cadoul în sine", "Beyond the gift itself", "What you really give"]
            case .question: ["Întrebarea de final", "Întrebarea zilei", "The final question", "Final question"]
            case .other: ["Potrivit pentru", "Varianta simplă", "Varianta mai simplă", "Varianta pentru cineva", "Suitable for", "The simpler version", "For someone far away"]
            }
        }
    }

    private static let searchOptions: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

    static func parse(_ text: String, keepLinks: Bool = false, needs: [Need] = []) -> Result {
        let source = keepLinks ? text : removeLinks(text)
        // Where each part starts: the first time one of its headings appears.
        var starts: [(part: Part, heading: Range<String.Index>)] = []
        for part in Part.allCases {
            let found = part.headings.compactMap { source.range(of: $0, options: searchOptions) }
            if let first = found.min(by: { $0.lowerBound < $1.lowerBound }) { starts.append((part, first)) }
        }
        // Later headings of any part close a section too (an email pasted twice stops at the repeat).
        var stops: [String.Index] = []
        for part in Part.allCases {
            for heading in part.headings {
                var from = source.startIndex
                while let range = source.range(of: heading, options: searchOptions, range: from..<source.endIndex) {
                    stops.append(range.lowerBound)
                    from = range.upperBound
                }
            }
        }
        stops.sort()

        func section(_ part: Part) -> String? {
            guard let start = starts.first(where: { $0.part == part })?.heading else { return nil }
            let end = stops.first { $0 > start.lowerBound && $0 >= start.upperBound } ?? source.endIndex
            var body = String(source[start.upperBound..<end])
            // "Cum se simte când ne este împlinită această nevoie: …": the words up to the colon
            // still belong to the heading.
            if part != .message, let colon = body.firstIndex(of: ":"), body.distance(from: body.startIndex, to: colon) <= 70 {
                body = String(body[body.index(after: colon)...])
            }
            let clean = tidy(body)
            return clean.isEmpty ? nil : clean
        }

        var result = Result()
        if let need = section(.need) {
            result.need = needTitle(need)
            result.matchedNeed = match(need, in: needs)
        }
        result.feels = section(.feels)
        result.title = section(.gift).map(firstLine)
        result.forYou = section(.forYou)
        if let message = section(.message) {
            // Only the part for yourself, when the email has one ("Iar pentru tine: …").
            for marker in ["pentru tine:", "for you:", "for yourself:"] {
                if let range = message.range(of: marker, options: searchOptions, range: nil) {
                    let mine = tidy(String(message[range.upperBound...]))
                    if !mine.isEmpty { result.message = mine }
                    break
                }
            }
        }
        result.question = section(.question).map(firstParagraph)
        return result
    }

    /// "nevoia de competență, de a te simți bun…" → "Competență".
    static func needTitle(_ text: String) -> String {
        var line = firstLine(text)
        for prefix in ["nevoia de a ", "nevoia de ", "the need to ", "the need for ", "need for "] {
            if line.lowercased().hasPrefix(prefix) {
                line = String(line.dropFirst(prefix.count))
                break
            }
        }
        if let cut = line.firstIndex(where: { $0 == "," || $0 == "." || $0 == ";" }) {
            line = String(line[..<cut])
        }
        line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        return line.prefix(1).uppercased() + line.dropFirst()
    }

    /// Word stems that point to a starter need, in Romanian and English.
    private static let stems: [String: [String]] = [
        "need.safety": ["sigurant", "stabilitat", "safety", "secur"],
        "need.care": ["grij", "alinar", "comfort", "being cared"],
        "need.competence": ["competent", "competence"],
        "need.autonomy": ["autonom"],
        "need.belonging": ["apartenent", "belong"],
        "need.seen": ["recunoast", "vazut", "seen", "recogni"],
        "need.play": ["joac", "joc", "play"],
        "need.rest": ["odihn", "to rest", "for rest"],
        "need.meaning": ["sens", "scop", "meaning", "purpose"],
    ]

    /// The need in the book that the email's need names: same title, or a starter need's stem.
    static func match(_ text: String, in needs: [Need]) -> String? {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let title = needTitle(text).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        if let same = needs.first(where: { $0.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) == title }) {
            return same.id
        }
        let head = String(folded.prefix(80))
        for need in needs {
            if let words = stems[need.id], words.contains(where: { head.contains($0) }) { return need.id }
        }
        return nil
    }

    static func removeLinks(_ text: String) -> String {
        let pattern = #"(https?://|www\.)\S+|\b[a-z0-9-]+\.(com|ro|net|org|ly|me|io)/\S*"#
        return text.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
    }

    /// Drops picture names, emoji and empty lines left by the email, and joins the rest.
    static func tidy(_ text: String) -> String {
        let lines = text.components(separatedBy: .newlines).map { line -> String in
            var scalars = String.UnicodeScalarView()
            for scalar in line.unicodeScalars {
                let emoji = scalar.properties.isEmojiPresentation || (scalar.properties.isEmoji && scalar.value > 0x2000)
                if !emoji && scalar.value != 0xFE0F && scalar.value != 0x200D { scalars.append(scalar) }
            }
            return String(scalars).trimmingCharacters(in: .whitespaces)
        }
        var kept: [String] = []
        for line in lines {
            let lower = line.lowercased()
            if [".png", ".jpg", ".jpeg", ".gif", ".heic"].contains(where: { lower.hasSuffix($0) }) && !line.contains(" ") { continue }
            if line.isEmpty {
                if kept.last?.isEmpty == false { kept.append("") }
                continue
            }
            kept.append(line)
        }
        while kept.last?.isEmpty == true { kept.removeLast() }
        return kept.joined(separator: "\n")
    }

    static func firstLine(_ text: String) -> String {
        let line = text.components(separatedBy: .newlines).first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? text
        var clean = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.hasSuffix(".") { clean.removeLast() }
        return clean
    }

    static func firstParagraph(_ text: String) -> String {
        text.components(separatedBy: "\n\n").first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? text
    }
}

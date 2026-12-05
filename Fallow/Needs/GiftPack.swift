import Foundation

/// A gift file: {id, title, needs: [{title, feels}], gifts: [{need, title, text, message, question}]}.
/// Importing it adds the gifts (and any need not in the book yet) and a series with them in
/// order, not started, so the person chooses when it begins.
struct GiftPack: Codable, Equatable, Sendable {
    struct PackNeed: Codable, Equatable, Sendable {
        var title: String
        var feels: String?
    }

    struct PackGift: Codable, Equatable, Sendable {
        /// The need's title, as in `needs` or as a need already in the book.
        var need: String?
        var title: String
        var text: String?
        var message: String?
        var question: String?
    }

    var id: String
    var title: String
    var needs: [PackNeed]?
    var gifts: [PackGift]

    enum PackError: Error, Equatable {
        case unreadable
        case empty
    }

    static func decode(_ data: Data) throws -> GiftPack {
        guard var pack = try? JSONDecoder().decode(GiftPack.self, from: data) else { throw PackError.unreadable }
        pack.title = String(pack.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        pack.gifts = pack.gifts.compactMap { gift in
            let title = String(gift.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
            guard !title.isEmpty else { return nil }
            return PackGift(
                need: gift.need?.trimmingCharacters(in: .whitespacesAndNewlines),
                title: title,
                text: gift.text.map { String($0.prefix(8000)) },
                message: gift.message.map { String($0.prefix(2000)) },
                question: gift.question.map { String($0.prefix(2000)) }
            )
        }
        guard !pack.gifts.isEmpty, !pack.id.isEmpty, !pack.title.isEmpty else { throw PackError.empty }
        return pack
    }
}

extension NeedsBook {
    /// Finds a need by its title (or a starter need's usual words), or adds it.
    mutating func needID(named title: String, feels: String? = nil) -> String? {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        if let id = GiftParser.match(clean, in: allNeeds) { return id }
        let need = Need(title: clean, feels: feels)
        save(need)
        return need.id
    }

    /// Whether a gift with this title from the same source is already in the book.
    func hasGift(titled title: String, source: String?) -> Gift? {
        let folded = title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return allGifts.first {
            $0.source == source && $0.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) == folded
        }
    }

    /// Imports a gift file. Gifts already imported from it stay as they are. Returns how many were added.
    @discardableResult
    mutating func importPack(_ pack: GiftPack) -> Int {
        var feelsByNeed: [String: String] = [:]
        for need in pack.needs ?? [] { feelsByNeed[need.title] = need.feels }
        var ids: [String] = []
        var added = 0
        for item in pack.gifts {
            if let existing = hasGift(titled: item.title, source: pack.title) {
                ids.append(existing.id)
                continue
            }
            let needId = item.need.flatMap { needID(named: $0, feels: feelsByNeed[$0]) }
            let gift = Gift(
                needId: needId, title: item.title, text: item.text ?? "",
                message: item.message, question: item.question, source: pack.title
            )
            save(gift)
            ids.append(gift.id)
            added += 1
        }
        if let index = series.firstIndex(where: { $0.title == pack.title }) {
            for id in ids where !series[index].giftIds.contains(id) { series[index].giftIds.append(id) }
        } else {
            save(GiftSeries(title: pack.title, start: nil, giftIds: ids))
        }
        return added
    }
}

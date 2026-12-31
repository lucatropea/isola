import Foundation

/// Riconosce lo stesso brano scritto in modi diversi ("Canzone - Remastered 2011" e "Canzone").
enum Matching {
    private static let inBrackets = "\\s*[\\(\\[][^\\(\\)\\[\\]]*\\b(feat\\.?|ft\\.|featuring|with|remaster(ed)?|radio edit|single version|album version|mono|stereo|bonus track|from)(?![a-z])[^\\(\\)\\[\\]]*[\\)\\]]"
    private static let afterDash = "\\s+-\\s+(from\\b.*|[^-]*\\b(remaster(ed)?|radio edit|single version|album version|mono|stereo|bonus track|feat\\.?)(?![a-z]).*)$"

    static func cleanTitle(_ title: String) -> String {
        var result = title
        for pattern in [inBrackets, afterDash] {
            result = result.replacingOccurrences(
                of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        result = result.trimmingCharacters(in: .whitespaces)
        return result.isEmpty ? title : result
    }

    /// Solo lettere e numeri, senza accenti né maiuscole.
    static func key(_ text: String) -> String {
        text.folding(
            options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
            locale: Locale(identifier: "en_US_POSIX"))
            .filter { $0.isLetter || $0.isNumber }
    }

    static func sameTitle(_ first: String, _ second: String) -> Bool {
        let a = key(cleanTitle(first))
        let b = key(cleanTitle(second))
        if a.isEmpty || b.isEmpty { return first.lowercased() == second.lowercased() }
        return a == b
    }

    static func sameArtist(_ first: String, _ second: String) -> Bool {
        let a = key(first)
        let b = key(second)
        if a == b { return !a.isEmpty }
        return min(a.count, b.count) >= 4 && (a.contains(b) || b.contains(a))
    }
}

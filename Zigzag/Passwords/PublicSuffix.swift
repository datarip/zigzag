import Foundation

/// The registrable domain of a host ("netflix.com" for www.netflix.com, "bbc.co.uk" for news.bbc.co.uk, and
/// "alice.github.io" for alice.github.io, which is someone else's site from bob.github.io), from the Public
/// Suffix List that every browser uses. Used to offer a password across one site's subdomains, never further.
nonisolated enum PublicSuffix {
    private struct Rules: Sendable {
        var exact: Set<String> = []
        var wildcard: Set<String> = []
        var exception: Set<String> = []
    }

    private static let rules: Rules = {
        var rules = Rules()
        guard let url = Bundle.main.url(forResource: "public_suffix_list", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return rules }
        for line in text.split(whereSeparator: \.isNewline) {
            let rule = line.trimmingCharacters(in: .whitespaces).lowercased()
            if rule.isEmpty || rule.hasPrefix("//") { continue }
            if rule.hasPrefix("!") { rules.exception.insert(String(rule.dropFirst())) }
            else if rule.hasPrefix("*.") { rules.wildcard.insert(String(rule.dropFirst(2))) }
            else { rules.exact.insert(rule) }
        }
        return rules
    }()

    /// Whether the list is there; without it nothing is shared across subdomains.
    static var isLoaded: Bool { !rules.exact.isEmpty }

    /// The registrable domain, or nil when there isn't a safe answer: an IP address, a bare public suffix, a host
    /// with international labels (the list spells those in Unicode), or no list.
    static func registrableDomain(_ host: String) -> String? {
        guard isLoaded else { return nil }
        // Trim dots and lowercase without making a CharacterSet or copying when nothing changes.
        var start = host.startIndex, end = host.endIndex
        while start < end, host[start] == "." { start = host.index(after: start) }
        while end > start {
            let previous = host.index(before: end)
            if host[previous] == "." { end = previous } else { break }
        }
        let trimmedHost = host[start..<end]
        guard !trimmedHost.isEmpty, !trimmedHost.contains(":"), trimmedHost.contains(".") else { return nil }
        let host = trimmedHost.utf8.contains(where: { $0 >= 65 && $0 <= 90 }) ? trimmedHost.lowercased() : String(trimmedHost)
        let labels = host.split(separator: ".")
        guard !labels.contains(where: { $0.hasPrefix("xn--") }) else { return nil }
        var hasLetter = false
        for byte in host.utf8 where byte != 46 && !(byte >= 48 && byte <= 57) {
            hasLetter = true
            break
        }
        guard hasLetter else { return nil }
        // The common three-label host (www.example.com, docs.example.org) avoids joined candidates.
        if labels.count == 3 {
            let last = String(labels[2])
            let lastTwo = String(host[labels[1].startIndex...])
            if rules.exception.contains(host) { return host }
            if rules.exact.contains(host) { return nil }
            if rules.wildcard.contains(lastTwo) { return nil }
            if rules.exception.contains(lastTwo) { return lastTwo }
            if rules.exact.contains(lastTwo) { return host }
            if rules.wildcard.contains(last) { return host }
            if rules.exception.contains(last) { return last }
            return lastTwo
        }
        // The longest rule that matches; an exception rule cuts one label off its own length.
        var suffixLength = 1
        for i in 0..<labels.count {
            let candidate = i == 0 ? host : String(host[labels[i].startIndex...])
            let length = labels.count - i
            if rules.exception.contains(candidate) { suffixLength = length - 1; break }
            if rules.exact.contains(candidate) { suffixLength = max(suffixLength, length) }
            if i + 1 < labels.count {
                let wildcard = String(host[labels[i + 1].startIndex...])
                if rules.wildcard.contains(wildcard) { suffixLength = max(suffixLength, length) }
            }
        }
        guard labels.count > suffixLength else { return nil }
        return labels.suffix(suffixLength + 1).joined(separator: ".")
    }
}

import Foundation

/// Snapshot of all feature configurations — passed to ConnectionHandler for thread-safety
struct ProxyConfig: Sendable {
    let mockRules: [MockRule]
    let mapLocalRules: [MapLocalRule]
    let mapRemoteRules: [MapRemoteRule]
    let breakpointRules: [BreakpointRule]
    let throttleLatencyMs: Int
    let isThrottleEnabled: Bool
    let domainFilterRules: [DomainFilterRule]

    /// Determine how the proxy should handle a URL based on combined block + allow lists
    enum FilterAction {
        case process     // Full processing: log, apply rules, MITM
        case passthrough // Forward silently without logging or rules
        case block       // Drop the connection entirely
    }

    func filterAction(for url: String) -> FilterAction {
        let host = extractHost(from: url)
        let blockRules = domainFilterRules.filter { $0.isEnabled && $0.listType == .block }
        let allowRules = domainFilterRules.filter { $0.isEnabled && $0.listType == .allow }
        // 0. Block list always wins over allow — if host matches a block rule, drop it
        if !blockRules.isEmpty && matchesDomain(host: host, rules: blockRules) {
            return .block
        }

        // 1. If allow list has entries, only allow-listed hosts get full processing
        //    Non-matching hosts passthrough silently
        if !allowRules.isEmpty {
            return matchesDomain(host: host, rules: allowRules) ? .process : .passthrough
        }

        // 2. With no allow list, process all traffic by default so the proxy behaves
        // like a network inspector. Passthrough remains available by adding an
        // explicit allow list and leaving unrelated domains out of it.
        return .process
    }

    private func matchesDomain(host: String, rules: [DomainFilterRule]) -> Bool {
        let h = normalizedHost(host)
        return rules.contains { rule in
            let domain = normalizedHost(rule.domain)
            if h == domain { return true }
            if h.hasSuffix("." + domain) { return true }
            if domain.contains("*") {
                let escaped = NSRegularExpression.escapedPattern(for: domain)
                let pattern = "^" + escaped.replacingOccurrences(of: "\\*", with: ".*") + "$"
                return (try? Regex(pattern).firstMatch(in: h)) != nil
            }
            return false
        }
    }

    private func extractHost(from url: String) -> String {
        if url.contains("://"), let parsedURL = URL(string: url), let host = parsedURL.host {
            return normalizedHost(host)
        }
        return normalizedHost(url)
    }

    /// Normalizes values coming from CONNECT targets, Host headers, URLs, and the
    /// domain filter editor. In particular, `host:443` must match `host`.
    private func normalizedHost(_ value: String) -> String {
        var candidate = value.trimmingCharacters(in: .whitespacesAndNewlines)

        // Be tolerant if a raw request line is ever passed in accidentally.
        if let firstToken = candidate.split(whereSeparator: { $0.isWhitespace }).first {
            candidate = String(firstToken)
        }

        if candidate.contains("://"), let parsedURL = URL(string: candidate), let host = parsedURL.host {
            candidate = host
        } else {
            candidate = candidate.split(separator: "/", maxSplits: 1).first.map(String.init) ?? candidate
        }

        // Preserve IPv6 literals in brackets, but remove an explicit port.
        if candidate.hasPrefix("["), let closingBracket = candidate.firstIndex(of: "]") {
            candidate = String(candidate[candidate.index(after: candidate.startIndex)..<closingBracket])
        } else if let colon = candidate.lastIndex(of: ":"),
                  Int(candidate[candidate.index(after: colon)...]) != nil {
            candidate = String(candidate[..<colon])
        }

        return candidate
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
    }
}

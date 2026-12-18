import Foundation

/// Direction for breakpoint interception (kept for backwards compatibility)
enum BreakpointDirection: String, Codable, CaseIterable, Sendable {
    case request = "Request"
    case response = "Response"
    case both = "Both"
}

/// A rule that determines when to pause a request for editing (Proxyman-compatible)
struct BreakpointRule: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var isEnabled: Bool
    var urlPattern: String
    var httpMethod: String
    var breakOnRequest: Bool
    var breakOnResponse: Bool

    var direction: BreakpointDirection {
        get {
            if breakOnRequest && breakOnResponse { return .both }
            if breakOnRequest { return .request }
            return .response
        }
        set {
            switch newValue {
            case .request:
                breakOnRequest = true
                breakOnResponse = false
            case .response:
                breakOnRequest = false
                breakOnResponse = true
            case .both:
                breakOnRequest = true
                breakOnResponse = true
            }
        }
    }

    init(
        id: UUID = UUID(),
        name: String = "New Breakpoint",
        isEnabled: Bool = true,
        urlPattern: String = "*",
        httpMethod: String = "*",
        breakOnRequest: Bool = false,
        breakOnResponse: Bool = true
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.urlPattern = urlPattern
        self.httpMethod = httpMethod
        self.breakOnRequest = breakOnRequest
        self.breakOnResponse = breakOnResponse
    }

    enum CodingKeys: String, CodingKey {
        case id, name, isEnabled, urlPattern, httpMethod, breakOnRequest, breakOnResponse, direction
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Breakpoint"
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        urlPattern = try container.decodeIfPresent(String.self, forKey: .urlPattern) ?? "*"
        httpMethod = try container.decodeIfPresent(String.self, forKey: .httpMethod) ?? "*"

        if let req = try container.decodeIfPresent(Bool.self, forKey: .breakOnRequest),
           let resp = try container.decodeIfPresent(Bool.self, forKey: .breakOnResponse) {
            breakOnRequest = req
            breakOnResponse = resp
        } else if let dir = try container.decodeIfPresent(BreakpointDirection.self, forKey: .direction) {
            switch dir {
            case .request:
                breakOnRequest = true
                breakOnResponse = false
            case .response:
                breakOnRequest = false
                breakOnResponse = true
            case .both:
                breakOnRequest = true
                breakOnResponse = true
            }
        } else {
            breakOnRequest = false
            breakOnResponse = true
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(urlPattern, forKey: .urlPattern)
        try container.encode(httpMethod, forKey: .httpMethod)
        try container.encode(breakOnRequest, forKey: .breakOnRequest)
        try container.encode(breakOnResponse, forKey: .breakOnResponse)
        try container.encode(direction, forKey: .direction)
    }
}

/// Editable request/response that the breakpoint editor works with
struct BreakpointEdit: Identifiable, Sendable {
    let id: UUID
    let direction: BreakpointDirection
    var method: String
    var url: String
    var headers: [String: String]
    var body: String
    var statusCode: Int?
    var breakOnResponse: Bool

    init(
        id: UUID = UUID(),
        direction: BreakpointDirection,
        method: String,
        url: String,
        headers: [String: String],
        body: String,
        statusCode: Int? = nil,
        breakOnResponse: Bool = false
    ) {
        self.id = id
        self.direction = direction
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
        self.statusCode = statusCode
        self.breakOnResponse = breakOnResponse
    }
}

/// Outcome of a breakpoint decision (Proxyman-compatible: Execute, Cancel, Abort)
enum BreakpointAction: Sendable {
    /// Execute with modifications (breakOnResponse specifies whether to pause on response as well)
    case execute(BreakpointEdit, breakOnResponse: Bool)
    /// Cancel/Bypass edits — continue original request/response as-is
    case cancel
    /// Abort connection — terminate and return HTTP 503
    case abort
}

/// Manages breakpoint rules and pending paused connections (Proxyman-compatible)
@MainActor
@Observable
final class BreakpointManager {
    struct PendingItem: Identifiable {
        let id: UUID
        var edit: BreakpointEdit
        let originalEdit: BreakpointEdit
        var continuations: [CheckedContinuation<BreakpointAction, Never>]
    }

    var rules: [BreakpointRule] = []
    var pendingQueue: [PendingItem] = []
    var selectedPendingID: UUID?

    var activeItem: PendingItem? {
        if let sel = selectedPendingID, let item = pendingQueue.first(where: { $0.id == sel }) {
            return item
        }
        return pendingQueue.first
    }

    var pendingCount: Int {
        pendingQueue.count
    }

    var hasPending: Bool {
        !pendingQueue.isEmpty
    }

    func addRule(_ rule: BreakpointRule) {
        rules.append(rule)
        save()
    }

    func updateRule(_ rule: BreakpointRule) {
        if let i = rules.firstIndex(where: { $0.id == rule.id }) {
            rules[i] = rule
            save()
        }
    }

    func deleteRule(id: UUID) {
        rules.removeAll { $0.id == id }
        save()
    }

    func toggleRule(id: UUID) {
        if let i = rules.firstIndex(where: { $0.id == id }) {
            rules[i].isEnabled.toggle()
            save()
        }
    }

    /// Check if a request should hit a breakpoint (called from proxy thread)
    nonisolated func shouldBreak(method: String, url: String, direction: BreakpointDirection, rules: [BreakpointRule]) -> Bool {
        let upperMethod = method.uppercased()
        for rule in rules where rule.isEnabled {
            // Do not break on CORS preflight OPTIONS requests unless the rule explicitly specified "OPTIONS"
            if upperMethod == "OPTIONS" && rule.httpMethod.uppercased() != "OPTIONS" {
                continue
            }
            if rule.httpMethod != "*" && rule.httpMethod.uppercased() != upperMethod {
                continue
            }

            let matchesDirection: Bool
            switch direction {
            case .request:
                matchesDirection = rule.breakOnRequest
            case .response:
                matchesDirection = rule.breakOnResponse
            case .both:
                matchesDirection = rule.breakOnRequest || rule.breakOnResponse
            }
            guard matchesDirection else { continue }

            if matchesRulePattern(url: url, pattern: rule.urlPattern) {
                return true
            }
        }
        return false
    }

    nonisolated private func matchesRulePattern(url: String, pattern: String) -> Bool {
        let trimmed = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "*" {
            return true
        }
        if trimmed.contains("*") || trimmed.hasPrefix("regex:") {
            return RegexCache.shared.matchesPattern(url: url, pattern: trimmed)
        }
        // Substring check (case-insensitive) for standard URLs / domains / paths
        if url.localizedCaseInsensitiveContains(trimmed) {
            return true
        }
        // Fallback to exact regex match
        return RegexCache.shared.matchesPattern(url: url, pattern: trimmed)
    }

    /// Present a breakpoint edit to the user and wait for their decision.
    /// Deduplicates identical requests/retries so the UI never displays duplicate tabs.
    func waitForDecision(edit: BreakpointEdit) async -> BreakpointAction {
        return await withCheckedContinuation { cont in
            // Check if there is an existing pending request with identical direction, method, and URL
            if let existingIndex = self.pendingQueue.firstIndex(where: {
                $0.edit.direction == edit.direction &&
                $0.edit.method.uppercased() == edit.method.uppercased() &&
                $0.edit.url == edit.url &&
                $0.edit.body == edit.body
            }) {
                // Duplicate retry arrived (e.g. browser retry or React StrictMode duplicate)
                // Coalesce into existing pending item
                self.pendingQueue[existingIndex].continuations.append(cont)
                return
            }

            let item = PendingItem(id: edit.id, edit: edit, originalEdit: edit, continuations: [cont])
            self.pendingQueue.append(item)
            if self.selectedPendingID == nil {
                self.selectedPendingID = item.id
            }
        }
    }

    /// User chose Execute (Proxyman: applies modifications and forwards)
    func execute(id: UUID, modified: BreakpointEdit, breakOnResponse: Bool = false) {
        if let index = pendingQueue.firstIndex(where: { $0.id == id }) {
            let item = pendingQueue.remove(at: index)
            // Primary connection forwards with user modifications
            if let primary = item.continuations.first {
                primary.resume(returning: .execute(modified, breakOnResponse: breakOnResponse))
            }
            // Duplicate retries: abort if request direction so backend isn't hit twice,
            // or deliver response if response direction
            for dup in item.continuations.dropFirst() {
                if item.edit.direction == .request {
                    dup.resume(returning: .abort)
                } else {
                    dup.resume(returning: .execute(modified, breakOnResponse: false))
                }
            }
        }
        if selectedPendingID == id {
            selectedPendingID = pendingQueue.first?.id
        }
    }

    /// User chose Cancel (Proxyman: ignores edits and forwards original request/response)
    func cancel(id: UUID) {
        if let index = pendingQueue.firstIndex(where: { $0.id == id }) {
            let item = pendingQueue.remove(at: index)
            for cont in item.continuations {
                cont.resume(returning: .cancel)
            }
        }
        if selectedPendingID == id {
            selectedPendingID = pendingQueue.first?.id
        }
    }

    /// User chose Abort (Proxyman: terminates connection, returns HTTP 503)
    func abort(id: UUID) {
        if let index = pendingQueue.firstIndex(where: { $0.id == id }) {
            let item = pendingQueue.remove(at: index)
            for cont in item.continuations {
                cont.resume(returning: .abort)
            }
        }
        if selectedPendingID == id {
            selectedPendingID = pendingQueue.first?.id
        }
    }

    /// User chose Execute All (executes all currently paused requests)
    func executeAll() {
        while !pendingQueue.isEmpty {
            let item = pendingQueue.removeFirst()
            if let primary = item.continuations.first {
                primary.resume(returning: .execute(item.edit, breakOnResponse: item.edit.breakOnResponse))
            }
            for dup in item.continuations.dropFirst() {
                if item.edit.direction == .request {
                    dup.resume(returning: .abort)
                } else {
                    dup.resume(returning: .execute(item.edit, breakOnResponse: false))
                }
            }
        }
        selectedPendingID = nil
    }

    /// User chose Abort All (aborts all currently paused requests)
    func abortAll() {
        while !pendingQueue.isEmpty {
            let item = pendingQueue.removeFirst()
            for cont in item.continuations {
                cont.resume(returning: .abort)
            }
        }
        selectedPendingID = nil
    }

    /// User closed the sheet without action (cancels/bypasses all to avoid blocking)
    func cancelAll() {
        while !pendingQueue.isEmpty {
            let item = pendingQueue.removeFirst()
            for cont in item.continuations {
                cont.resume(returning: .cancel)
            }
        }
        selectedPendingID = nil
    }

    private static var storeURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("ProxyMock", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("breakpoints.json")
    }

    func load() {
        guard let data = try? Data(contentsOf: Self.storeURL) else { return }
        rules = (try? JSONDecoder().decode([BreakpointRule].self, from: data)) ?? []
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(rules) else { return }
        try? data.write(to: Self.storeURL, options: .atomic)
    }
}

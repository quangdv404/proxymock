import SwiftUI

struct BreakpointsView: View {
    @Environment(AppState.self) private var appState
    @State private var editingRule: BreakpointRule?
    @State private var showSessionModal: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("Breakpoints")
                    .font(.headline)
                Spacer()
                Button { editingRule = BreakpointRule() } label: {
                    Label("Add Breakpoint", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                Text("\(appState.breakpointManager.rules.count) rules")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(.bar)
            Divider()

            if appState.breakpointManager.rules.isEmpty {
                VStack(spacing: 16) {
                    Spacer()
                    Image(systemName: "pause.circle")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)
                    Text("No breakpoints defined")
                        .font(.title3).foregroundStyle(.secondary)
                    Text("Breakpoints pause requests/responses so you can inspect and edit them before they continue.")
                        .font(.callout).foregroundStyle(.tertiary).multilineTextAlignment(.center)
                    Button("Add Breakpoint") { editingRule = BreakpointRule() }
                        .buttonStyle(.borderedProminent)
                    Spacer()
                }
                .padding()
            } else {
                List {
                    ForEach(appState.breakpointManager.rules) { rule in
                        HStack(spacing: 12) {
                            Button {
                                appState.breakpointManager.toggleRule(id: rule.id)
                            } label: {
                                Image(systemName: rule.isEnabled ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(rule.isEnabled ? .green : .secondary)
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: rule.name).font(.headline)
                                HStack(spacing: 6) {
                                    Text(verbatim: rule.httpMethod).font(.caption.monospaced().bold())
                                        .foregroundStyle(.white).padding(.horizontal, 4).padding(.vertical, 1)
                                        .background(Color.blue).clipShape(RoundedRectangle(cornerRadius: 3))

                                    Text(verbatim: rule.urlPattern).font(.caption.monospaced()).foregroundStyle(.secondary)

                                    if rule.breakOnRequest {
                                        Text("Request")
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.orange.opacity(0.18))
                                            .foregroundStyle(.orange)
                                            .clipShape(RoundedRectangle(cornerRadius: 3))
                                    }
                                    if rule.breakOnResponse {
                                        Text("Response")
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.green.opacity(0.18))
                                            .foregroundStyle(.green)
                                            .clipShape(RoundedRectangle(cornerRadius: 3))
                                    }
                                }
                            }
                            Spacer()
                            Button { editingRule = rule } label: { Image(systemName: "pencil") }.buttonStyle(.plain)
                            Button { appState.breakpointManager.deleteRule(id: rule.id) } label: {
                                Image(systemName: "trash").foregroundStyle(.red)
                            }.buttonStyle(.plain)
                        }
                        .padding(.vertical, 4)
                        .opacity(rule.isEnabled ? 1 : 0.5)
                    }
                }
                .listStyle(.plain)
            }

            // Pending breakpoint banner
            if appState.breakpointManager.hasPending, let active = appState.breakpointManager.activeItem {
                VStack(spacing: 8) {
                    Divider()
                    HStack(spacing: 12) {
                        Image(systemName: "pause.circle.fill").foregroundStyle(.orange).font(.title2)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("Breakpoint active!")
                                    .font(.callout.bold())
                                    .foregroundStyle(.orange)
                                Text(verbatim: "(\(active.edit.direction.rawValue))")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                if appState.breakpointManager.pendingCount > 1 {
                                    Text(verbatim: "(\(appState.breakpointManager.pendingCount) paused)")
                                        .font(.caption.monospaced().bold())
                                        .foregroundStyle(.orange)
                                }
                            }
                            Text(verbatim: "\(active.edit.method) \(active.edit.url)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button("Abort", role: .destructive) {
                            appState.breakpointManager.abort(id: active.id)
                        }
                        .buttonStyle(.bordered)

                        Button("Cancel") {
                            appState.breakpointManager.cancel(id: active.id)
                        }
                        .buttonStyle(.bordered)

                        Button("Execute") {
                            appState.breakpointManager.execute(id: active.id, modified: active.edit, breakOnResponse: active.edit.breakOnResponse)
                        }
                        .buttonStyle(.borderedProminent).tint(.green)
                    }
                    .padding(12)
                    .background(.orange.opacity(0.12))
                }
            }
        }
        .sheet(item: $editingRule) { rule in
            BreakpointRuleEditor(rule: rule, isNew: !appState.breakpointManager.rules.contains { $0.id == rule.id }) { saved in
                if appState.breakpointManager.rules.contains(where: { $0.id == saved.id }) {
                    appState.breakpointManager.updateRule(saved)
                } else {
                    appState.breakpointManager.addRule(saved)
                }
                editingRule = nil
            } onCancel: { editingRule = nil }
        }
        .onAppear { checkDraftRule() }
        .onChange(of: appState.draftBreakpointRule) { _, _ in checkDraftRule() }
    }

    private func checkDraftRule() {
        if let draft = appState.draftBreakpointRule {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                appState.draftBreakpointRule = nil
                editingRule = draft
            }
        }
    }
}

// MARK: - Rule Editor (Matching Proxyman)

struct BreakpointRuleEditor: View {
    @State var rule: BreakpointRule
    let isNew: Bool
    let onSave: (BreakpointRule) -> Void
    let onCancel: () -> Void

    private let methods = ["*", "GET", "POST", "PUT", "DELETE", "PATCH", "HEAD", "OPTIONS"]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(isNew ? "New Breakpoint" : "Edit Breakpoint").font(.title2.bold())
                Spacer()
                Button("Cancel") { onCancel() }.keyboardShortcut(.cancelAction)
                Button("Save") { onSave(rule) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
            .padding().background(.bar)
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    LabeledField(label: "Name") {
                        TextField("Breakpoint name", text: $rule.name)
                            .textFieldStyle(.roundedBorder)
                    }

                    Toggle("Enabled", isOn: $rule.isEnabled)

                    LabeledField(label: "URL Pattern") {
                        TextField("e.g. *api.example.com/v1/users* or keyword", text: $rule.urlPattern)
                            .textFieldStyle(.roundedBorder)
                            .font(.body.monospaced())
                    }

                    LabeledField(label: "HTTP Method") {
                        Picker("", selection: $rule.httpMethod) {
                            ForEach(methods, id: \.self) { Text($0 == "*" ? "Any (*)" : $0).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Intercept Stage (Proxyman)")
                            .font(.subheadline.bold())

                        Toggle(isOn: $rule.breakOnRequest) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Request")
                                    .font(.body.bold())
                                Text("Pause outgoing request from client before sending to server (edit URL, Method, Request Headers, Body)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Toggle(isOn: $rule.breakOnResponse) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Response")
                                    .font(.body.bold())
                                Text("Pause incoming response from server before delivering to client (edit Status Code, Headers, Real Response Body)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(14)
                    .background(Color.secondary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .padding(20)
            }
        }
        .frame(minWidth: 540, minHeight: 440)
    }
}

// MARK: - Proxyman-Style Breakpoint Session Window / View

struct BreakpointSessionView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(spacing: 0) {
            // Top Bar
            HStack(spacing: 12) {
                Image(systemName: "pause.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("Breakpoint")
                            .font(.title3.bold())
                        if let item = appState.breakpointManager.activeItem {
                            Text(verbatim: item.edit.direction == .request ? "REQUEST" : "RESPONSE")
                                .font(.caption.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(item.edit.direction == .request ? Color.orange.opacity(0.2) : Color.green.opacity(0.2))
                                .foregroundStyle(item.edit.direction == .request ? .orange : .green)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        if appState.breakpointManager.pendingCount > 1 {
                            Text(verbatim: "\(appState.breakpointManager.pendingCount) paused")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Spacer()

                if appState.breakpointManager.pendingCount > 1 {
                    Button("Abort All", role: .destructive) {
                        appState.breakpointManager.abortAll()
                    }
                    .buttonStyle(.bordered)

                    Button("Execute All") {
                        appState.breakpointManager.executeAll()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }
            }
            .padding(14)
            .background(.bar)
            Divider()

            // If multiple paused items, show selection tabs
            if appState.breakpointManager.pendingCount > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(appState.breakpointManager.pendingQueue) { item in
                            Button {
                                appState.breakpointManager.selectedPendingID = item.id
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(item.edit.direction == .request ? Color.orange : Color.green)
                                        .frame(width: 8, height: 8)
                                    Text(verbatim: item.edit.method)
                                        .font(.caption.monospaced().bold())
                                    Text(verbatim: endpointString(item.edit.url))
                                        .font(.caption.monospaced())
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(appState.breakpointManager.activeItem?.id == item.id ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.1))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
                .background(Color.secondary.opacity(0.04))
                Divider()
            }

            // Active Item Editor
            if let activeItem = appState.breakpointManager.activeItem {
                BreakpointActiveItemEditor(item: activeItem)
                    .id(activeItem.id)
            } else {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 44))
                        .foregroundStyle(.secondary)
                    Text("No active paused requests")
                        .font(.title3).foregroundStyle(.secondary)
                    Spacer()
                }
            }
        }
        .frame(minWidth: 780, minHeight: 560)
    }

    private func endpointString(_ urlString: String) -> String {
        guard let comps = URLComponents(string: urlString) else { return urlString }
        let path = comps.path
        return path.isEmpty ? (comps.host ?? urlString) : path
    }
}

// MARK: - Active Item Editor

struct BreakpointActiveItemEditor: View {
    @Environment(AppState.self) private var appState
    let item: BreakpointManager.PendingItem

    @State private var edit: BreakpointEdit
    @State private var showHeaders: Bool = false
    @State private var newHeaderKey: String = ""
    @State private var newHeaderValue: String = ""
    @State private var isAddingHeader: Bool = false

    private let methods = ["GET", "POST", "PUT", "DELETE", "PATCH", "HEAD", "OPTIONS"]

    init(item: BreakpointManager.PendingItem) {
        self.item = item
        _edit = State(initialValue: item.edit)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Overview Banner
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text(verbatim: edit.method)
                        .font(.subheadline.monospaced().bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(methodColor(edit.method))
                        .clipShape(RoundedRectangle(cornerRadius: 4))

                    Text(verbatim: edit.url)
                        .font(.callout.monospaced())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .textSelection(.enabled)

                    Spacer()

                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(edit.url, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .help("Copy URL")
                }

                if edit.direction == .request {
                    HStack {
                        Toggle("Also Break on Response", isOn: $edit.breakOnResponse)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.secondary.opacity(0.06))
            Divider()

            // Form content
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if edit.direction == .request {
                        SectionHeader(title: "Request Configuration", icon: "arrow.up.circle")

                        LabeledField(label: "HTTP Method") {
                            Picker("", selection: $edit.method) {
                                ForEach(methods, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden()
                            .frame(width: 140)
                        }

                        LabeledField(label: "URL") {
                            TextField("URL", text: $edit.url)
                                .textFieldStyle(.roundedBorder)
                                .font(.body.monospaced())
                        }
                    }

                    if edit.direction == .response {
                        SectionHeader(title: "Response Status", icon: "arrow.down.circle")

                        LabeledField(label: "Status Code") {
                            HStack(spacing: 10) {
                                TextField("Code", value: Binding(
                                    get: { edit.statusCode ?? 200 },
                                    set: { edit.statusCode = $0 }
                                ), format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 90)

                                if let code = edit.statusCode {
                                    Text(verbatim: httpStatusText(for: code))
                                        .font(.callout)
                                        .foregroundStyle(code >= 400 ? .red : .green)
                                }
                            }
                        }
                    }

                    // Headers
                    DisclosureGroup("Headers (\(edit.headers.count))", isExpanded: $showHeaders) {
                        VStack(spacing: 6) {
                            ForEach(edit.headers.keys.sorted(), id: \.self) { key in
                                HStack {
                                    Text(verbatim: key)
                                        .font(.caption.monospaced().bold())
                                        .frame(width: 160, alignment: .leading)
                                    TextField("Value", text: Binding(
                                        get: { edit.headers[key] ?? "" },
                                        set: { edit.headers[key] = $0 }
                                    ))
                                    .textFieldStyle(.roundedBorder)
                                    .font(.caption.monospaced())
                                    Button {
                                        edit.headers.removeValue(forKey: key)
                                    } label: {
                                        Image(systemName: "trash").foregroundStyle(.red)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            if isAddingHeader {
                                HStack {
                                    TextField("New Header", text: $newHeaderKey)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.caption.monospaced())
                                        .frame(width: 160)
                                    TextField("Header Value", text: $newHeaderValue)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.caption.monospaced())
                                    Button("Add") {
                                        let k = newHeaderKey.trimmingCharacters(in: .whitespaces)
                                        if !k.isEmpty {
                                            edit.headers[k] = newHeaderValue
                                            newHeaderKey = ""
                                            newHeaderValue = ""
                                            isAddingHeader = false
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                    Button("Cancel") { isAddingHeader = false }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                }
                                .padding(.top, 4)
                            } else {
                                HStack {
                                    Spacer()
                                    Button("+ Add Header") {
                                        isAddingHeader = true
                                    }
                                    .font(.caption)
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                                .padding(.top, 4)
                            }
                        }
                        .padding(.top, 4)
                    }

                    Divider()

                    // Body
                    HStack {
                        SectionHeader(
                            title: edit.direction == .response ? "Response Body (Real Server JSON)" : "Request Body",
                            icon: "doc.text"
                        )
                        Spacer()
                        if edit.direction == .response {
                            Text("Received from server — edit before delivering to app")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    PrettyJSONView(text: $edit.body, allowFullscreen: false, minHeight: 260)
                }
                .padding(18)
            }

            Divider()

            // Bottom Actions (Matching Proxyman: Abort, Cancel, Execute)
            HStack(spacing: 12) {
                // Abort (returns 503)
                Button(role: .destructive) {
                    appState.breakpointManager.abort(id: item.id)
                } label: {
                    Label("Abort", systemImage: "xmark.octagon")
                }
                .buttonStyle(.bordered)
                .help("Abort the request and return HTTP 503 Service Unavailable")

                Spacer()

                // Cancel (bypass edits, forward original)
                Button {
                    appState.breakpointManager.cancel(id: item.id)
                } label: {
                    Text("Cancel")
                }
                .buttonStyle(.bordered)
                .help("Discard any edits made in this editor and forward the original request/response")

                // Execute (forward with edits)
                Button {
                    appState.breakpointManager.execute(id: item.id, modified: edit, breakOnResponse: edit.breakOnResponse)
                } label: {
                    Label("Execute", systemImage: "play.fill")
                        .bold()
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .keyboardShortcut(.return, modifiers: [.command])
                .help("Apply edits and forward (⌘ + Return)")
            }
            .padding(14)
            .background(.bar)
        }
    }

    private func methodColor(_ method: String) -> Color {
        switch method.uppercased() {
        case "GET": return .blue
        case "POST": return .green
        case "PUT": return .orange
        case "DELETE": return .red
        case "PATCH": return .purple
        default: return .gray
        }
    }

    private func httpStatusText(for code: Int) -> String {
        switch code {
        case 200: return "200 OK"
        case 201: return "201 Created"
        case 204: return "204 No Content"
        case 400: return "400 Bad Request"
        case 401: return "401 Unauthorized"
        case 403: return "403 Forbidden"
        case 404: return "404 Not Found"
        case 500: return "500 Internal Server Error"
        case 502: return "502 Bad Gateway"
        case 503: return "503 Service Unavailable"
        default: return "\(code)"
        }
    }
}

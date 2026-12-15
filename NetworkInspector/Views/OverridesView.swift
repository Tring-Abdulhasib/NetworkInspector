import CodeEditor
import InspectorCore
import SwiftUI

struct OverridesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            List(selection: $model.selectedRuleID.deferred()) {
                ForEach(model.orderedRuleIDs, id: \.self) { id in
                    if let index = model.rules.firstIndex(where: { $0.id == id }) {
                        let rule = model.rules[index]
                        HStack {
                            Toggle("", isOn: $model.rules[index].isEnabled).labelsHidden().toggleStyle(.switch).controlSize(.mini)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 4) {
                                    Text(rule.name.isEmpty ? "Untitled" : rule.name)
                                    if model.isPinned(.rule, rule.id.uuidString) {
                                        Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.red).help("Pinned")
                                    }
                                }
                                Text(summary(rule)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        .tag(rule.id)
                        .contextMenu {
                            PinButton(kind: .rule, id: rule.id.uuidString, noun: "Override")
                            Divider()
                            Button("Delete", role: .destructive) { model.deleteRule(rule.id) }
                        }
                    }
                }
            }
            .frame(width: 250)
            .overlay {
                if model.rules.isEmpty {
                    ContentUnavailableView(
                        "No overrides",
                        systemImage: "square.and.pencil",
                        description: Text("Select a call in Traffic and click Override Response, or add one here.")
                    )
                }
            }

            Divider()

            Group {
                if let index = model.rules.firstIndex(where: { $0.id == model.selectedRuleID }) {
                    RuleEditor(rule: $model.rules[index])
                } else {
                    ContentUnavailableView("Select an override", systemImage: "square.and.pencil")
                }
            }
            .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Overrides")
        .toolbar {
            ToolbarItemGroup {
                Button { model.addEmptyRule() } label: { Label("Add", systemImage: "plus") }
                Button {
                    if let id = model.selectedRuleID { model.deleteRule(id) }
                } label: { Label("Delete", systemImage: "minus") }
                    .disabled(model.selectedRuleID == nil)
                Menu {
                    Button("Import Overrides…") { model.importRules() }
                    Button("Export Overrides…") { model.exportRules() }
                } label: { Label("Share", systemImage: "square.and.arrow.up") }
                    .help("Overrides are plain JSON: export them into a repo to share with the team")
            }
        }
    }

    private func summary(_ rule: OverrideRule) -> String {
        guard rule.hasCriteria else { return "No match criteria: matches nothing" }
        var parts: [String] = []
        if !rule.graphQLOperation.isEmpty { parts.append("GraphQL \(rule.graphQLOperation)") }
        if !rule.method.isEmpty { parts.append(rule.method) }
        if !rule.hostContains.isEmpty { parts.append(rule.hostContains) }
        if !rule.pathContains.isEmpty { parts.append(rule.pathContains) }
        let action = rule.action == .fail ? "fail" : "\(rule.statusCode)"
        return parts.joined(separator: " · ") + " → " + action
    }
}

private struct RuleEditor: View {
    @Binding var rule: OverrideRule
    @Environment(\.colorScheme) private var colorScheme
    private static let methods = ["", "GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"]

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $rule.name)
                Toggle("On", isOn: $rule.isEnabled)
            }
            Section {
                Picker("Method", selection: $rule.method) {
                    ForEach(Self.methods, id: \.self) { Text($0.isEmpty ? "Any" : $0).tag($0) }
                }
                TextField("Host contains", text: $rule.hostContains, prompt: Text("api.example.com"))
                TextField("Path contains", text: $rule.pathContains, prompt: Text("/v1/user"))
                TextField("GraphQL operation", text: $rule.graphQLOperation, prompt: Text("GetUserProfile"))
            } header: {
                Text("Match")
            } footer: {
                Text("Every filled-in field must match. GraphQL calls share one URL, so match them by operation name.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Respond with") {
                Picker("Action", selection: $rule.action) {
                    Text("Local response").tag(OverrideRule.Action.respond)
                    Text("Drop the connection").tag(OverrideRule.Action.fail)
                }
                .pickerStyle(.segmented)
                HStack {
                    Text("Delay")
                    TextField("", value: $rule.delayMilliseconds, format: .number).frame(width: 80)
                    Text("ms").foregroundStyle(.secondary)
                    Spacer()
                    Button("None") { rule.delayMilliseconds = 0 }
                    Button("Slow (3 s)") { rule.delayMilliseconds = 3000 }
                }
                if rule.action == .respond {
                    HStack {
                        Text("Status")
                        TextField("", value: $rule.statusCode, format: .number.grouping(.never)).frame(width: 80)
                        if !OverrideRule.statusRange.contains(rule.statusCode) {
                            Text("Use 100–599; this is sent as 500").font(.caption).foregroundStyle(.red)
                        }
                        Spacer()
                        ForEach([200, 401, 404, 500], id: \.self) { code in
                            Button(String(code)) { rule.statusCode = code }
                        }
                    }
                    VStack(alignment: .leading) {
                        Text("Headers (one per line, Name: value)")
                        TextEditor(text: headersText)
                            .font(.system(.callout, design: .monospaced))
                            .frame(minHeight: 50, maxHeight: 90)
                    }
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Body")
                            Spacer()
                            Button("Format JSON") { formatBody() }
                        }
                        if rule.body.count > CodeAppearance.highlightrCharacterLimit {
                            Text("Syntax highlighting paused above \(CodeAppearance.highlightrCharacterLimit.formatted()) characters to keep editing fast.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextEditor(text: $rule.body)
                                .font(.system(.callout, design: .monospaced))
                                .frame(minHeight: 240)
                        } else {
                            let contentType = rule.headers.first { $0.name.caseInsensitiveCompare("Content-Type") == .orderedSame }?.value
                            CodeEditor(
                                source: $rule.body,
                                language: CodeAppearance.language(contentType: contentType, body: rule.body),
                                theme: CodeAppearance.theme(for: colorScheme),
                                fontSize: .constant(12),
                                flags: [.selectable, .editable, .smartIndent]
                            )
                            .frame(minHeight: 240)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator, lineWidth: 1))
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var headersText: Binding<String> {
        Binding(
            get: { rule.headers.map { "\($0.name): \($0.value)" }.joined(separator: "\n") },
            set: { text in
                rule.headers = text.split(separator: "\n").compactMap { line in
                    let pair = line.split(separator: ":", maxSplits: 1)
                    guard pair.count == 2 else { return nil }
                    return HeaderField(name: pair[0].trimmingCharacters(in: .whitespaces),
                                       value: pair[1].trimmingCharacters(in: .whitespaces))
                }
            }
        )
    }

    private func formatBody() {
        guard let data = rule.body.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: pretty, encoding: .utf8) else { return }
        rule.body = text
    }
}

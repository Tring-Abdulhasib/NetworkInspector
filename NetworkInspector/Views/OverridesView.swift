import CodeEditor
import InspectorCore
import SwiftUI

/// Overrides, as in mockup D: the rules on the left with their switches and hits, the chosen rule's editor
/// on the right in three groups: Rule, Match and Respond with.
struct OverridesView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var listFocused: Bool

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Overrides").font(.system(size: 16, weight: .semibold))
                        Text(overridesSubtitle).font(.system(size: 11)).foregroundStyle(Theme.text2).lineLimit(1)
                            .numericTextTransition(for: [model.rules.count, model.activeRuleCount])
                    }
                    Spacer(minLength: 6)
                    Button("+ Add") { model.addEmptyRule() }
                        .buttonStyle(.headerProminent)
                    Button("Delete") {
                        if let id = model.selectedRuleID { model.deleteRule(id) }
                    }
                    .buttonStyle(.header)
                    .disabled(model.selectedRuleID == nil)
                    Menu {
                        Button("Import Overrides…") { model.importRules() }
                        Button("Export Overrides…") { model.exportRules() }
                    } label: {
                        Text("Share ▾")
                            .font(.system(size: 12))
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .foregroundStyle(Theme.text)
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Export Overrides… · Import Overrides…")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }

                if model.rules.isEmpty {
                    ContentUnavailableView(
                        "No overrides",
                        systemImage: "square.and.pencil",
                        description: Text("Select a call in Traffic and click Override response, or add one here.")
                    )
                    .frame(maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(model.orderedRuleIDs, id: \.self) { id in
                                if let index = model.rules.firstIndex(where: { $0.id == id }) {
                                    RuleRow(rule: $model.rules[index], summary: summary(model.rules[index]),
                                            selected: model.selectedRuleID == id) {
                                        listFocused = true
                                        if model.selectedRuleID != id { model.selectedRuleID = id }
                                    }
                                }
                            }
                            Text("Overrides are plain JSON. Export them into a repo to share with the team.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(Theme.text2)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .focusable()
                    .focusEffectDisabled()
                    .focused($listFocused)
                    .onKeyPress(.downArrow) { moveSelection(by: 1) }
                    .onKeyPress(.upArrow) { moveSelection(by: -1) }
                }
            }
            .frame(width: 380)
            Rectangle().fill(Theme.line).frame(width: 1)

            Group {
                if let index = model.rules.firstIndex(where: { $0.id == model.selectedRuleID }) {
                    RuleEditor(rule: $model.rules[index])
                } else {
                    ContentUnavailableView("Select an override", systemImage: "square.and.pencil")
                }
            }
            .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.bg)
    }

    private func moveSelection(by step: Int) -> KeyPress.Result {
        let ids = model.orderedRuleIDs
        guard !ids.isEmpty else { return .ignored }
        let current = model.selectedRuleID.flatMap { ids.firstIndex(of: $0) }
        let next = current.map { min(max($0 + step, 0), ids.count - 1) } ?? 0
        model.selectedRuleID = ids[next]
        return .handled
    }

    private var overridesSubtitle: String {
        let on = model.activeRuleCount
        return model.rules.isEmpty ? "Answer calls with your own data instead of the server's"
            : "\(model.rules.count) override\(model.rules.count == 1 ? "" : "s"), \(on) on · matching calls get local data, not the real server"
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

/// A rule in the list: its switch, name, what it matches, and a sparkline of the calls it answered.
private struct RuleRow: View {
    @Environment(AppModel.self) private var model
    @Binding var rule: OverrideRule
    let summary: String
    let selected: Bool
    let select: () -> Void

    var body: some View {
        let hits = model.overrideHits(for: rule)
        HStack(spacing: 10) {
            Toggle("", isOn: $rule.isEnabled).labelsHidden().toggleStyle(.switch).controlSize(.mini)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(rule.name.isEmpty ? "Untitled" : rule.name).font(.system(size: 12.5)).lineLimit(1)
                    if model.isPinned(.rule, rule.id.uuidString) {
                        Text("Pinned").font(.system(size: 11)).foregroundStyle(Theme.accent)
                    }
                }
                Text(summary).font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.text2).lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Sparkline(values: hits.perMinute).frame(width: 48, height: 16)
                Text("\(hits.count) hit\(hits.count == 1 ? "" : "s")").font(.system(size: 10).monospacedDigit()).foregroundStyle(Theme.text3)
            }
            .help("Calls this override answered (last \(AppModel.sparklineMinutes) minutes shown)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(selected ? Theme.selection : Color.clear)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
        .contentShape(Rectangle())
        .onTapGesture(perform: select)
        .contextMenu {
            PinButton(kind: .rule, id: rule.id.uuidString, noun: "Override")
            Divider()
            Button("Delete", role: .destructive) { model.deleteRule(rule.id) }
        }
    }
}

/// A text field in a small bordered box, for the override editor.
private struct BoxedField: ViewModifier {
    var width: CGFloat?

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.system(size: 12, design: .monospaced))
            .padding(.horizontal, 8)
            .frame(width: width, height: 24)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .background(Theme.bg, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.line2))
    }
}

private extension View {
    func boxed(width: CGFloat? = nil) -> some View { modifier(BoxedField(width: width)) }
}

private struct RuleEditor: View {
    @Binding var rule: OverrideRule
    @Environment(\.colorScheme) private var colorScheme
    private static let methods = ["", "GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Panel(title: "Rule") {
                    PanelRow(label: "Name", labelWidth: 150) {
                        TextField("", text: $rule.name, prompt: Text("WatchHistory fails with 500")).boxed()
                    }
                    PanelRow(label: "On", labelWidth: 150) {
                        Toggle("", isOn: $rule.isEnabled).labelsHidden().toggleStyle(.switch).controlSize(.small)
                        Spacer()
                    }
                }
                Panel(title: "Match") {
                    PanelRow(label: "Method", labelWidth: 150) {
                        Picker("", selection: $rule.method) {
                            ForEach(Self.methods, id: \.self) { Text($0.isEmpty ? "Any" : $0).tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        Spacer()
                    }
                    PanelRow(label: "Host contains", labelWidth: 150) {
                        TextField("", text: $rule.hostContains, prompt: Text("api.example.com")).boxed()
                    }
                    PanelRow(label: "Path contains", labelWidth: 150) {
                        TextField("", text: $rule.pathContains, prompt: Text("/v1/user")).boxed()
                    }
                    PanelRow(label: "GraphQL operation", labelWidth: 150) {
                        TextField("", text: $rule.graphQLOperation, prompt: Text("GetUserProfile")).boxed()
                    }
                    PanelNote("Every filled-in field must match. GraphQL calls share one URL, so match them by operation name.")
                }
                Panel(title: "Respond with") {
                    PanelRow(label: "Action", labelWidth: 150) {
                        Picker("Action", selection: $rule.action) {
                            Text("Local response").tag(OverrideRule.Action.respond)
                            Text("Drop the connection").tag(OverrideRule.Action.fail)
                        }
                        .pigeonTabs()
                        Spacer()
                    }
                    if rule.action == .respond {
                        PanelRow(label: "Status", labelWidth: 150) {
                            TextField("", value: $rule.statusCode, format: .number.grouping(.never)).boxed(width: 70)
                                .contentTransition(.numericText())
                            if OverrideRule.statusRange.contains(rule.statusCode) {
                                Text("Use 100–599").font(.system(size: 11.5)).foregroundStyle(Theme.text2)
                            } else {
                                Text("Use 100–599; this is sent as 500").font(.system(size: 11.5)).foregroundStyle(Theme.bad)
                            }
                            Spacer()
                            ForEach([200, 401, 404, 500], id: \.self) { code in
                                Button(String(code)) { rule.statusCode = code }.buttonStyle(.header)
                            }
                        }
                    }
                    PanelRow(label: "Delay", labelWidth: 150) {
                        TextField("", value: $rule.delayMilliseconds, format: .number).boxed(width: 70)
                        Text("ms").font(.system(size: 11.5)).foregroundStyle(Theme.text2)
                        Spacer()
                        Text("Presets:").font(.system(size: 11.5)).foregroundStyle(Theme.text2)
                        Button("None") { rule.delayMilliseconds = 0 }.buttonStyle(.header)
                        Button("Slow (3 s)") { rule.delayMilliseconds = 3000 }.buttonStyle(.header)
                    }
                    if rule.action == .respond {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Headers").font(.system(size: 12))
                                Text("one per line, Name: value").font(.system(size: 11.5)).foregroundStyle(Theme.text2)
                            }
                            TextEditor(text: headersText)
                                .font(.system(size: 12, design: .monospaced))
                                .scrollContentBackground(.hidden)
                                .padding(4)
                                .frame(minHeight: 50, maxHeight: 90)
                                .background(Theme.bg, in: RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Body").font(.system(size: 12))
                                Spacer()
                                Button("Format JSON") { formatBody() }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Theme.accent)
                            }
                            if rule.body.count > CodeAppearance.highlightrCharacterLimit {
                                Text("Syntax highlighting paused above \(CodeAppearance.highlightrCharacterLimit.formatted()) characters to keep editing fast.")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.text2)
                                TextEditor(text: $rule.body)
                                    .font(.system(size: 12, design: .monospaced))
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
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line2))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .background(Theme.bg)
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

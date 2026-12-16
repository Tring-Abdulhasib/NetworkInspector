import InspectorCore
import SwiftUI

/// Save calls in a format another tool can open: pick the format, which calls, and what to keep.
struct ExportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("exportFormat") private var formatName = LogFormat.har.rawValue
    @AppStorage("exportIncludeBodies") private var includeBodies = true
    @AppStorage("exportRedact") private var redactSecrets = true
    @AppStorage("exportIncludeMocked") private var includeMocked = true
    @State private var scope: ExportRequest.Scope

    init(request: ExportRequest) {
        _scope = State(initialValue: request.scope)
        self.request = request
    }

    let request: ExportRequest

    private var format: LogFormat { LogFormat(rawValue: formatName) ?? .har }
    private var options: ExportOptions {
        ExportOptions(includeBodies: includeBodies, redactSecrets: redactSecrets, includeMocked: includeMocked)
    }

    var body: some View {
        let chosen = model.records(for: scope)
        let included = LogExporter.exportable(chosen, as: format, options: options)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Export calls").font(.system(size: 16, weight: .semibold))
                Text("Save calls as a file that Charles, Proxyman, browser dev tools or Postman can open.")
                    .font(.system(size: 12.5)).foregroundStyle(Theme.text2)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 10)

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel("Format")
                ForEach(LogFormat.allCases) { option in
                    FormatRow(format: option, selected: option == format) { formatName = option.rawValue }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)

            VStack(alignment: .leading, spacing: 8) {
                SectionLabel("Calls")
                HStack(spacing: 6) {
                    ForEach(scopes, id: \.scope) { item in
                        ScopeChip(title: item.title, selected: scope == item.scope) { scope = item.scope }
                    }
                }
                .pigeonGlassGroup()
                SectionLabel("Options").padding(.top, 6)
                Toggle(isOn: $includeBodies) {
                    option("Include request and response bodies", "Off makes a small file with headers and timing only")
                }
                Toggle(isOn: $redactSecrets) {
                    option("Hide secrets", "Authorization, cookies and token values become “redacted”, so the file is safe to share")
                }
                Toggle(isOn: $includeMocked) {
                    option("Include calls answered by overrides", "They are marked as mocked in the file")
                }
            }
            .toggleStyle(.checkbox)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)

            Rectangle().fill(Theme.line).frame(height: 1).padding(.top, 8)
            HStack(spacing: 8) {
                Text(summary(chosen: chosen.count, included: included.count))
                    .font(.system(size: 11.5))
                    .foregroundStyle(included.isEmpty ? Theme.bad : Theme.text2)
                    .lineLimit(2)
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.header)
                Button("Export…") {
                    let scope = scope
                    let format = format
                    let options = options
                    dismiss()
                    Task { @MainActor in model.export(scope, as: format, options: options) }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.headerProminent)
                .disabled(included.isEmpty)
            }
            .pigeonGlassGroup()
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 640)
        .background(Theme.card)
        .foregroundStyle(Theme.text)
    }

    private var scopes: [(scope: ExportRequest.Scope, title: String)] {
        var items: [(ExportRequest.Scope, String)] = [
            (.shown, "Shown now: \(model.filteredRecords.count.formatted())"),
            (.all, "All: \(model.records.count.formatted())")
        ]
        if case .selected(let id) = request.scope {
            items.append((.selected(id), "This call"))
        } else if let id = model.selectedRecordID {
            items.append((.selected(id), "Selected: 1"))
        }
        let device: String? = {
            if case .device(let group) = request.scope { return group }
            if let group = model.deviceFilter { return group }
            return model.selectedRecord.map(DeviceName.group(for:))
        }()
        if let device {
            items.append((.device(device), "\(model.deviceName(for: device)): \(model.records(for: .device(device)).count.formatted())"))
        }
        let host: String? = {
            if case .host(let baseURL) = request.scope { return baseURL }
            return nil
        }()
        if let host {
            items.append((.host(host), "\(URL(string: host)?.host ?? host): \(model.records(for: .host(host)).count.formatted())"))
        }
        return items
    }

    private func option(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 12.5))
            Text(note).font(.system(size: 11.5)).foregroundStyle(Theme.text2)
        }
    }

    private func summary(chosen: Int, included: Int) -> String {
        if included == 0 { return "None of these calls fit this format." }
        var text = "\(included.formatted()) call\(included == 1 ? "" : "s") · .\(format.fileExtension)"
        let left = chosen - included
        if left > 0 {
            let why = format == .har || format == .charles ? "still waiting, not decrypted or mocked" : "mocked or not decrypted"
            text += " · \(left) left out (\(why))"
        }
        return text
    }
}

private struct FormatRow: View {
    let format: LogFormat
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Circle()
                    .strokeBorder(selected ? Theme.accent : Theme.line2, lineWidth: selected ? 4 : 1.5)
                    .frame(width: 14, height: 14)
                HStack(spacing: 5) {
                    Text(format.title).font(.system(size: 12.5, weight: .semibold))
                    Text(".\(format.fileExtension.components(separatedBy: ".").last ?? format.fileExtension)").font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.text2)
                }
                .frame(width: 240, alignment: .leading)
                Text(format.opensIn).font(.system(size: 11.5)).foregroundStyle(Theme.text2).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(selected ? Theme.selection : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? Theme.accent : Theme.line))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(format.canOpen ? "\(format.opensIn). Pigeon can open it again too." : format.opensIn)
    }
}

private struct ScopeChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .foregroundStyle(selected ? Theme.accent : Theme.text2)
                .overlay(Capsule().strokeBorder(selected ? Theme.accent : Theme.line2))
                .pigeonGlass(in: Capsule(), fallback: selected ? Theme.selection : .clear,
                             tint: selected ? Theme.accent.opacity(0.18) : nil, interactive: true)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

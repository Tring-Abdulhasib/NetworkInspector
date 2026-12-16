import AppKit
import Foundation
import InspectorCore
import UniformTypeIdentifiers

/// A short note after saving or opening a file.
struct FileMessage: Equatable {
    let id = UUID()
    let text: String
    let isError: Bool
}

/// What to export, and where the Export dialog was opened from.
struct ExportRequest: Identifiable {
    enum Scope: Hashable {
        case shown
        case all
        case selected(UUID)
        case device(String)
        case host(String)
    }

    let id = UUID()
    var scope: Scope
}

extension AppModel {

    // MARK: - Device cards

    struct DeviceSummary: Identifiable {
        let id: String
        let name: String
        let detail: String?
        let systemImage: String
        let count: Int
        let errors: Int
        let p50: TimeInterval?
        /// Calls in each of the last 15 minutes, oldest first.
        let perMinute: [Int]
        let topApps: [(key: String, name: String, count: Int)]
        let isPinned: Bool
        var isIdle: Bool { perMinute.allSatisfy { $0 == 0 } }
    }

    static let sparklineMinutes = 15

    /// One card per device and simulator, pinned first, then this Mac, then the rest by name. Hidden devices are left out.
    var deviceSummaries: [DeviceSummary] {
        let now = Date()
        var byGroup: [String: [HTTPRecord]] = [:]
        for record in records { byGroup[DeviceName.group(for: record), default: []].append(record) }
        let summaries = byGroup.compactMap { group, calls -> DeviceSummary? in
            guard !hiddenDevices.contains(group) else { return nil }
            var perMinute = Array(repeating: 0, count: Self.sparklineMinutes)
            var errors = 0
            var appCounts: [String: Int] = [:]
            var durations: [TimeInterval] = []
            for call in calls {
                let minute = Int(now.timeIntervalSince(call.startedAt) / 60)
                if minute >= 0, minute < Self.sparklineMinutes { perMinute[Self.sparklineMinutes - 1 - minute] += 1 }
                if Self.isError(call) { errors += 1 }
                if let key = appKey(for: call) { appCounts[key, default: 0] += 1 }
                if call.state == .completed, let duration = call.duration { durations.append(duration) }
            }
            let apps = appCounts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(3)
                .map { (key: $0.key, name: appName(forKey: $0.key), count: $0.value) }
            return DeviceSummary(id: group, name: deviceName(for: group), detail: deviceDetail(for: group),
                                 systemImage: deviceImage(for: group), count: calls.count, errors: errors,
                                 p50: Self.median(durations), perMinute: perMinute, topApps: apps,
                                 isPinned: isPinned(.device, group))
        }
        return summaries.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            if (a.id == DeviceName.localGroup) != (b.id == DeviceName.localGroup) { return a.id == DeviceName.localGroup }
            return (a.name, a.id) < (b.name, b.id)
        }
    }

    struct AppSummary: Identifiable {
        let entry: AppEntry
        let errors: Int
        /// Calls in each of the last 15 minutes, oldest first.
        let perMinute: [Int]
        let isPinned: Bool
        var id: String { entry.id }
        var name: String { entry.name }
        var count: Int { entry.count }
    }

    /// The apps of the chosen device (or of every device), pinned first, then busiest; system services last.
    var appSummaries: [AppSummary] {
        let now = Date()
        var counts: [String: Int] = [:]
        var errors: [String: Int] = [:]
        var perMinute: [String: [Int]] = [:]
        for record in records {
            if let device = deviceFilter, DeviceName.group(for: record) != device { continue }
            guard let key = appKey(for: record) else { continue }
            counts[key, default: 0] += 1
            if Self.isError(record) { errors[key, default: 0] += 1 }
            let minute = Int(now.timeIntervalSince(record.startedAt) / 60)
            if minute >= 0, minute < Self.sparklineMinutes {
                perMinute[key, default: Array(repeating: 0, count: Self.sparklineMinutes)][Self.sparklineMinutes - 1 - minute] += 1
            }
        }
        return counts.map { key, count in
            AppSummary(entry: appEntry(key: key, count: count), errors: errors[key] ?? 0,
                       perMinute: perMinute[key] ?? Array(repeating: 0, count: Self.sparklineMinutes),
                       isPinned: isPinned(.app, key))
        }
        .sorted {
            ($0.isPinned ? 0 : 1, $0.entry.isSystem ? 1 : 0, -$0.count, $0.name)
                < ($1.isPinned ? 0 : 1, $1.entry.isSystem ? 1 : 0, -$1.count, $1.name)
        }
    }

    /// The few items shown up front: the first `limit` (the list is already pinned first, then busiest), with
    /// the chosen one swapped in when it would otherwise be hidden. The rest go in the More menu.
    static func upfront<Item: Identifiable>(_ items: [Item], selected: Item.ID?, limit: Int = 3) -> (shown: [Item], more: [Item]) {
        var shown = Array(items.prefix(limit))
        if let selected, !shown.contains(where: { $0.id == selected }),
           let chosen = items.first(where: { $0.id == selected }) {
            if shown.count == limit { shown.removeLast() }
            shown.append(chosen)
        }
        let shownIDs = Set(shown.map(\.id))
        return (shown, items.filter { !shownIDs.contains($0.id) })
    }

    /// Calls in each of the last 15 minutes across every device, for the All devices card.
    var allPerMinute: [Int] {
        let now = Date()
        var perMinute = Array(repeating: 0, count: Self.sparklineMinutes)
        for record in records.reversed() {
            let minute = Int(now.timeIntervalSince(record.startedAt) / 60)
            if minute >= Self.sparklineMinutes { break }
            if minute >= 0 { perMinute[Self.sparklineMinutes - 1 - minute] += 1 }
        }
        return perMinute
    }

    var errorCount: Int { records.filter(Self.isError).count }

    static func isError(_ record: HTTPRecord) -> Bool {
        if case .failed = record.state { return true }
        return (record.statusCode ?? 0) >= 400
    }

    static func median(_ values: [TimeInterval]) -> TimeInterval? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        return sorted[sorted.count / 2]
    }

    // MARK: - Call details

    struct EndpointStats {
        let count: Int
        let failures: Int
        let p50: TimeInterval?
    }

    /// Calls today to the same endpoint as this one.
    func endpointStats(for record: HTTPRecord) -> EndpointStats {
        let calendar = Calendar.current
        let same = records.filter { $0.endpointKey == record.endpointKey && calendar.isDate($0.startedAt, inSameDayAs: record.startedAt) }
        let durations = same.compactMap { $0.state == .completed ? $0.duration : nil }
        return EndpointStats(count: same.count, failures: same.filter(Self.isError).count, p50: Self.median(durations))
    }

    // MARK: - Overrides

    /// How many calls a rule answered, and when (per minute, last 15 minutes).
    func overrideHits(for rule: OverrideRule) -> (count: Int, perMinute: [Int]) {
        let now = Date()
        var perMinute = Array(repeating: 0, count: Self.sparklineMinutes)
        var count = 0
        for record in records where record.overrideName == rule.name {
            count += 1
            let minute = Int(now.timeIntervalSince(record.startedAt) / 60)
            if minute >= 0, minute < Self.sparklineMinutes { perMinute[Self.sparklineMinutes - 1 - minute] += 1 }
        }
        return (count, perMinute)
    }

    // MARK: - Export

    func records(for scope: ExportRequest.Scope) -> [HTTPRecord] {
        switch scope {
        case .shown: filteredRecords
        case .all: records
        case .selected(let id): records.filter { $0.id == id }
        case .device(let group): records.filter { DeviceName.group(for: $0) == group }
        case .host(let baseURL): records.filter { $0.baseURL == baseURL }
        }
    }

    func openExport(_ scope: ExportRequest.Scope = .shown) {
        screen = .traffic
        exportRequest = ExportRequest(scope: scope)
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    /// Asks where to save, then writes the file in the background.
    func export(_ scope: ExportRequest.Scope, as format: LogFormat, options: ExportOptions) {
        let chosen = LogExporter.exportable(records(for: scope), as: format, options: options)
        guard !chosen.isEmpty else {
            showFileMessage("Nothing to export: none of these calls fit the \(format.title) format.", isError: true)
            return
        }
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd HH.mm"
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Pigeon \(stamp.string(from: Date())).\(format.fileExtension)"
        panel.allowedContentTypes = [UTType(filenameExtension: format.fileExtension.components(separatedBy: ".").last ?? "") ?? .data]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }

        var deviceNames: [UUID: String] = [:]
        var appNames: [UUID: String] = [:]
        for record in chosen {
            deviceNames[record.id] = deviceLabel(for: DeviceName.group(for: record))
            if let app = appLabel(for: record) { appNames[record.id] = app }
        }
        let context = ExportContext(deviceNames: deviceNames, appNames: appNames, creatorVersion: appVersion)
        let title = "Pigeon \(stamp.string(from: Date()))"
        Task.detached {
            let outcome: Result<Int, Error> = Result {
                let data = try LogExporter.export(chosen, as: format, options: options, context: context, title: title)
                try data.write(to: url, options: .atomic)
                return data.count
            }
            await MainActor.run { [weak self] in
                switch outcome {
                case .success(let size):
                    self?.showFileMessage("Saved \(chosen.count) call\(chosen.count == 1 ? "" : "s") as \(format.title), \(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)).")
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                case .failure(let error):
                    self?.showFileMessage("Couldn’t save: \(error.localizedDescription)", isError: true)
                }
            }
        }
    }

    // MARK: - Open

    static let openableTypes: [UTType] = ["har", "chlsj", "chls", "pigeon", "json"].compactMap { UTType(filenameExtension: $0) }

    func chooseLogFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Self.openableTypes
        panel.allowsMultipleSelection = true
        panel.message = "Open a HAR file, a Charles JSON session (.chlsj) or a Pigeon session."
        guard panel.runModal() == .OK else { return }
        for url in panel.urls { openLogFile(url) }
    }

    func openLogFile(_ url: URL) {
        let name = url.lastPathComponent
        Task.detached {
            let outcome = Result { try LogImporter.read(try Data(contentsOf: url), fileName: name) }
            await MainActor.run { [weak self] in
                guard let self else { return }
                switch outcome {
                case .success(let result):
                    let added = self.addImported(result.records)
                    self.screen = .traffic
                    var text = "Opened \(added) call\(added == 1 ? "" : "s") from \(name) (\(result.format.title))."
                    if result.skipped > 0 { text += " \(result.skipped) couldn’t be read." }
                    if added < result.records.count { text += " \(result.records.count - added) were already here." }
                    if result.format != .pigeon { self.deviceFilter = "file:\(name)" }
                    self.showFileMessage(text)
                case .failure(let error):
                    self.showFileMessage("Couldn’t open \(name): \(error.localizedDescription)", isError: true)
                }
            }
        }
    }
}

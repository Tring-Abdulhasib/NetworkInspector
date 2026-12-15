import Foundation
import InspectorCore
import Observation

/// The Composer's tabs: requests to edit and send by hand, saved between launches.
@MainActor
@Observable
final class ComposerModel {
    enum ResponseState: Equatable {
        case sending
        case done(ComposedResponse)
        case failed(String)
    }

    var tabs: [ComposedRequest] { didSet { save() } }
    var selectedID: UUID?
    private(set) var responses: [UUID: ResponseState] = [:]
    /// A note from the last cURL import, such as parts that were left out.
    var importMessage: String?

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private var sendTasks: [UUID: Task<Void, Never>] = [:]

    init(fileURL: URL) {
        self.fileURL = fileURL
        let saved = (try? Data(contentsOf: fileURL)).flatMap { try? JSONDecoder().decode([ComposedRequest].self, from: $0) } ?? []
        tabs = saved.isEmpty ? [ComposedRequest()] : saved
        selectedID = tabs.first?.id
    }

    var selectedIndex: Int? { tabs.firstIndex { $0.id == selectedID } }

    // MARK: Tabs

    @discardableResult
    func newTab(_ request: ComposedRequest = ComposedRequest()) -> UUID {
        tabs.append(request)
        selectedID = request.id
        return request.id
    }

    func close(_ id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        sendTasks[id]?.cancel()
        sendTasks[id] = nil
        responses[id] = nil
        tabs.remove(at: index)
        if tabs.isEmpty { tabs = [ComposedRequest()] }
        if selectedID == id { selectedID = tabs[min(index, tabs.count - 1)].id }
    }

    func duplicate(_ id: UUID) {
        guard let original = tabs.first(where: { $0.id == id }) else { return }
        var copy = original
        copy.id = UUID()
        newTab(copy)
    }

    /// A captured call in a new tab, ready to edit and resend.
    func open(_ record: HTTPRecord) {
        newTab(ComposedRequest.from(record))
        importMessage = nil
    }

    // MARK: cURL

    /// Replaces the selected tab with the command, or opens a new tab when the selected one is in use.
    func importCurl(_ command: String) -> Bool {
        do {
            let result = try CurlParser.parse(command)
            var request = result.request
            if let index = selectedIndex, tabs[index].url.isEmpty, tabs[index].body.isEmpty {
                request.id = tabs[index].id
                tabs[index] = request
                responses[request.id] = nil
            } else {
                newTab(request)
            }
            importMessage = result.warnings.isEmpty ? nil : result.warnings.joined(separator: " ")
            return true
        } catch {
            importMessage = error.localizedDescription
            return false
        }
    }

    /// Puts a cURL command into the selected tab, keeping the tab.
    func replaceSelected(withCurl command: String) {
        guard let index = selectedIndex, let result = try? CurlParser.parse(command) else { return }
        var request = result.request
        request.id = tabs[index].id
        tabs[index] = request
        importMessage = result.warnings.isEmpty ? nil : result.warnings.joined(separator: " ")
    }

    // MARK: Sending

    func send(_ id: UUID) {
        guard let request = tabs.first(where: { $0.id == id }) else { return }
        sendTasks[id]?.cancel()
        responses[id] = .sending
        sendTasks[id] = Task { [weak self] in
            let state: ResponseState
            do {
                state = .done(try await RequestSender.shared.send(request))
            } catch {
                state = .failed(error.localizedDescription)
            }
            guard !Task.isCancelled else { return }
            self?.responses[id] = state
            self?.sendTasks[id] = nil
        }
    }

    func cancel(_ id: UUID) {
        sendTasks[id]?.cancel()
        sendTasks[id] = nil
        responses[id] = .failed("Cancelled.")
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(tabs) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

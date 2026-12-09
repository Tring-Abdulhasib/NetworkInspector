import Foundation

/// Sends a captured request on to the real server and streams the response back as it arrives.
///
/// Streaming matters: long-polling, server-sent events and chat responses never "finish". If the proxy
/// waited for the whole body, each of those would hold a connection until it timed out. Browsers allow only
/// a few connections per proxy, so pages would stop loading.
///
/// The session ignores the system proxy. When "Capture this Mac" points the system proxy at us, a normal
/// session would send our own upstream calls straight back into the proxy.
final class Upstream: NSObject, URLSessionDataDelegate, @unchecked Sendable {

    struct Callbacks: Sendable {
        var onResponse: @Sendable (_ statusCode: Int, _ headers: [HeaderField]) -> Void
        var onData: @Sendable (Data) -> Void
        var onComplete: @Sendable (Error?) -> Void
    }

    /// Headers that describe the client↔proxy hop, not the request itself.
    static let hopByHopRequestHeaders: Set<String> = [
        "proxy-connection", "proxy-authorization", "connection", "keep-alive", "transfer-encoding",
        "te", "trailer", "upgrade", "host", "content-length",
        // URLSession negotiates compression itself and always hands back decompressed bodies.
        "accept-encoding"
    ]

    private let lock = NSLock()
    private var callbacks: [Int: Callbacks] = [:]

    /// Must be an empty dictionary. Setting `kCFNetworkProxiesHTTPEnable: false` does NOT bypass the system
    /// proxy: URLSession still sends requests to it, so with "Capture this Mac" on every upstream call looped
    /// back into this proxy until browsing stalled. Only an empty dictionary means "no proxy".
    static let directConnection: [AnyHashable: Any] = [:]

    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = Self.directConnection
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        // An idle timeout (no bytes for this long), not a total limit, so long streams stay open.
        configuration.timeoutIntervalForRequest = 120
        configuration.timeoutIntervalForResource = 24 * 60 * 60
        configuration.httpMaximumConnectionsPerHost = 32
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    /// Starts the request. Cancel the returned task when the client goes away.
    @discardableResult
    func send(method: String, url: URL, headers: [HeaderField], body: Data, callbacks: Callbacks) -> URLSessionDataTask {
        var request = URLRequest(url: url)
        request.httpMethod = method
        for header in headers where !Self.hopByHopRequestHeaders.contains(header.name.lowercased()) {
            request.addValue(header.value, forHTTPHeaderField: header.name)
        }
        if !body.isEmpty { request.httpBody = body }

        let task = session.dataTask(with: request)
        lock.lock()
        self.callbacks[task.taskIdentifier] = callbacks
        lock.unlock()
        task.resume()
        return task
    }

    private func callbacks(for task: URLSessionTask) -> Callbacks? {
        lock.lock(); defer { lock.unlock() }
        return callbacks[task.taskIdentifier]
    }

    // MARK: - URLSessionDataDelegate (called in order on the session's serial queue)

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        if let http = response as? HTTPURLResponse {
            let headers = http.allHeaderFields.compactMap { key, value -> HeaderField? in
                guard let name = key as? String else { return nil }
                return HeaderField(name: name, value: "\(value)")
            }
            callbacks(for: dataTask)?.onResponse(http.statusCode, headers)
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        callbacks(for: dataTask)?.onData(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let handlers = callbacks.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
        handlers?.onComplete(error)
    }

    /// Redirects go back to the client untouched, so it sees exactly what the server sent.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

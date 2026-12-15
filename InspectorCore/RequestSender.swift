import Foundation

/// The answer to a Composer request.
public struct ComposedResponse: Equatable, Sendable {
    public var statusCode: Int
    public var headers: [HeaderField]
    public var body: Data
    public var duration: TimeInterval
    /// The URL that answered, after redirects.
    public var finalURL: URL?

    public var contentType: String? {
        headers.first { $0.name.caseInsensitiveCompare("Content-Type") == .orderedSame }?.value
    }
}

/// Sends Composer requests straight to the server, never through this app's own proxy.
public final class RequestSender: @unchecked Sendable {
    public enum SendError: Error, LocalizedError, Equatable {
        case invalidURL(String)
        case failed(String)

        public var errorDescription: String? {
            switch self {
            case .invalidURL(let url): "\"\(url)\" isn't a valid http or https URL."
            case .failed(let reason): reason
            }
        }
    }

    public static let shared = RequestSender()

    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        // The Mac may be pointed at this app's proxy; an empty dictionary is the only true bypass.
        configuration.connectionProxyDictionary = Upstream.directConnection
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 60
        return URLSession(configuration: configuration)
    }()

    public func send(_ request: ComposedRequest) async throws -> ComposedResponse {
        let trimmed = request.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host != nil else { throw SendError.invalidURL(trimmed) }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method.uppercased()
        for header in request.activeHeaders { urlRequest.addValue(header.value, forHTTPHeaderField: header.name) }
        if !request.body.isEmpty {
            urlRequest.httpBody = Data(request.body.utf8)
            if request.header("Content-Type") == nil {
                urlRequest.setValue(Self.guessContentType(request.body), forHTTPHeaderField: "Content-Type")
            }
        }

        let start = Date()
        do {
            let (data, response) = try await session.data(for: urlRequest, delegate: request.followRedirects ? nil : NoRedirects())
            guard let http = response as? HTTPURLResponse else { throw SendError.failed("The server didn't answer with HTTP.") }
            let headers = http.allHeaderFields.compactMap { key, value -> HeaderField? in
                guard let name = key as? String else { return nil }
                return HeaderField(name: name, value: "\(value)")
            }.sorted { $0.name.lowercased() < $1.name.lowercased() }
            return ComposedResponse(statusCode: http.statusCode, headers: headers, body: data,
                                    duration: Date().timeIntervalSince(start), finalURL: http.url)
        } catch let error as SendError {
            throw error
        } catch {
            throw SendError.failed(error.localizedDescription)
        }
    }

    /// JSON when the body parses as JSON, a form when it looks like `a=1&b=2`, text otherwise.
    static func guessContentType(_ body: String) -> String {
        let data = Data(body.utf8)
        if (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) != nil,
           let first = body.trimmingCharacters(in: .whitespacesAndNewlines).first, "{[".contains(first) {
            return "application/json"
        }
        if FormEncoding.looksLikeForm(body) { return "application/x-www-form-urlencoded" }
        return "text/plain; charset=utf-8"
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? { nil }
    }
}

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct HTTPResult: Sendable {
    public var status: Int
    public var data: Data
    public var etag: String?
    public var lastModified: String?

    public init(status: Int, data: Data = Data(), etag: String? = nil, lastModified: String? = nil) {
        self.status = status
        self.data = data
        self.etag = etag
        self.lastModified = lastModified
    }
}

public protocol HTTPClient: Sendable {
    func get(_ url: URL, etag: String?, lastModified: String?) async throws -> HTTPResult
}

public struct URLSessionClient: HTTPClient {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func get(_ url: URL, etag: String?, lastModified: String?) async throws -> HTTPResult {
        // Validators are managed by FeedService, so the URL cache must not answer for the server.
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.setValue("Prism/1.0", forHTTPHeaderField: "User-Agent")
        if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        if let lastModified { request.setValue(lastModified, forHTTPHeaderField: "If-Modified-Since") }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return HTTPResult(status: http.statusCode, data: data,
                          etag: http.value(forHTTPHeaderField: "ETag"),
                          lastModified: http.value(forHTTPHeaderField: "Last-Modified"))
    }
}

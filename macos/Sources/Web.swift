import Foundation

enum Web {
    struct Failure: Error {
        let status: Int
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 15
        configuration.httpAdditionalHeaders = ["User-Agent": "Isola/3.3.1 (https://github.com/lucatropea/isola)"]
        return URLSession(configuration: configuration)
    }()

    static func url(_ base: String, _ query: [(String, String)]) -> URL? {
        var components = URLComponents(string: base)
        components?.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
        // Un "+" lasciato così verrebbe letto come spazio.
        let encoded = components?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components?.percentEncodedQuery = encoded
        return components?.url
    }

    /// nil se non c'è nulla (404). Se il servizio chiede di rallentare, ritenta una volta.
    static func get(_ url: URL) async throws -> Data? {
        for attempt in 0..<2 {
            let (data, response) = try await session.data(from: url)
            let http = response as? HTTPURLResponse
            let status = http?.statusCode ?? 0
            if status == 200 { return data }
            if status == 404 { return nil }
            guard status == 429, attempt == 0 else { throw Failure(status: status) }
            let wait = Double(http?.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 2
            try await Task.sleep(nanoseconds: UInt64(min(max(wait, 1), 10) * 1_000_000_000))
        }
        throw Failure(status: 429)
    }
}

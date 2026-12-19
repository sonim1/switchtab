import Foundation

public struct SupportFeedback: Encodable, Sendable {
    let service = "SwitchTab"
    let version: String
    let build: String
    let os: String
    #if arch(arm64)
    let architecture = "Apple Silicon"
    #else
    let architecture = "Intel"
    #endif
    public let email: String
    let message: String

    init(version: String, build: String, email: String, message: String) {
        self.version = version
        self.build = build
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let patch = system.patchVersion == 0 ? "" : ".\(system.patchVersion)"
        os = "macOS \(system.majorVersion).\(system.minorVersion)\(patch)"
        self.email = email.trimmingCharacters(in: CharacterSet(charactersIn: " "))
        self.message = message
    }

    private static let emailPattern = #"\A(?!\.)(?![^@]*\.\.)(?=[^@]{1,64}@)[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+(?<!\.)@(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\z"#

    var validationError: String? {
        guard email.utf8.count <= 254, email.range(of: Self.emailPattern, options: .regularExpression) != nil else {
            return "Enter a valid email address for replies."
        }
        guard message.utf8.count <= 8192 else { return "Please shorten your message to 8 KB or less." }
        guard !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "Enter a message." }
        if message.range(of: #"[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]"#, options: .regularExpression) != nil {
            return "Remove unsupported control characters from your message."
        }
        return nil
    }

    var isValid: Bool { validationError == nil }

    func request() throws -> URLRequest {
        if let validationError { throw SubmissionError(reason: validationError) }
        var request = URLRequest(url: URL(string: "https://switchtab.royjen.com/api/feedback")!, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(self)
        return request
    }

    public func send() async throws {
        let request = try request()
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 30
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let (_, response) = try await session.data(for: request, delegate: RefuseRedirects())
        try Self.checkStatus((response as? HTTPURLResponse)?.statusCode)
    }

    static func checkStatus(_ status: Int?) throws {
        switch status {
        case 204: return
        case 429: throw SubmissionError(reason: "Too many messages. Try again in a minute.")
        default: throw SubmissionError(reason: "Couldn’t confirm delivery. Try again later or email admin@royjen.com.")
        }
    }

    private struct SubmissionError: LocalizedError {
        let reason: String
        var errorDescription: String? { reason }
    }

    private final class RefuseRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? {
            nil
        }
    }
}

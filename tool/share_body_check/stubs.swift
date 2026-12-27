// tool/share_body_check.sh — the stand-in APIClient for a plain swiftc build.

import Foundation

// The Share extension's APIClient talks to Firebase Auth; this check stands
// in for it on the Mac: it records each body and refuses, so nothing reaches
// the network and the caller's catch runs.
enum HTTPMethod: String { case get = "GET", post = "POST" }

struct ApiError: Error, LocalizedError {
    let message: String
    let status: Int?
    let endpoint: String
    let responseBody: [String: Any]?
    let errorCode: String?
    let requestId: String?
    var errorDescription: String? { message }
}

enum APIClient {
    nonisolated(unsafe) static var sent: [(path: String, body: [String: Any])] = []
    static func call(_ path: String, method: HTTPMethod = .get, body: [String: Any]? = nil) async throws -> [String: Any] {
        sent.append((path, body ?? [:]))
        throw ApiError(message: "refused by the check", status: 400, endpoint: path, responseBody: nil, errorCode: nil, requestId: nil)
    }

    /// The token the capture write is signed with (F-212); nil is signed out.
    nonisolated(unsafe) static var token: String?
    static func currentToken() async -> String? { token }

    /// Each commit body, and what the rules answer: true lands, false is a
    /// 403 (the caller then takes fn_ingest_url).
    nonisolated(unsafe) static var commits: [[String: Any]] = []
    nonisolated(unsafe) static var commitLands = true
    static func commit(_ body: [String: Any], token: String) async throws -> Bool {
        commits.append(body)
        if answerLost {
            throw ApiError(message: "the answer was lost", status: nil, endpoint: "commit", responseBody: nil, errorCode: nil, requestId: nil)
        }
        return commitLands
    }

    /// The write went and nothing came back; and whether the capture is there
    /// to be read, which is asked only of one the rules refused (F-271).
    nonisolated(unsafe) static var answerLost = false
    nonisolated(unsafe) static var landed = false
    nonisolated(unsafe) static var asked: [String] = []
    static func captureExists(_ id: String, token: String) async throws -> Bool {
        asked.append(id)
        return landed
    }
}

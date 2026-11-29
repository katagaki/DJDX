import CryptoKit
import DeviceCheck
import Foundation

enum LampError: Error {
    case unavailable
    case noScores
    case rateLimited
    case attestationRequired
    case server(String?)
}

actor LampClient {

    static let shared = LampClient()

    private let defaults = UserDefaults.standard
    private let enrolledContributorKey = "Lamp.EnrolledContributorID"
    private let attestKeyIDKey = "Lamp.AttestKeyID"
    private let attestedContributorKey = "Lamp.AttestedContributorID"
    private let lastHeartbeatKey = "Lamp.LastHeartbeat"
    private let reenrolErrors: Set<String> = ["invalid_signature", "unknown_attest_key", "invalid_assertion"]

    nonisolated static var serverURL: URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "LampServerURL") as? String,
              !value.isEmpty else { return nil }
        return URL(string: value)
    }

    nonisolated static var isAvailable: Bool { serverURL != nil }

    // MARK: Public

    func enroll(_ identity: LampIdentity) async throws {
        let challenge = try await challenge()
        let publicKey = LampIdentity.base64URL(identity.privateKey.publicKey.x963Representation)
        var payload: [String: Any] = ["publicKey": publicKey, "deletionCodeHash": identity.deletionCodeHash]
        var attestedKeyID: String?
        let service = DCAppAttestService.shared
        if service.isSupported, let keyID = try? await service.generateKey() {
            let clientData = Data(["LAMP1-ATTEST", challenge, publicKey].joined(separator: "\n").utf8)
            if let object = try? await service.attestKey(keyID, clientDataHash: Data(SHA256.hash(data: clientData))) {
                payload["attestation"] = ["keyId": keyID, "object": object.base64EncodedString()]
                attestedKeyID = keyID
            }
        }
        let body = try JSONSerialization.data(withJSONObject: payload)
        let message = Self.canonical("POST", "/v1/contributors", challenge, body)
        let (status, data) = try await send("POST", "/v1/contributors", body: body, headers: [
            "X-Lamp-Challenge": challenge,
            "X-Lamp-Signature": try signature(message, identity)
        ])
        guard status == 200 || status == 201 else { throw Self.error(status, data) }
        defaults.set(identity.contributorID, forKey: enrolledContributorKey)
        if let attestedKeyID {
            defaults.set(attestedKeyID, forKey: attestKeyIDKey)
            defaults.set(identity.contributorID, forKey: attestedContributorKey)
        }
    }

    func upload(_ batches: [LampScoreBatch], as identity: LampIdentity) async throws -> Int {
        var accepted = 0
        for batch in batches {
            for start in stride(from: 0, to: batch.records.count, by: 5000) {
                let chunk = Array(batch.records[start..<min(start + 5000, batch.records.count)])
                let upload = LampScoreUpload(game: "iidx", source: batch.source, records: chunk)
                let data = try await authorized("POST", "/v1/scores", body: JSONEncoder().encode(upload), as: identity)
                LampUploadState.recordUploaded(source: batch.source, records: chunk, contributorID: identity.contributorID)
                let response = try? JSONDecoder().decode(LampUploadResponse.self, from: data)
                accepted += response?.accepted ?? 0
            }
        }
        defaults.set(Date.now.timeIntervalSince1970, forKey: lastHeartbeatKey)
        return accepted
    }

    func report(source: String, title: String, playType: String, difficulty: String,
                reason: LampReportReason, note: String?, snapshotAt: Int?,
                as identity: LampIdentity) async throws -> LampReportResult {
        let trimmedNote = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let boundedNote = trimmedNote.flatMap { $0.isEmpty ? nil : String($0.prefix(280)) }
        let payload = LampReportRequest(
            game: "iidx",
            source: source,
            title: title,
            playType: playType,
            difficulty: difficulty,
            reason: reason,
            note: boundedNote,
            snapshotAt: snapshotAt
        )
        let data = try await authorized("POST", "/v1/reports", body: JSONEncoder().encode(payload), as: identity)
        guard let result = try? JSONDecoder().decode(LampReportResult.self, from: data) else {
            throw LampError.server(nil)
        }
        return result
    }

    func heartbeatIfNeeded(as identity: LampIdentity) async {
        let last = defaults.double(forKey: lastHeartbeatKey)
        guard Self.isAvailable, Date.now.timeIntervalSince1970 - last > 86400 else { return }
        if (try? await authorized("POST", "/v1/heartbeat", body: Data(), as: identity)) != nil {
            defaults.set(Date.now.timeIntervalSince1970, forKey: lastHeartbeatKey)
        }
    }

    func deleteSharedData(of identity: LampIdentity) async throws {
        _ = try await authorized("DELETE", "/v1/contributors/me", body: Data(), as: identity)
        defaults.removeObject(forKey: enrolledContributorKey)
        LampUploadState.clear()
    }

    // MARK: Requests

    private func authorized(_ method: String, _ path: String, body: Data, as identity: LampIdentity,
                            isRetry: Bool = false) async throws -> Data {
        if defaults.string(forKey: enrolledContributorKey) != identity.contributorID {
            try await enroll(identity)
        }
        let challenge = try await challenge()
        let message = Self.canonical(method, path, challenge, body)
        var headers = [
            "X-Lamp-Contributor": identity.contributorID,
            "X-Lamp-Challenge": challenge,
            "X-Lamp-Signature": try signature(message, identity)
        ]
        if defaults.string(forKey: attestedContributorKey) == identity.contributorID,
           let keyID = defaults.string(forKey: attestKeyIDKey),
           let assertion = try? await DCAppAttestService.shared.generateAssertion(
            keyID, clientDataHash: Data(SHA256.hash(data: Data(message.utf8)))) {
            headers["X-Lamp-Attest-Key"] = keyID
            headers["X-Lamp-Assertion"] = assertion.base64EncodedString()
        }
        let (status, data) = try await send(method, path, body: body, headers: headers)
        if status == 200 || status == 201 { return data }
        if status == 401, !isRetry, reenrolErrors.contains(Self.errorCode(data) ?? "") {
            defaults.removeObject(forKey: enrolledContributorKey)
            return try await authorized(method, path, body: body, as: identity, isRetry: true)
        }
        throw Self.error(status, data)
    }

    private func challenge() async throws -> String {
        let (status, data) = try await send("POST", "/v1/challenge", body: Data(), headers: [:])
        guard status == 200, let response = try? JSONDecoder().decode(LampChallengeResponse.self, from: data) else {
            throw Self.error(status, data)
        }
        return response.challenge
    }

    private func send(_ method: String, _ path: String, body: Data,
                      headers: [String: String]) async throws -> (Int, Data) {
        guard let serverURL = Self.serverURL else { throw LampError.unavailable }
        var request = URLRequest(url: serverURL.appending(path: path))
        request.httpMethod = method
        request.httpBody = body.isEmpty ? nil : body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (field, value) in headers { request.setValue(value, forHTTPHeaderField: field) }
        let (data, response) = try await URLSession.shared.data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    }

    private func signature(_ message: String, _ identity: LampIdentity) throws -> String {
        LampIdentity.base64URL(try identity.privateKey.signature(for: Data(message.utf8)).rawRepresentation)
    }

    private static func canonical(_ method: String, _ path: String, _ challenge: String, _ body: Data) -> String {
        ["LAMP1", method, path, challenge, LampIdentity.base64URL(SHA256.hash(data: body))].joined(separator: "\n")
    }

    private static func errorCode(_ data: Data) -> String? {
        (try? JSONDecoder().decode(LampErrorResponse.self, from: data))?.error
    }

    private static func error(_ status: Int, _ data: Data) -> LampError {
        switch status {
        case 429: .rateLimited
        case 403 where errorCode(data) == "attestation_required": .attestationRequired
        default: .server(errorCode(data))
        }
    }
}

struct LampScoreBatch: Sendable {
    let source: String
    let records: [LampScoreRecord]
}

struct LampScoreRecord: Codable, Equatable, Sendable {
    let title: String
    let playType: String
    let difficulty: String
    let clearType: String
    let exScore: Int
    let pgreat: Int?
    let great: Int?
    let missCount: Int?

    var chartKey: String {
        "\(title)\u{0}\(playType)\u{0}\(difficulty)"
    }
}

enum LampReportReason: String, CaseIterable, Identifiable, Encodable, Sendable {
    case impossibleScore = "impossible_score"
    case anomalousRate = "anomalous_rate"
    case duplicateChart = "duplicate_chart"
    case wrongMetadata = "wrong_metadata"
    case other = "other"

    var id: String { rawValue }
}

struct LampReportResult: Decodable, Sendable {
    let received: Bool
    let duplicate: Bool
}

private struct LampReportRequest: Encodable {
    let game: String
    let source: String
    let title: String
    let playType: String
    let difficulty: String
    let reason: LampReportReason
    let note: String?
    let snapshotAt: Int?
}

private struct LampScoreUpload: Encodable {
    let game: String
    let source: String
    let records: [LampScoreRecord]
}

private struct LampChallengeResponse: Decodable {
    let challenge: String
}

private struct LampUploadResponse: Decodable {
    let accepted: Int
}

private struct LampErrorResponse: Decodable {
    let error: String
}

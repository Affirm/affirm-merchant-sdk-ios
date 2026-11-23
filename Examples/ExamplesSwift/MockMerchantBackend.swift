//
//  MockMerchantBackend.swift
//  ExamplesSwift
//
//  Copyright © 2026 Affirm, Inc. All rights reserved.
//

import Foundation

/// Answers the way a merchant server would, without a network. A real server keeps the customer's refresh
/// token and the private key, exchanges the refresh token for an access token (POST /api/pba/v1/oauth/token),
/// then the access token and the code challenge for a session code (POST /api/pba/v1/oauth/session).
/// Affirm rejects this mock's session codes, so a checkout started with one continues as a normal sign-in.
final class MockMerchantBackend {

    enum Mode {
        /// The server has a refresh token for the customer and returns a session code.
        case linked
        /// The customer has not opted in, so there is no refresh token.
        case notLinked
        /// Affirm rejected the stored refresh token with a 401.
        case tokenRejected
    }

    private static let latency: TimeInterval = 0.5

    var mode = Mode.linked
    private var requestCount = 0

    /// Calls back on the main queue. The session code is nil when the customer can't be accelerated.
    func requestSessionCode(accountLinkingId: String, codeChallenge: String, completion: @escaping (_ sessionCode: String?, _ detail: String) -> Void) {
        let mode = self.mode
        requestCount += 1
        let request = requestCount
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.latency) { [weak self] in
            guard let self, request == self.requestCount else { return }
            switch mode {
            case .linked:
                completion("mock_session_" + codeChallenge.prefix(8),
                           "refresh token found for \(accountLinkingId), session code issued (mock, Affirm will reject it)")
            case .notLinked:
                completion(nil, "no refresh token for \(accountLinkingId), the customer has not opted in")
            case .tokenRejected:
                completion(nil, "token exchange returned 401 for \(accountLinkingId), delete the stored token and check out normally")
            }
        }
    }

    /// Drops the pending request; its completion is not called.
    func cancel() {
        requestCount += 1
    }
}

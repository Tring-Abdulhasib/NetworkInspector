import CryptoKit
import Foundation
import InspectorCore
import Observation

/// The JWT screen's state: the token being read, and the secret or public key that checks its signature.
/// Nothing here is saved: tokens and secrets are credentials.
@MainActor
@Observable
final class JWTDecoderModel {
    var token = "" {
        didSet { if token != oldValue { decode() } }
    }
    var secret = "" {
        didSet { if secret != oldValue { verify() } }
    }
    var secretIsBase64 = false {
        didSet { if secretIsBase64 != oldValue { verify() } }
    }
    var publicKey = "" {
        didSet { if publicKey != oldValue { verify() } }
    }
    /// Where the token was found, when it was opened from a call: "Sent header Authorization · GET api.example.com".
    var source: String?

    /// Nil while the field is empty.
    private(set) var decoded: Result<JWT, JWT.DecodeError>?
    private(set) var verification: JWT.Verification = .needsKey

    var jwt: JWT? {
        if case .success(let jwt) = decoded { return jwt }
        return nil
    }

    func open(_ token: String, source: String?) {
        self.token = token
        self.source = source
    }

    func clear() {
        token = ""
        source = nil
    }

    /// A token signed here with a known secret, so the screen can be tried without one at hand.
    func loadSample() {
        let now = Int(Date().timeIntervalSince1970)
        let header = #"{"alg":"HS256","typ":"JWT"}"#
        let payload = #"{"sub":"1234567890","name":"Ada Lovelace","email":"ada@example.com","roles":["admin","editor"],"iat":\#(now),"exp":\#(now + 3600)}"#
        let secret = "pigeon-sample-secret"
        let input = Base64URL.encode(Data(header.utf8)) + "." + Base64URL.encode(Data(payload.utf8))
        let signature = HMAC<SHA256>.authenticationCode(for: Data(input.utf8), using: SymmetricKey(data: Data(secret.utf8)))
        secretIsBase64 = false
        self.secret = secret
        open(input + "." + Base64URL.encode(Data(signature)), source: "Sample token, signed with the secret “\(secret)”")
    }

    private func decode() {
        if JWT.normalize(token).isEmpty {
            decoded = nil
        } else {
            do throws(JWT.DecodeError) {
                decoded = .success(try JWT.decode(token))
            } catch {
                decoded = .failure(error)
            }
        }
        verify()
    }

    private func verify() {
        guard let jwt else {
            verification = .needsKey
            return
        }
        guard jwt.keyKind == .secret else {
            verification = jwt.verify(publicKey: publicKey)
            return
        }
        if secretIsBase64 {
            let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let data = Data(base64Encoded: trimmed) ?? Base64URL.decode(trimmed) else {
                verification = trimmed.isEmpty ? .needsKey : .keyError("The secret is not valid base64.")
                return
            }
            verification = jwt.verify(secret: data)
        } else {
            verification = jwt.verify(secret: Data(secret.utf8))
        }
    }
}

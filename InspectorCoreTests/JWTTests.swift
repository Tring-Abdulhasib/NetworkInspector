import CryptoKit
import Foundation
import XCTest
@testable import InspectorCore

final class JWTTests: XCTestCase {
    private func sign(header: String, payload: String, secret: String) -> String {
        let input = Base64URL.encode(Data(header.utf8)) + "." + Base64URL.encode(Data(payload.utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: Data(input.utf8), using: SymmetricKey(data: Data(secret.utf8)))
        return input + "." + Base64URL.encode(Data(mac))
    }

    func testDecodesHeaderAndClaimsInTokenOrder() throws {
        let token = sign(header: #"{"alg":"HS256","typ":"JWT","kid":"k1"}"#,
                         payload: #"{"sub":"42","name":"Ada","iat":1516239022}"#, secret: "s")
        let jwt = try JWT.decode("Bearer " + token + "\n")
        XCTAssertEqual(jwt.token, token)
        XCTAssertEqual(jwt.algorithm, "HS256")
        XCTAssertEqual(jwt.type, "JWT")
        XCTAssertEqual(jwt.keyID, "k1")
        XCTAssertEqual(jwt.headerFields.map(\.name), ["alg", "typ", "kid"])
        XCTAssertEqual(jwt.claims.map(\.name), ["sub", "name", "iat"])
        XCTAssertEqual(jwt.claim("iat")?.date, Date(timeIntervalSince1970: 1516239022))
        XCTAssertEqual(jwt.claim("sub")?.meaning, "Subject: whom the token is about")
        XCTAssertTrue(jwt.headerJSON.hasPrefix("{\n  \"alg\": \"HS256\""))
    }

    func testRejectsMalformedTokens() {
        XCTAssertThrowsError(try JWT.decode("  ")) { XCTAssertEqual($0 as? JWT.DecodeError, .empty) }
        XCTAssertThrowsError(try JWT.decode("abc.def")) { XCTAssertEqual($0 as? JWT.DecodeError, .wrongPartCount(2)) }
        XCTAssertThrowsError(try JWT.decode("a.b.c.d.e")) { XCTAssertEqual($0 as? JWT.DecodeError, .encrypted) }
        XCTAssertThrowsError(try JWT.decode("e30.!!.x")) { XCTAssertEqual($0 as? JWT.DecodeError, .badBase64(.payload)) }
        XCTAssertThrowsError(try JWT.decode("bm90IGpzb24.e30.")) { XCTAssertEqual($0 as? JWT.DecodeError, .badJSON(.header)) }
    }

    func testValidityFromExpAndNbf() throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let expired = try JWT.decode(sign(header: #"{"alg":"HS256"}"#, payload: #"{"exp":1999999999}"#, secret: "s"))
        XCTAssertEqual(expired.validity(at: now), .expired(Date(timeIntervalSince1970: 1_999_999_999)))
        let early = try JWT.decode(sign(header: #"{"alg":"HS256"}"#, payload: #"{"nbf":2000000100}"#, secret: "s"))
        XCTAssertEqual(early.validity(at: now), .notYetValid(Date(timeIntervalSince1970: 2_000_000_100)))
        let valid = try JWT.decode(sign(header: #"{"alg":"HS256"}"#, payload: #"{"exp":2000000100}"#, secret: "s"))
        XCTAssertEqual(valid.validity(at: now), .valid(until: Date(timeIntervalSince1970: 2_000_000_100)))
        let milliseconds = try JWT.decode(sign(header: #"{"alg":"HS256"}"#, payload: #"{"exp":2000000100000}"#, secret: "s"))
        XCTAssertEqual(milliseconds.claim("exp")?.date, Date(timeIntervalSince1970: 2_000_000_100))
        let open = try JWT.decode(sign(header: #"{"alg":"HS256"}"#, payload: #"{"sub":"x"}"#, secret: "s"))
        XCTAssertEqual(open.validity(at: now), .noLimit)
    }

    func testVerifiesHMACSecret() throws {
        let jwt = try JWT.decode(sign(header: #"{"alg":"HS256","typ":"JWT"}"#, payload: #"{"sub":"1"}"#, secret: "top secret"))
        XCTAssertEqual(jwt.verify(secret: Data("top secret".utf8)), .verified)
        XCTAssertEqual(jwt.verify(secret: Data("wrong".utf8)), .invalid)
        XCTAssertEqual(jwt.verify(secret: Data()), .needsKey)
    }

    func testVerifiesECDSAWithPEMAndJWK() throws {
        let key = P256.Signing.PrivateKey()
        let input = Base64URL.encode(Data(#"{"alg":"ES256","kid":"a"}"#.utf8)) + "." + Base64URL.encode(Data(#"{"sub":"1"}"#.utf8))
        let signature = try key.signature(for: Data(input.utf8))
        let jwt = try JWT.decode(input + "." + Base64URL.encode(signature.rawRepresentation))

        XCTAssertEqual(jwt.verify(publicKey: key.publicKey.pemRepresentation), .verified)
        XCTAssertEqual(jwt.verify(publicKey: P256.Signing.PrivateKey().publicKey.pemRepresentation), .invalid)

        let point = key.publicKey.x963Representation
        let x = Base64URL.encode(point[1...32]), y = Base64URL.encode(point[33...])
        let jwks = #"{"keys":[{"kty":"EC","crv":"P-256","kid":"b","x":"\#(x)","y":"\#(x)"},{"kty":"EC","crv":"P-256","kid":"a","x":"\#(x)","y":"\#(y)"}]}"#
        XCTAssertEqual(jwt.verify(publicKey: jwks), .verified)
        XCTAssertEqual(jwt.verify(publicKey: ""), .needsKey)
        if case .keyError = jwt.verify(publicKey: key.pemRepresentation) {} else { XCTFail("A private key should be refused") }
    }

    func testVerifiesRSAWithSPKIPEM() throws {
        let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048]
        let privateKey = try XCTUnwrap(SecKeyCreateRandomKey(attributes as CFDictionary, nil))
        let publicKey = try XCTUnwrap(SecKeyCopyPublicKey(privateKey))
        let pkcs1 = try XCTUnwrap(SecKeyCopyExternalRepresentation(publicKey, nil) as Data?)
        // Wrap PKCS#1 in a SubjectPublicKeyInfo, as `openssl rsa -pubout` writes it.
        let algorithm = KeyDER.sequence([Data([0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01]), Data([0x05, 0x00])])
        let bits = Data([0x03]) + KeyDER.length(pkcs1.count + 1) + Data([0x00]) + pkcs1
        let spki = KeyDER.sequence([algorithm, bits])
        let pem = "-----BEGIN PUBLIC KEY-----\n" + spki.base64EncodedString(options: .lineLength64Characters) + "\n-----END PUBLIC KEY-----"

        for (alg, secAlgorithm) in [("RS256", SecKeyAlgorithm.rsaSignatureMessagePKCS1v15SHA256),
                                    ("PS256", SecKeyAlgorithm.rsaSignatureMessagePSSSHA256)] {
            let input = Base64URL.encode(Data(#"{"alg":"\#(alg)"}"#.utf8)) + "." + Base64URL.encode(Data(#"{"sub":"1"}"#.utf8))
            let signature = try XCTUnwrap(SecKeyCreateSignature(privateKey, secAlgorithm, Data(input.utf8) as CFData, nil) as Data?)
            let jwt = try JWT.decode(input + "." + Base64URL.encode(signature))
            XCTAssertEqual(jwt.verify(publicKey: pem), .verified, alg)
            let forged = Base64URL.encode(Data(#"{"alg":"\#(alg)"}"#.utf8)) + "." + Base64URL.encode(Data(#"{"sub":"2"}"#.utf8))
            let tampered = try JWT.decode(forged + "." + Base64URL.encode(signature))
            XCTAssertNotEqual(tampered.verify(publicKey: pem), .verified, alg)
        }
    }

    func testUnsignedToken() throws {
        let jwt = try JWT.decode(Base64URL.encode(Data(#"{"alg":"none"}"#.utf8)) + "." + Base64URL.encode(Data(#"{"a":1}"#.utf8)) + ".")
        XCTAssertEqual(jwt.verify(publicKey: ""), .unsigned)
    }

    func testFindsTokensInText() throws {
        let token = sign(header: #"{"alg":"HS256","typ":"JWT"}"#, payload: #"{"sub":"1"}"#, secret: "s")
        XCTAssertEqual(JWTScanner.firstToken(in: "Bearer \(token)"), token)
        XCTAssertEqual(JWTScanner.firstToken(in: "Token \(token)."), token)
        XCTAssertNil(JWTScanner.firstToken(in: "eyJnotatoken.eyJxxxx.yyy"))
        XCTAssertNil(JWTScanner.firstToken(in: "no tokens here"))

        let body = #"{"access_token":"\#(token)","again":"\#(token)"}"#
        let matches = JWTScanner.matches(in: body)
        XCTAssertEqual(matches.count, 2)
        XCTAssertEqual((body as NSString).substring(with: matches[0].range), token)

    }
}

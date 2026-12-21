import Foundation
import NIOHTTP1
import XCTest
@testable import InspectorCore

final class TrafficDetailLayoutTests: XCTestCase {
    func testFullWidthCardsSeparateIndependentColumns() {
        let layout = TrafficDetailLayout(name: "Inspection", cards: [
            .init(.response), .init(.request, placement: .left), .init(.headers, placement: .right),
            .init(.query, placement: .left), .init(.timing), .init(.summary, placement: .right)
        ])

        let sections = layout.sections()
        XCTAssertEqual(sections.map { $0.cards.map(\.part) }, [[.response], [.request, .headers, .query], [.timing], [.summary]])
        XCTAssertEqual(sections.map(\.isFullWidth), [true, false, true, false])
        XCTAssertEqual(sections[1].cards.filter { $0.placement == .left }.map(\.part), [.request, .query])
        XCTAssertEqual(sections[1].cards.filter { $0.placement == .right }.map(\.part), [.headers])
    }

    func testDroppingAResizedCardKeepsItsHeightAndMovesItBetweenWidths() {
        var layout = TrafficDetailLayout(name: "Inspection", cards: [
            .init(.response, height: 280), .init(.headers, placement: .right), .init(.timing)
        ])

        XCTAssertTrue(layout.place(.response, at: .left, before: .timing))
        XCTAssertEqual(layout.cards.map(\.part), [.headers, .response, .timing])
        XCTAssertEqual(layout.cards[1].placement, .left)
        XCTAssertEqual(layout.cards[1].height, 280)

        XCTAssertTrue(layout.place(.response, at: .full, before: .response))
        XCTAssertEqual(layout.cards[1].placement, .full)
        XCTAssertFalse(layout.place(.response, at: .right, before: .query))
        XCTAssertEqual(layout.cards[1].placement, .full)
    }

    func testRemovingResponseAndFilteringUnavailablePanelsOnlyAffectsTheVisibleSections() {
        var layout = TrafficDetailLayout(name: "Inspection", cards: [
            .init(.response), .init(.query), .init(.headers, placement: .right)
        ])

        layout.remove(.response)
        XCTAssertFalse(layout.includes(.response))
        XCTAssertEqual(layout.sections(showing: [.headers, .timing]).map(\.id), [.headers])
        XCTAssertTrue(layout.includes(.query))
        XCTAssertTrue(layout.place(.response, at: .full, before: .query))
        XCTAssertTrue(layout.includes(.response))
        XCTAssertEqual(layout.cards.map(\.part), [.response, .query, .headers])
    }

    func testLayoutRoundTripKeepsIdentityAndClampsPaneHeight() throws {
        var layout = TrafficDetailLayout(name: "Inspection", cards: [.init(.response), .init(.headers, placement: .right)])
        layout.resize(.response, height: 1)
        layout.resize(.headers, height: 2000)

        let restored = try JSONDecoder().decode(TrafficDetailLayout.self, from: JSONEncoder().encode(layout))
        XCTAssertEqual(restored, layout)
        XCTAssertEqual(restored.cards.map(\.height), [120, 960])

        layout.resize(.headers, height: nil)
        XCTAssertNil(layout.cards[1].height)
    }

    private let pane = TrafficDetailLayout.Pane(minX: 0, width: 600, spacing: 12)
    private let frames: [TrafficDetailLayout.Part: CGRect] = [
        .response: CGRect(x: 0, y: 0, width: 600, height: 100),
        .headers: CGRect(x: 0, y: 112, width: 294, height: 188),
        .query: CGRect(x: 306, y: 112, width: 294, height: 68),
        .timing: CGRect(x: 0, y: 312, width: 600, height: 78)
    ]

    private func unevenColumns() -> TrafficDetailLayout {
        TrafficDetailLayout(name: "Inspection", cards: [
            .init(.response), .init(.headers, placement: .left), .init(.query, placement: .right), .init(.timing)
        ])
    }

    func testWidthFollowsTheColumnUnderTheCardAndOnlyTheGapMeansFullWidth() {
        let layout = unevenColumns()
        XCTAssertEqual(layout.placement(atCenter: 30, in: pane), .left)
        // Well inside the left column, though past its first quarter.
        XCTAssertEqual(layout.placement(atCenter: 230, in: pane), .left)
        XCTAssertEqual(layout.placement(atCenter: 300, in: pane), .full)
        XCTAssertEqual(layout.placement(atCenter: 370, in: pane), .right)
    }

    func testDroppingOverAColumnJoinsItWhereThePointerIs() throws {
        var layout = unevenColumns()
        let drop = try XCTUnwrap(layout.drop(.timing, centerX: 230, y: 250, frames: frames, pane: pane))
        XCTAssertEqual(drop.placement, .left)
        XCTAssertEqual(drop.parts, [.response, .headers, .timing, .query])
        XCTAssertEqual(drop.indicator, CGRect(x: 0, y: 304, width: 294, height: 4))

        layout.apply(drop)
        XCTAssertEqual(layout.sections().map { $0.cards.map(\.part) }, [[.response], [.headers, .timing, .query]])
    }

    func testFullWidthDropBetweenColumnsSplitsThemAndKeepsEachColumnsOrder() throws {
        var layout = unevenColumns()
        // Below the short right column, beside the top half of the tall left one.
        let drop = try XCTUnwrap(layout.drop(.response, centerX: 300, y: 190, frames: frames, pane: pane))
        XCTAssertEqual(drop.placement, .full)
        XCTAssertEqual(drop.parts, [.query, .response, .headers, .timing])
        XCTAssertEqual(drop.indicator.midY, 186)

        layout.apply(drop)
        XCTAssertEqual(layout.sections().map { $0.cards.map(\.part) }, [[.query], [.response], [.headers], [.timing]])
    }

    func testAnEmptyColumnShowsASlotAndAHalfCardBesideAFullOneJoinsTheColumnsAbove() throws {
        let layout = TrafficDetailLayout(name: "Inspection", cards: [
            .init(.response), .init(.headers, placement: .left), .init(.timing), .init(.summary)
        ])
        let empty = try XCTUnwrap(layout.drop(.timing, centerX: 450, y: 150, frames: frames, pane: pane))
        XCTAssertEqual(empty.parts, [.response, .timing, .headers, .summary])
        XCTAssertEqual(empty.indicator, CGRect(x: 306, y: 112, width: 294, height: 48))

        var framesWithSummary = frames
        framesWithSummary[.summary] = CGRect(x: 0, y: 402, width: 600, height: 60)
        let beside = try XCTUnwrap(layout.drop(.summary, centerX: 100, y: 320, frames: framesWithSummary, pane: pane))
        XCTAssertEqual(beside.placement, .left)
        XCTAssertEqual(beside.parts, [.response, .headers, .summary, .timing])
        XCTAssertEqual(beside.indicator.midY, 306)
    }

    func testDroppingInPlaceChangesNothingAndKeepsResizedHeights() throws {
        var layout = unevenColumns()
        layout.resize(.headers, height: 300)
        let drop = try XCTUnwrap(layout.drop(.headers, centerX: 147, y: 200, frames: frames, pane: pane))
        XCTAssertFalse(layout.changes(drop))

        let moved = try XCTUnwrap(layout.drop(.headers, centerX: 450, y: 170, frames: frames, pane: pane))
        layout.apply(moved)
        XCTAssertEqual(layout.cards.first { $0.part == .headers }?.placement, .right)
        XCTAssertEqual(layout.cards.first { $0.part == .headers }?.height, 300)
    }

    func testMergedRequestIsAPanelThatCanBeAddedAndSaved() throws {
        var layout = TrafficDetailLayout(name: "Inspection", cards: [.init(.response)])
        XCTAssertEqual(TrafficDetailLayout.Part.mergedRequest.title, "Merged request")
        XCTAssertTrue(layout.place(.mergedRequest, at: .right))
        let restored = try JSONDecoder().decode(TrafficDetailLayout.self, from: JSONEncoder().encode(layout))
        XCTAssertEqual(restored.cards.map(\.part), [.response, .mergedRequest])
        XCTAssertEqual(restored.cards.last?.placement, .right)
    }

    func testColumnSplitMovesTheLanesAndDecodesOlderLayoutsAsEqualColumns() throws {
        var layout = unevenColumns()
        layout.setColumnSplit(0.3)
        XCTAssertEqual(layout.lane(.left, in: pane).upperBound, 588 * 0.3, accuracy: 0.001)
        XCTAssertEqual(layout.placement(atCenter: 300, in: pane), .right)
        layout.setColumnSplit(5)
        XCTAssertEqual(layout.columnSplit, TrafficDetailLayout.columnSplitRange.upperBound)

        let restored = try JSONDecoder().decode(TrafficDetailLayout.self, from: JSONEncoder().encode(layout))
        XCTAssertEqual(restored.columnSplit, layout.columnSplit)
        let older = #"{"id":"\#(UUID().uuidString)","name":"Old","cards":[{"part":"response","placement":"full"}]}"#
        XCTAssertEqual(try JSONDecoder().decode(TrafficDetailLayout.self, from: Data(older.utf8)).columnSplit, 0.5)
    }
}

final class HeaderFieldTests: XCTestCase {
    func testBearerTokenExpiryReadsBase64URLAndFractionalSeconds() {
        let field = HeaderField(name: "AUTHORIZATION", value: "bEaReR  \(jwt(#"{"exp":1797602400.25,"note":"😿"}"#))")
        XCTAssertEqual(field.bearerTokenExpiry, Date(timeIntervalSince1970: 1_797_602_400.25))
    }

    func testBearerTokenExpirySkipsUnreadableOrMissingClaims() {
        let readable = jwt(#"{"exp":1797602400}"#)
        XCTAssertNil(HeaderField(name: "X-Token", value: "Bearer \(readable)").bearerTokenExpiry)

        for value in ["Basic \(readable)", "Bearer opaque", "Bearer a.b.c.d.e", "Bearer a.!.c",
                      "Bearer \(jwt(#"{}"#))", "Bearer \(jwt(#"{"exp":"1797602400"}"#))"] {
            XCTAssertNil(HeaderField(name: "Authorization", value: value).bearerTokenExpiry)
        }
    }

    private func jwt(_ claims: String) -> String {
        let payload = Data(claims.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "eyJhbGciOiJub25lIn0.\(payload)."
    }
}

final class GraphQLTests: XCTestCase {
    private let endpoint = URL(string: "https://api.example.com/graphql")!

    func testOperationNameFromBody() {
        let body = Data(#"{"operationName":"GetUser","query":"query GetUser { me { id } }"}"#.utf8)
        XCTAssertEqual(GraphQL.operationName(url: endpoint, body: body), "GetUser")
    }

    func testOperationNameFromDocumentWhenNameMissing() {
        let body = Data(#"{"query":"mutation   SaveShow($id: ID!) { save(id: $id) }"}"#.utf8)
        XCTAssertEqual(GraphQL.operationName(url: endpoint, body: body), "SaveShow")
    }

    func testBatchedOperations() {
        let body = Data(#"[{"operationName":"A"},{"operationName":"B"}]"#.utf8)
        XCTAssertEqual(GraphQL.operationName(url: endpoint, body: body), "A, B")
    }

    func testOperationNameFromGETQuery() {
        let url = URL(string: "https://api.example.com/graphql?operationName=HomeFeed&variables=%7B%7D")!
        XCTAssertEqual(GraphQL.operationName(url: url, body: Data()), "HomeFeed")
    }

    func testNonGraphQLBody() {
        XCTAssertNil(GraphQL.operationName(url: endpoint, body: Data(#"{"name":"x"}"#.utf8)))
        XCTAssertNil(GraphQL.operationName(url: endpoint, body: Data("not json".utf8)))
    }
}

final class OverrideRuleTests: XCTestCase {
    private let url = URL(string: "https://api.example.com/v1/user/42?full=1")!

    func testRuleWithoutCriteriaMatchesNothing() {
        XCTAssertFalse(OverrideRule(name: "empty").matches(method: "GET", url: url, graphQLOperation: nil))
    }

    func testAllFilledFieldsMustMatch() {
        let rule = OverrideRule(name: "r", method: "GET", hostContains: "example.com", pathContains: "/user/")
        XCTAssertTrue(rule.matches(method: "get", url: url, graphQLOperation: nil))
        XCTAssertFalse(rule.matches(method: "POST", url: url, graphQLOperation: nil))
        XCTAssertFalse(rule.matches(method: "GET", url: URL(string: "https://other.com/v1/user/1")!, graphQLOperation: nil))
    }

    func testPathMatchIncludesQuery() {
        let rule = OverrideRule(name: "r", pathContains: "full=1")
        XCTAssertTrue(rule.matches(method: "GET", url: url, graphQLOperation: nil))
    }

    func testDisabledRuleDoesNotMatch() {
        let rule = OverrideRule(name: "r", isEnabled: false, hostContains: "example.com")
        XCTAssertFalse(rule.matches(method: "GET", url: url, graphQLOperation: nil))
    }

    func testGraphQLOperationMatchesInsideBatch() {
        let rule = OverrideRule(name: "r", graphQLOperation: "getuser")
        XCTAssertTrue(rule.matches(method: "POST", url: url, graphQLOperation: "Other, GetUser"))
        XCTAssertFalse(rule.matches(method: "POST", url: url, graphQLOperation: "GetUserDetails"))
        XCTAssertFalse(rule.matches(method: "POST", url: url, graphQLOperation: nil))
    }

    func testRuleFromRecordPrefillsResponse() {
        var record = HTTPRecord(clientAddress: "127.0.0.1", method: "POST", url: URL(string: "https://api.example.com/graphql")!,
                                requestHeaders: [], requestBody: Data(), graphQLOperation: "GetUser")
        record.statusCode = 201
        record.responseHeaders = [HeaderField(name: "Content-Type", value: "application/json"),
                                  HeaderField(name: "Content-Encoding", value: "gzip")]
        record.responseBody = Data(#"{"b":1,"a":2}"#.utf8)
        let rule = OverrideRule.from(record)
        XCTAssertEqual(rule.graphQLOperation, "GetUser")
        XCTAssertEqual(rule.pathContains, "")
        XCTAssertEqual(rule.statusCode, 201)
        XCTAssertEqual(rule.headers.map(\.name), ["Content-Type"])
        XCTAssertTrue(rule.body.contains("\"a\" : 2"))
    }

    func testStoreRoundTrip() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        let store = OverrideStore(fileURL: file)
        store.rules = [OverrideRule(name: "saved", hostContains: "x.com")]
        XCTAssertEqual(OverrideStore(fileURL: file).rules.map(\.name), ["saved"])
    }
}

final class ProfileBuilderTests: XCTestCase {
    private let der: [UInt8] = Array("certificate".utf8)

    private func payloads(_ data: Data) throws -> [[String: Any]] {
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(plist["PayloadType"] as? String, "Configuration")
        return try XCTUnwrap(plist["PayloadContent"] as? [[String: Any]])
    }

    func testProfileWithWiFi() throws {
        let settings = ProfileSettings(ssid: "Office", password: "secret", proxyHost: "192.168.1.20", proxyPort: 9090)
        let content = try payloads(ProfileBuilder.build(certificateDER: der, settings: settings))
        XCTAssertEqual(content.count, 2)
        XCTAssertEqual(content[0]["PayloadType"] as? String, "com.apple.security.root")
        XCTAssertEqual(content[0]["PayloadContent"] as? Data, Data(der))
        let wifi = content[1]
        XCTAssertEqual(wifi["PayloadType"] as? String, "com.apple.wifi.managed")
        XCTAssertEqual(wifi["SSID_STR"] as? String, "Office")
        XCTAssertEqual(wifi["Password"] as? String, "secret")
        XCTAssertEqual(wifi["ProxyType"] as? String, "Manual")
        XCTAssertEqual(wifi["ProxyServer"] as? String, "192.168.1.20")
        XCTAssertEqual(wifi["ProxyServerPort"] as? Int, 9090)
    }

    func testMissingPasswordLeavesOutTheWiFiPayload() throws {
        // Apple TV cannot prompt for a password during install and rejects the whole profile.
        let settings = ProfileSettings(ssid: "Office", password: "", proxyHost: "10.0.0.2", proxyPort: 9090)
        XCTAssertEqual(try payloads(ProfileBuilder.build(certificateDER: der, settings: settings)).count, 1)
    }

    func testWiFiPayloadMatchesAppleConfiguratorFormat() throws {
        let settings = ProfileSettings(ssid: "Office", password: "secret", proxyHost: "10.0.0.2", proxyPort: 9090)
        let wifi = try payloads(ProfileBuilder.build(certificateDER: der, settings: settings))[1]
        XCTAssertEqual(wifi["EncryptionType"] as? String, "WPA")
        XCTAssertEqual(wifi["CaptiveBypass"] as? Bool, false)
        XCTAssertEqual(wifi["DisableAssociationMACRandomization"] as? Bool, false)
        XCTAssertEqual(wifi["AutoJoin"] as? Bool, true)
    }

    func testCertificateOnlyWithoutWiFiName() throws {
        let settings = ProfileSettings(ssid: "  ", proxyHost: "10.0.0.2", proxyPort: 9090)
        XCTAssertEqual(try payloads(ProfileBuilder.build(certificateDER: der, settings: settings)).count, 1)
    }

    func testIdentifiersAreStableSoReinstallsReplace() throws {
        let a = ProfileSettings(ssid: "Office", password: "x", proxyHost: "10.0.0.2", proxyPort: 9090)
        var b = a
        b.proxyHost = "10.0.0.3"
        let first = try payloads(ProfileBuilder.build(certificateDER: der, settings: a))
        let second = try payloads(ProfileBuilder.build(certificateDER: der, settings: b))
        XCTAssertEqual(first.map { $0["PayloadUUID"] as? String }, second.map { $0["PayloadUUID"] as? String })
    }
}

final class CertificateAuthorityTests: XCTestCase {
    func testCreatesOnceThenReloads() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = try CertificateAuthority(directory: directory)
        let second = try CertificateAuthority(directory: directory)
        XCTAssertEqual(first.der, second.der)
        XCTAssertTrue(first.pem.hasPrefix("-----BEGIN CERTIFICATE-----"))
        XCTAssertNotNil(SecCertificateCreateWithData(nil, Data(first.der) as CFData), "DER must be a valid certificate")
    }

    func testIssuesHostCertificates() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let ca = try CertificateAuthority(directory: directory)
        XCTAssertNoThrow(try ca.serverContext(for: "api.example.com"))
        XCTAssertNoThrow(try ca.serverContext(for: "192.168.1.20"))
        XCTAssertTrue(try ca.serverContext(for: "API.example.com") === ca.serverContext(for: "api.example.com"))
    }

    func testIPAddressDetection() {
        XCTAssertEqual(CertificateAuthority.ipAddressBytes("10.0.0.1"), [10, 0, 0, 1])
        XCTAssertEqual(CertificateAuthority.ipAddressBytes("[::1]")?.count, 16)
        XCTAssertNil(CertificateAuthority.ipAddressBytes("example.com"))
    }
}

final class ParsingTests: XCTestCase {
    func testAuthority() {
        XCTAssertEqual(ConnectionRouter.parseAuthority("api.example.com:8443")?.0, "api.example.com")
        XCTAssertEqual(ConnectionRouter.parseAuthority("api.example.com:8443")?.1, 8443)
        XCTAssertEqual(ConnectionRouter.parseAuthority("example.com")?.1, 443)
        XCTAssertEqual(ConnectionRouter.parseAuthority("[::1]:9000")?.0, "::1")
        XCTAssertEqual(ConnectionRouter.parseAuthority("[::1]:9000")?.1, 9000)
    }

    func testSimulatorListing() {
        let json = """
        {"devices":{
          "com.apple.CoreSimulator.SimRuntime.iOS-26-2":[{"udid":"A","name":"iPhone 17","state":"Booted"},{"udid":"B","name":"iPhone SE","state":"Shutdown"}],
          "com.apple.CoreSimulator.SimRuntime.tvOS-26-0":[{"udid":"C","name":"Apple TV 4K","state":"Booted"}]
        }}
        """
        let simulators = SimulatorManager.parse(Data(json.utf8))
        XCTAssertEqual(simulators.map(\.udid), ["A", "C"])
        XCTAssertEqual(simulators.map(\.runtime), ["iOS 26.2", "tvOS 26.0"])
    }

    func testNetworkServices() {
        let output = "An asterisk (*) denotes that a network service is disabled.\nWi-Fi\n*Bluetooth PAN\nUSB 10/100/1000 LAN\n"
        XCTAssertEqual(SystemProxy.parseServices(output), ["Wi-Fi", "USB 10/100/1000 LAN"])
    }

    func testProxySetting() {
        let output = "Enabled: Yes\nServer: proxy.corp\nPort: 8080\nAuthenticated Proxy Enabled: 0\n"
        XCTAssertEqual(SystemProxy.parseProxy(output), .init(enabled: true, server: "proxy.corp", port: 8080))
        XCTAssertEqual(SystemProxy.parseProxy("Enabled: No\nServer: \nPort: 0\n").enabled, false)
    }
}

final class ProxyEnvironmentClientsTests: XCTestCase {
    func testLocalProxyValues() {
        for value in ["http://127.0.0.1:9090", "http://127.0.0.1:9090/", "127.0.0.1:9090", "localhost:9090",
                      "https://LOCALHOST:9090", "http://[::1]:9090"] {
            XCTAssertTrue(ProxyEnvironmentClients.isLocal(proxy: value, port: 9090), value)
        }
        for value in ["http://127.0.0.1:8888", "http://proxy.corp:9090", "", "127.0.0.1"] {
            XCTAssertFalse(ProxyEnvironmentClients.isLocal(proxy: value, port: 9090), value)
        }
    }

    func testOnlyProxyVariablesCount() {
        XCTAssertTrue(ProxyEnvironmentClients.pointsAt(port: 9090, environment: ["PATH=/usr/bin", "HTTPS_PROXY=http://127.0.0.1:9090"]))
        XCTAssertTrue(ProxyEnvironmentClients.pointsAt(port: 9090, environment: ["all_proxy=127.0.0.1:9090"]))
        XCTAssertFalse(ProxyEnvironmentClients.pointsAt(port: 9090, environment: ["NO_PROXY=127.0.0.1:9090", "MY_URL=http://127.0.0.1:9090"]))
        XCTAssertFalse(ProxyEnvironmentClients.pointsAt(port: 9090, environment: ["HTTPS_PROXY=http://127.0.0.1:8888"]))
    }

    func testProcArgsSplitArgumentsFromEnvironment() {
        var bytes: [UInt8] = []
        withUnsafeBytes(of: Int32(2)) { bytes += $0 }
        bytes += Array("/bin/zsh".utf8) + [0, 0, 0]
        bytes += Array("zsh".utf8) + [0] + Array("-l".utf8) + [0]
        bytes += Array("HOME=/Users/me".utf8) + [0] + Array("HTTPS_PROXY=http://127.0.0.1:9090".utf8) + [0, 0]
        bytes += Array("executable_path=/bin/zsh".utf8) + [0]
        let parsed = LocalProcessResolver.parseProcArgs(bytes)
        XCTAssertEqual(parsed.arguments, ["zsh", "-l"])
        XCTAssertEqual(parsed.environment, ["HOME=/Users/me", "HTTPS_PROXY=http://127.0.0.1:9090"])
    }

    func testSummaryCountsOnlyOutermostProcesses() {
        let processes: [ProxyEnvironmentClients.Process] = [
            .init(pid: 10, parent: 1, path: "/Applications/Claude.app/Contents/Helpers/disclaimer"),
            .init(pid: 11, parent: 10, path: "/Users/me/Library/Application Support/Claude/claude-code/2.1/claude.app/Contents/MacOS/claude"),
            .init(pid: 12, parent: 11, path: "/bin/zsh"),
            .init(pid: 20, parent: 1, path: "/Applications/Claude.app/Contents/Helpers/disclaimer"),
            .init(pid: 30, parent: 5, path: "/opt/homebrew/bin/node"),
        ]
        XCTAssertEqual(ProxyEnvironmentClients.summarize(processes), [
            .init(name: "Claude Code session", count: 2),
            .init(name: "node", count: 1),
        ])
    }
}

final class TLSHealthTests: XCTestCase {
    func testUntrustedClientIsNotMistakenForPinning() {
        let health = TLSHealth()
        XCTAssertEqual(health.handshakeFailed(client: "10.0.0.5", host: "a.com"), .clientDoesNotTrustCertificate)
        XCTAssertEqual(health.handshakeFailed(client: "10.0.0.5", host: "a.com"), .clientDoesNotTrustCertificate)
        XCTAssertFalse(health.shouldPassThrough(host: "a.com"))
    }

    func testHostIsPassedThroughAfterTwoRejectionsFromATrustingClient() {
        let health = TLSHealth()
        health.handshakeSucceeded(client: "10.0.0.5")
        XCTAssertEqual(health.handshakeFailed(client: "10.0.0.5", host: "pinned.com"), .rejectedOnce)
        XCTAssertFalse(health.shouldPassThrough(host: "pinned.com"))
        XCTAssertEqual(health.handshakeFailed(client: "10.0.0.5", host: "pinned.com"), .pinnedNowPassingThrough)
        XCTAssertTrue(health.shouldPassThrough(host: "PINNED.com"))
        health.clearPinned()
        XCTAssertFalse(health.shouldPassThrough(host: "pinned.com"))
    }

    func testUntrustedDeviceKeepsWorkingThenRetriesDecryption() {
        let health = TLSHealth()
        let start = Date()
        XCTAssertEqual(health.handshakeFailed(client: "10.0.0.9", host: "a.com", now: start), .clientDoesNotTrustCertificate)
        XCTAssertEqual(health.handshakeFailed(client: "10.0.0.9", host: "b.com", now: start), .clientDoesNotTrustCertificate)
        XCTAssertEqual(health.handshakeFailed(client: "10.0.0.9", host: "c.com", now: start), .clientDoesNotTrustCertificatePassingThrough)
        XCTAssertTrue(health.shouldPassThrough(host: "anything.com", client: "10.0.0.9", now: start.addingTimeInterval(30)))
        XCTAssertFalse(health.shouldPassThrough(host: "anything.com", client: "10.0.0.10", now: start.addingTimeInterval(30)))
        XCTAssertFalse(health.shouldPassThrough(host: "anything.com", client: "10.0.0.9", now: start.addingTimeInterval(61)))
        XCTAssertTrue(health.pinned.isEmpty, "An untrusted device must not mark hosts as pinned")
    }

    func testApplePinnedServicesAreNeverDecrypted() {
        let health = TLSHealth()
        XCTAssertTrue(health.shouldPassThrough(host: "gateway.icloud.com", client: "192.168.1.42"))
        XCTAssertTrue(health.shouldPassThrough(host: "init.itunes.apple.com", client: "192.168.1.42"))
        XCTAssertTrue(health.shouldPassThrough(host: "APPLE.COM", client: "192.168.1.42"))
        XCTAssertFalse(health.shouldPassThrough(host: "pineapple.com", client: "192.168.1.42"))
        XCTAssertFalse(health.shouldPassThrough(host: "api.example.com", client: "192.168.1.42"))
    }

    /// Regression: one pinned SDK retrying must not make a device that trusts the certificate look untrusted.
    func testRetriesOnOneHostDoNotMarkTheDeviceUntrusted() {
        let health = TLSHealth()
        for _ in 0..<5 {
            XCTAssertEqual(health.handshakeFailed(client: "192.168.1.42", host: "pinned-sdk.com"), .clientDoesNotTrustCertificate)
        }
        XCTAssertFalse(health.shouldPassThrough(host: "api.example.com", client: "192.168.1.42"))
    }

    func testASuccessfulDecryptEndsTheDevicePassThrough() {
        let health = TLSHealth()
        let start = Date()
        for host in ["a.com", "b.com", "c.com"] { _ = health.handshakeFailed(client: "192.168.1.42", host: host, now: start) }
        XCTAssertTrue(health.shouldPassThrough(host: "api.example.com", client: "192.168.1.42", now: start))
        health.handshakeSucceeded(client: "192.168.1.42")
        XCTAssertFalse(health.shouldPassThrough(host: "api.example.com", client: "192.168.1.42", now: start))
    }

    func testExcludedHostsIncludeSubdomains() {
        let health = TLSHealth()
        health.setExcluded(["apple.com", " "])
        XCTAssertTrue(health.shouldPassThrough(host: "gateway.icloud.apple.com"))
        XCTAssertTrue(health.shouldPassThrough(host: "apple.com"))
        XCTAssertFalse(health.shouldPassThrough(host: "notapple.com"))
    }
}

/// Runs the real proxy on a local port. Uses only override rules and local pages, so it needs no internet.
final class ProxyServerIntegrationTests: XCTestCase {
    private var directory: URL!
    private var server: ProxyServer!
    private var port = 0
    private let events = EventCollector()

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let ca = try CertificateAuthority(directory: directory)
        let store = OverrideStore(fileURL: nil)
        store.rules = [
            OverrideRule(name: "user", hostContains: "api.test", pathContains: "/user", statusCode: 418, body: #"{"mocked":true}"#),
            OverrideRule(name: "gql", graphQLOperation: "GetShow", body: #"{"data":{"show":null}}"#),
            OverrideRule(name: "drop", pathContains: "/drop", action: .fail)
        ]
        let collector = events
        server = ProxyServer(
            certificateAuthority: ca,
            overrides: store,
            profile: { try? ProfileBuilder.build(certificateDER: ca.der, settings: ProfileSettings(ssid: "Office", proxyHost: "10.0.0.2", proxyPort: 9090)) },
            onEvent: { collector.append($0) }
        )
        port = Int.random(in: 20_000...40_000)
        try server.start(port: port)
    }

    override func tearDown() {
        server.stop()
        try? FileManager.default.removeItem(at: directory)
    }

    private func proxiedSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [
            kCFNetworkProxiesHTTPEnable as String: true,
            kCFNetworkProxiesHTTPProxy as String: "127.0.0.1",
            kCFNetworkProxiesHTTPPort as String: port
        ]
        return URLSession(configuration: configuration)
    }

    func testOverrideAnswersWithoutTheNetwork() async throws {
        let (data, response) = try await proxiedSession().data(from: URL(string: "http://api.test/user/1")!)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 418)
        XCTAssertEqual(String(data: data, encoding: .utf8), #"{"mocked":true}"#)

        try await Task.sleep(nanoseconds: 100_000_000)
        let updated = events.updated.first { $0.url.path == "/user/1" }
        XCTAssertEqual(updated?.overrideName, "user")
        XCTAssertEqual(updated?.statusCode, 418)
    }

    func testGraphQLOverrideMatchesByOperationName() async throws {
        var request = URLRequest(url: URL(string: "http://api.test/graphql")!)
        request.httpMethod = "POST"
        request.httpBody = Data(#"{"operationName":"GetShow","query":"query GetShow { show { id } }"}"#.utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (data, _) = try await proxiedSession().data(for: request)
        XCTAssertEqual(String(data: data, encoding: .utf8), #"{"data":{"show":null}}"#)
    }

    func testFailOverrideDropsTheConnection() async {
        do {
            _ = try await proxiedSession().data(from: URL(string: "http://api.test/drop")!)
            XCTFail("Expected the connection to be dropped")
        } catch {
            // Expected.
        }
    }

    func testServesProfileDirectly() async throws {
        let url = URL(string: "http://127.0.0.1:\(port)/tv")!
        let (data, response) = try await URLSession(configuration: .ephemeral).data(from: url)
        XCTAssertEqual((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type"), "application/x-apple-aspen-config")
        XCTAssertNotNil(try PropertyListSerialization.propertyList(from: data, format: nil))
    }

    func testServesSetupHostThroughTheProxy() async throws {
        let (data, response) = try await proxiedSession().data(from: URL(string: "http://inspector.setup/")!)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains(#"href="/profile">Download profile"#))
    }

    func testEarlyHintsBeforeFinalResponseDoesNotCrash() async throws {
        let raw = "HTTP/1.1 103 Early Hints\r\nLink: </a.css>; rel=preload\r\n\r\nHTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok"
        let upstreamPort = try serveOnce(rawResponse: Data(raw.utf8))
        let (data, response) = try await proxiedSession().data(from: URL(string: "http://127.0.0.1:\(upstreamPort)/hints")!)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "ok")
    }

    func testMultipartMixedReplaceMultipleHeadsDoesNotCrash() async throws {
        let body = "--part\r\nContent-Type: text/plain\r\n\r\none\r\n--part\r\nContent-Type: text/plain\r\n\r\ntwo\r\n--part--\r\n"
        let raw = "HTTP/1.1 200 OK\r\nContent-Type: multipart/x-mixed-replace; boundary=part\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n" + body
        let upstreamPort = try serveOnce(rawResponse: Data(raw.utf8))
        let (data, response) = try await proxiedSession().data(from: URL(string: "http://127.0.0.1:\(upstreamPort)/stream")!)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertFalse(data.isEmpty)
    }

    /// Starts a one-shot loopback HTTP server that replies with `rawResponse` after reading a request.
    private func serveOnce(rawResponse: Data) throws -> UInt16 {
        let listenFD = socket(AF_INET, SOCK_STREAM, 0)
        XCTAssertGreaterThanOrEqual(listenFD, 0)
        var yes: Int32 = 1
        setsockopt(listenFD, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = 0
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(listenFD, $0, length) == 0 && getsockname(listenFD, $0, &length) == 0
            }
        }
        XCTAssertTrue(bound)
        XCTAssertEqual(Darwin.listen(listenFD, 1), 0)
        let assignedPort = UInt16(bigEndian: address.sin_port)

        DispatchQueue.global().async {
            defer { Darwin.close(listenFD) }
            let clientFD = Darwin.accept(listenFD, nil, nil)
            guard clientFD >= 0 else { return }
            defer { Darwin.close(clientFD) }
            var buf = [UInt8](repeating: 0, count: 4096)
            _ = Darwin.recv(clientFD, &buf, buf.count, 0)
            rawResponse.withUnsafeBytes { bytes in
                guard let base = bytes.baseAddress else { return }
                var sent = 0
                while sent < rawResponse.count {
                    let n = Darwin.send(clientFD, base.advanced(by: sent), rawResponse.count - sent, 0)
                    if n <= 0 { break }
                    sent += n
                }
            }
        }
        return assignedPort
    }
}

final class BaseURLTests: XCTestCase {
    private func record(_ url: String) -> HTTPRecord {
        HTTPRecord(clientAddress: "127.0.0.1", method: "GET", url: URL(string: url)!,
                   requestHeaders: [], requestBody: Data(), graphQLOperation: nil)
    }

    func testBaseURLDropsPathAndDefaultPort() {
        XCTAssertEqual(record("https://api.example.com/v1/user?id=1").baseURL, "https://api.example.com")
        XCTAssertEqual(record("https://api.example.com:443/v1").baseURL, "https://api.example.com")
        XCTAssertEqual(record("http://example.com:80/").baseURL, "http://example.com")
    }

    func testBaseURLKeepsSchemeAndCustomPort() {
        XCTAssertEqual(record("http://localhost:8080/health").baseURL, "http://localhost:8080")
        XCTAssertNotEqual(record("http://example.com/").baseURL, record("https://example.com/").baseURL)
    }
}

final class ResponseKindTests: XCTestCase {
    private func record(type: String? = nil, status: Int = 200, method: String = "GET",
                        state: HTTPRecord.State = .completed) -> HTTPRecord {
        var record = HTTPRecord(clientAddress: "127.0.0.1", method: method,
                                url: URL(string: "https://example.test/resource")!, requestHeaders: [],
                                requestBody: Data(), graphQLOperation: nil)
        record.responseHeaders = type.map { [HeaderField(name: "content-type", value: $0)] } ?? []
        record.statusCode = status
        record.state = state
        return record
    }

    func testFailuresTakePrecedenceOverResponseFormat() {
        XCTAssertEqual(record(type: "application/json", status: 503).responseKind, .serverError)
        XCTAssertEqual(record(type: "text/html", status: 404).responseKind, .clientError)
        XCTAssertEqual(record(type: "image/png", state: .failed("Connection timed out")).responseKind, .connectionFailure)
    }

    func testResponseKindsUseMediaTypeWithoutParameters() {
        let cases: [(String, HTTPRecord.ResponseKind)] = [
            ("Application/GraphQL-Response+JSON; charset=utf-8", .json),
            ("application/problem+json", .json),
            (" image/png ", .image),
            ("image/svg+xml", .image),
            ("text/html; charset=utf-8", .html),
            ("application/atom+xml", .code),
            ("application/pdf", .pdf),
            ("audio/mpeg", .audio),
            ("video/mp4", .video),
            ("font/woff2", .font),
            ("application/zip", .archive),
            ("text/csv", .table),
            ("text/plain", .text),
            ("application/octet-stream", .other),
        ]
        for (type, expected) in cases {
            XCTAssertEqual(record(type: type).responseKind, expected, type)
        }
        XCTAssertEqual(record().responseKind, .other)
    }

    func testKindsDistinguishPendingTunnelsRedirectsAndEmptyResponses() {
        XCTAssertEqual(record(state: .pending).responseKind, .pending)
        XCTAssertEqual(record(state: .tunneled("Not decrypted")).responseKind, .tunneled)
        XCTAssertEqual(record(status: 302).responseKind, .redirect)
        XCTAssertEqual(record(status: 304).responseKind, .notModified)
        XCTAssertEqual(record(type: "application/json", status: 204).responseKind, .empty)
        XCTAssertEqual(record(type: "image/png", method: "HEAD").responseKind, .empty)
    }
}

final class TrafficPathTreeTests: XCTestCase {
    private let baseURL = "https://example.test"

    private func record(_ path: String, operation: String? = nil) -> HTTPRecord {
        HTTPRecord(clientAddress: "127.0.0.1", method: "GET", url: URL(string: baseURL + path)!,
                   requestHeaders: [], requestBody: Data(), graphQLOperation: operation)
    }

    func testRepeatedRequestsAreLeavesBesideTheirSiblingFolders() throws {
        let parent = record("/api/users")
        let first = record("/api/users/token?id=1")
        let second = record("/api/users/token?id=2")
        let tree = TrafficPathTree(baseURL: baseURL, records: [parent, first, second])

        let api = try XCTUnwrap(tree.folders.first)
        let users = try XCTUnwrap(api.folders.first)
        XCTAssertEqual([api.title, users.title], ["api", "users"])
        XCTAssertEqual([api.callCount, users.callCount], [3, 2])
        XCTAssertEqual(api.calls.map(\.record.id), [parent.id])
        XCTAssertEqual(api.calls.map(\.title), ["users"])
        XCTAssertEqual(users.calls.map(\.record.id), [first.id, second.id])
        XCTAssertEqual(users.calls.map(\.title), ["token", "token"])
        XCTAssertTrue(users.folders.isEmpty)
        XCTAssertEqual(Set(tree.folderIDs), [api.id, users.id])
    }

    func testKeepsEncodedSlashesAndTrailingSlashesDistinct() throws {
        let root = record("")
        let encoded = record("/api/a%2Fb")
        let nested = record("/api/a/b")
        let trailing = record("/api/a/b/")
        let tree = TrafficPathTree(baseURL: baseURL, records: [root, encoded, nested, trailing])

        XCTAssertEqual(tree.calls.map(\.record.id), [root.id])
        XCTAssertEqual(tree.calls.map(\.title), ["/"])
        let api = try XCTUnwrap(tree.folders.first { $0.title == "api" })
        XCTAssertEqual(api.calls.map(\.record.id), [encoded.id])
        XCTAssertEqual(api.calls.map(\.title), ["a/b"])
        let a = try XCTUnwrap(api.folders.first { $0.title == "a" })
        XCTAssertEqual(a.calls.map(\.record.id), [nested.id, trailing.id])
        XCTAssertEqual(a.calls.map(\.title), ["b", "b/"])
        XCTAssertTrue(a.folders.isEmpty)
    }

    func testSubtreeExpansionIncludesOnlyDescendantsOfTheSelectedFolder() throws {
        let tree = TrafficPathTree(baseURL: baseURL, records: [
            record("/api/users/token"), record("/api/users/profile/avatars/main.png"), record("/api/status/health"),
        ])
        let api = try XCTUnwrap(tree.folders.first)
        let users = try XCTUnwrap(api.folders.first { $0.title == "users" })
        XCTAssertEqual(Set(users.descendantIDs.map { String($0.path) }),
                       ["/api/users/profile", "/api/users/profile/avatars"])
    }

    func testGraphQLOperationsRemainIndividualRequests() throws {
        let first = record("/graphql?query=first", operation: "Payload")
        let second = record("/graphql?query=second", operation: "Session")
        let sameNamePath = record("/graphql/Payload")
        let tree = TrafficPathTree(baseURL: baseURL, records: [first, second, sameNamePath])
        let graphql = try XCTUnwrap(tree.folders.first)

        XCTAssertEqual(tree.calls.map(\.record.id), [first.id, second.id])
        XCTAssertEqual(tree.calls.map(\.record.graphQLOperation), ["Payload", "Session"])
        XCTAssertEqual(tree.calls.map(\.title), ["graphql", "graphql"])
        XCTAssertEqual(graphql.callCount, 1)
        XCTAssertTrue(graphql.folders.isEmpty)
        XCTAssertEqual(graphql.calls.map(\.record.id), [sameNamePath.id])
    }
}

final class BodyFormatTests: XCTestCase {
    func testFormBodyDecodesPlusPercentAndDuplicates() {
        let fields = FormEncoding.parse("pageName=PLUS%20LIVE%3AGLOBAL&q=a+b&empty=&tag=1&tag=2&.a")
        XCTAssertEqual(fields, [
            KeyValue("pageName", "PLUS LIVE:GLOBAL"), KeyValue("q", "a b"), KeyValue("empty", ""),
            KeyValue("tag", "1"), KeyValue("tag", "2"), KeyValue(".a", "")
        ])
    }

    func testAnalyticsBeaconIsShownAsATable() {
        let body = "ndh=1&c.&a.&AppID=MyApp%2010.0&DeviceName=AppleTV14%2C1&.a&.c&pageName=PLUS%20LIVE"
        let content = BodyContent(data: Data(body.utf8), contentType: "application/x-www-form-urlencoded")
        XCTAssertEqual(content.availableFormats.first, .table)
        XCTAssertTrue(content.tableRows.contains(KeyValue("AppID", "MyApp 10.0")))
        XCTAssertTrue(content.tableRows.contains(KeyValue("DeviceName", "AppleTV14,1")))
    }

    func testFormWithoutContentTypeIsDetected() {
        XCTAssertTrue(FormEncoding.looksLikeForm("a=1&b=2"))
        XCTAssertFalse(FormEncoding.looksLikeForm("hello world"))
        XCTAssertFalse(FormEncoding.looksLikeForm("<html>a=1</html> x"))
    }

    func testJSONOffersPrettyAndFlattenedTable() {
        let body = #"{"data":{"items":[{"id":7,"live":true}],"name":null}}"#
        let content = BodyContent(data: Data(body.utf8), contentType: "application/json")
        XCTAssertEqual(content.availableFormats, [.tree, .json, .table, .raw, .hex])
        XCTAssertEqual(content.tableRows, [
            KeyValue("data.items[0].id", "7"), KeyValue("data.items[0].live", "true"), KeyValue("data.name", "null")
        ])
        XCTAssertTrue(content.text(for: .json)?.contains("\"items\" : [") == true)
    }

    func testQueryParametersAreDecoded() {
        let url = URL(string: "https://x.com/b/ss?AQB=1&pageName=Home%20Page&q=a+b")!
        XCTAssertEqual(FormEncoding.queryParameters(of: url), [KeyValue("AQB", "1"), KeyValue("pageName", "Home Page"), KeyValue("q", "a b")])
        XCTAssertEqual(FormEncoding.queryParameters(of: URL(string: "https://x.com/")!), [])
    }

    func testTableAsJSONGroupsDuplicates() throws {
        let content = BodyContent(data: Data("a=1&b=2&a=3".utf8), contentType: nil)
        let object = try JSONSerialization.jsonObject(with: Data(try XCTUnwrap(content.tableAsJSON).utf8)) as? [String: Any]
        XCTAssertEqual(object?["a"] as? [String], ["1", "3"])
        XCTAssertEqual(object?["b"] as? String, "2")
    }

    func testHexDumpLayout() {
        let dump = HexDump.render(Data("Hello, hex dump!\u{0}".utf8))
        let lines = dump.split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasPrefix("00000000  48 65 6c 6c 6f 2c 20 68  65 78 20 64 75 6d 70 21  |Hello, hex dump!|"))
        XCTAssertTrue(lines[1].hasPrefix("00000010  00"))
        XCTAssertTrue(lines[1].hasSuffix("|.|"))
    }

    func testBinaryOnlyOffersHex() {
        let content = BodyContent(data: Data([0xff, 0xfe, 0x00, 0x80]), contentType: "application/octet-stream")
        XCTAssertEqual(content.availableFormats, [.hex])
    }

    func testJSONSyntaxHighlighterHandlesEscapesNumbersLiteralsAndEmojis() {
        let json = """
        {
          "title": "Newly Released 🌟",
          "quoted": "say \\"hi\\"\\\\",
          "count": -42.5e+1,
          "flags": [true, false, null],
          "nullable": "true"
        }
        """
        let ns = json as NSString
        let tokens = JSONSyntaxHighlighter.tokenize(json)
        let extracted = tokens.map { (ns.substring(with: NSRange(location: $0.location, length: $0.length)), $0.kind) }

        XCTAssertEqual(extracted.count, 12)
        XCTAssertEqual(extracted[0].0, "\"title\""); XCTAssertEqual(extracted[0].1, .key)
        XCTAssertEqual(extracted[1].0, "\"Newly Released 🌟\""); XCTAssertEqual(extracted[1].1, .string)
        XCTAssertEqual(extracted[2].0, "\"quoted\""); XCTAssertEqual(extracted[2].1, .key)
        XCTAssertEqual(extracted[3].0, "\"say \\\"hi\\\"\\\\\""); XCTAssertEqual(extracted[3].1, .string)
        XCTAssertEqual(extracted[4].0, "\"count\""); XCTAssertEqual(extracted[4].1, .key)
        XCTAssertEqual(extracted[5].0, "-42.5e+1"); XCTAssertEqual(extracted[5].1, .number)
        XCTAssertEqual(extracted[6].0, "\"flags\""); XCTAssertEqual(extracted[6].1, .key)
        XCTAssertEqual(extracted[7].0, "true"); XCTAssertEqual(extracted[7].1, .literal)
        XCTAssertEqual(extracted[8].0, "false"); XCTAssertEqual(extracted[8].1, .literal)
        XCTAssertEqual(extracted[9].0, "null"); XCTAssertEqual(extracted[9].1, .literal)
        XCTAssertEqual(extracted[10].0, "\"nullable\""); XCTAssertEqual(extracted[10].1, .key)
        XCTAssertEqual(extracted[11].0, "\"true\""); XCTAssertEqual(extracted[11].1, .string)
    }

    func testJSONSyntaxHighlighterHandlesTruncatedAndNonKeywordIdentifiersSafely() {
        XCTAssertEqual(JSONSyntaxHighlighter.tokenize("mytrue nullable - cut"), [])
        let truncated = "\"abc\\"
        let tokens = JSONSyntaxHighlighter.tokenize(truncated)
        XCTAssertEqual(tokens, [JSONSyntaxHighlighter.Token(location: 0, length: 5, kind: .string)])
    }
}

final class SystemProxyTests: XCTestCase {
    typealias Setting = SystemProxy.ProxySetting

    func testOwnProxyIsRecognised() {
        XCTAssertTrue(SystemProxy.isOwnProxy(Setting(enabled: true, server: "127.0.0.1", port: 9090), port: 9090))
        XCTAssertTrue(SystemProxy.isOwnProxy(Setting(enabled: true, server: "localhost", port: 9090), port: 9090))
        XCTAssertFalse(SystemProxy.isOwnProxy(Setting(enabled: false, server: "127.0.0.1", port: 9090), port: 9090))
        XCTAssertFalse(SystemProxy.isOwnProxy(Setting(enabled: true, server: "127.0.0.1", port: 8888), port: 9090), "Charles is the user's own setting")
        XCTAssertFalse(SystemProxy.isOwnProxy(Setting(enabled: true, server: "10.0.0.2", port: 9090), port: 9090))
    }

    /// Regression: a leftover 127.0.0.1:9090 saved as the "previous" setting was put back on quit, cutting the
    /// Mac off the internet.
    func testLeftoverOwnProxyIsNeverRestored() {
        let saved = SystemProxy.SavedService(
            service: "Wi-Fi",
            web: Setting(enabled: true, server: "127.0.0.1", port: 9090),
            secure: Setting(enabled: true, server: "corp-proxy.example.com", port: 3128)
        ).forgettingOwnProxy(port: 9090)
        XCTAssertFalse(saved.web.enabled)
        XCTAssertEqual(saved.secure, Setting(enabled: true, server: "corp-proxy.example.com", port: 3128))
    }
}

final class TrafficSourceTests: XCTestCase {
    func testSimulatorAppPathGivesItsDevice() {
        let path = "/Users/me/Library/Developer/CoreSimulator/Devices/9228C2F7-1374-4E69-947C-1D03F9CC189E/data/Containers/Bundle/Application/5F6A1B03/My App.app/My App"
        XCTAssertEqual(LocalOrigin.from(executablePath: path), .simulator(udid: "9228C2F7-1374-4E69-947C-1D03F9CC189E", app: "My App"))
    }

    func testSimulatorRuntimeAndMacPaths() {
        XCTAssertEqual(LocalOrigin.from(executablePath: "/Library/Developer/CoreSimulator/Volumes/iOS_23A/Library/Developer/CoreSimulator/Profiles/Runtimes/iOS 26.0.simruntime/Contents/Resources/RuntimeRoot/usr/libexec/nsurlsessiond"), .simulatorSystem)
        XCTAssertEqual(LocalOrigin.from(executablePath: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper"), .mac(app: "Google Chrome"))
        XCTAssertEqual(LocalOrigin.from(executablePath: "/usr/bin/curl"), .mac(app: "curl"))
    }

    /// Opens a real connection from this process and checks the kernel scan attributes it to us.
    func testScanFindsTheProcessThatOwnsAConnection() throws {
        let server = socket(AF_INET, SOCK_STREAM, 0)
        let client = socket(AF_INET, SOCK_STREAM, 0)
        defer { Darwin.close(server); Darwin.close(client) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = 0
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = Darwin.bind(server, $0, length); _ = getsockname(server, $0, &length) }
        }
        XCTAssertEqual(Darwin.listen(server, 1), 0)
        let serverPort = UInt16(bigEndian: address.sin_port)
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(client, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        XCTAssertEqual(connected, 0)
        var local = sockaddr_in()
        var localLength = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &local) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = getsockname(client, $0, &localLength) }
        }
        let clientPort = UInt16(bigEndian: local.sin_port)

        let found = LocalProcessResolver.scan(serverPort: serverPort)
        let ownPath = try XCTUnwrap(found[clientPort]?.path, "the scan should see this process's own connection")
        XCTAssertEqual(found[clientPort]?.pid, getpid())
        XCTAssertEqual(ownPath, Bundle.main.executablePath.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path } ?? ownPath)
    }

    func testLaunchdSimArgumentGivesTheDevice() {
        XCTAssertEqual(LocalProcessResolver.deviceID(inPath: "/Users/me/Library/Developer/CoreSimulator/Devices/CF8FD0A4-2215-49F6-A9D0-DFF2DE85924C/data/var/run/launchd_bootstrap.plist"),
                       "CF8FD0A4-2215-49F6-A9D0-DFF2DE85924C")
        XCTAssertNil(LocalProcessResolver.deviceID(inPath: "/usr/libexec/launchd_sim"))
    }

    func testAppleTVUserAgents() {
        XCTAssertEqual(DeviceDescriptor.parse(userAgent: "Mozilla/5.0 (Apple TV; CPU OS 27_2 like Mac OS X; en-IN)"),
                       DeviceDescriptor(kind: .appleTV, os: "tvOS 27.2"))
        XCTAssertEqual(DeviceDescriptor.parse(userAgent: "MyApp/10.0 (com.example.myapp.tvos; build:7; tvOS 27.2.0) Alamofire/5.9.1"),
                       DeviceDescriptor(kind: .appleTV, os: "tvOS 27.2"))
    }

    func testIPhoneAndIPadUserAgents() {
        XCTAssertEqual(DeviceDescriptor.parse(userAgent: "Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15"),
                       DeviceDescriptor(kind: .iPhone, os: "iOS 26.1"))
        XCTAssertEqual(DeviceDescriptor.parse(userAgent: "Mozilla/5.0 (iPad; CPU OS 26_0 like Mac OS X)"),
                       DeviceDescriptor(kind: .iPad, os: "iPadOS 26.0"))
    }

    func testPlainCFNetworkAgentSaysNothing() {
        XCTAssertNil(DeviceDescriptor.parse(userAgent: "MS%20NOW/1 CFNetwork/3896.200.61 Darwin/27.2.0"))
    }

    func testAllSimulatorsParseIncludesShutDownOnes() {
        let json = #"{"devices":{"com.apple.CoreSimulator.SimRuntime.tvOS-26-0":[{"udid":"A","name":"Apple TV 4K","state":"Shutdown"},{"udid":"B","name":"Apple TV","state":"Booted"}]}}"#
        XCTAssertEqual(SimulatorManager.parse(Data(json.utf8)).map(\.udid), ["B"])
        XCTAssertEqual(Set(SimulatorManager.parse(Data(json.utf8), bootedOnly: false).map(\.udid)), ["A", "B"])
    }
}

final class AppIdentityTests: XCTestCase {
    func testNameVariantsOfOneAppShareAKey() {
        let agents = ["MyApp-tvOS/10.2.1", "MyApp tvOS", "MyApp/7 CFNetwork/3826.500.1 Darwin/25.2.0", "MyAppTVOS/3"]
        let keys = Set(agents.compactMap { AgentIdentity.parse(userAgent: $0)?.appKey })
        XCTAssertEqual(keys, ["myapp"])
        XCTAssertEqual(AgentIdentity.appKey(for: "My%20App"), AgentIdentity.appKey(for: "My App tvOS"))
        XCTAssertNotEqual(AgentIdentity.appKey(for: "MyApp"), AgentIdentity.appKey(for: "OtherApp"))
    }

    func testRolesOfHelpersAndSystemServices() {
        XCTAssertEqual(AgentIdentity.parse(userAgent: "VLBeacon/10.2.1 tvOS/27.2 (Apple TV)")?.role, .helper(.sdk))
        XCTAssertEqual(AgentIdentity.parse(userAgent: "VLBeacon/10.2.1 tvOS/27.2 (Apple TV)")?.version, "10.2.1")
        XCTAssertEqual(AgentIdentity.parse(userAgent: "AppleCoreMedia/1.0.0.22K557 (Apple TV; U; CPU OS 27_2 like Mac OS X; en_in)")?.role, .helper(.media))
        XCTAssertEqual(AgentIdentity.parse(userAgent: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148")?.role, .helper(.webView))
        XCTAssertEqual(AgentIdentity.parse(userAgent: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1")?.name, "Safari")
        XCTAssertEqual(AgentIdentity.parse(userAgent: "trustd/1.0 CFNetwork/3826 Darwin/25.2.0")?.role, .system)
        XCTAssertEqual(AgentIdentity.parse(userAgent: "com.apple.mobileassetd/1.0")?.role, .system)
        XCTAssertEqual(AgentIdentity.parse(userAgent: "MyApp-tvOS/10.2.1")?.role, .app)
    }

    func testAppNameEndingInAnOSIsNotTheOS() {
        XCTAssertEqual(DeviceDescriptor.parse(userAgent: "MyApp-tvOS/10.0")?.os, nil)
        XCTAssertEqual(DeviceDescriptor.parse(userAgent: "VLBeacon/10.2.1 tvOS/27.2 (Apple TV)")?.os, "tvOS 27.2")
    }

    func testBundleIDFromAlamofireStyleAgent() {
        let agent = AgentIdentity.parse(userAgent: "MyApp/10.0 (com.example.myapp.tvos; build:7; tvOS 27.2.0) Alamofire/5.9.1")
        XCTAssertEqual(agent?.bundleID, "com.example.myapp.tvos")
        XCTAssertNil(AgentIdentity.parse(userAgent: "AppleCoreMedia/1.0 (Apple TV; U; CPU OS 27_2 like Mac OS X; en_in)")?.bundleID)
    }
}

final class AppAttributionTests: XCTestCase {
    private let tv = "192.168.1.42"
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func add(_ attribution: inout AppAttribution, _ agent: String?, device: String? = nil, at seconds: TimeInterval = 0,
                     localApp: String? = nil, tunnel: String? = nil) -> UUID {
        let id = UUID()
        attribution.add(id: id, device: device ?? tv, date: start.addingTimeInterval(seconds), localApp: localApp,
                        tunnelAgent: tunnel.flatMap(AgentIdentity.parse(userAgent:)),
                        agent: agent.flatMap(AgentIdentity.parse(userAgent:)))
        return id
    }

    func testOneTVAppsCallsLandInOneApp() {
        var attribution = AppAttribution()
        let ids = [
            add(&attribution, "MyApp-tvOS/10.2.1", at: 0),
            add(&attribution, "MyApp tvOS", at: 1),
            add(&attribution, "MyApp/7 CFNetwork/3826.500.1 Darwin/25.2.0", at: 2),
            add(&attribution, "VLBeacon/10.2.1 tvOS/27.2 (Apple TV)", at: 3),
            add(&attribution, "AppleCoreMedia/1.0.0.22K557 (Apple TV; U; CPU OS 27_2 like Mac OS X; en_in)", at: 4),
            add(&attribution, nil, at: 5),
        ]
        XCTAssertEqual(Set(ids.compactMap { attribution.assignments[$0]?.appKey }), ["myapp"])
        XCTAssertEqual(attribution.apps["myapp"]?.displayName, "MyApp")
        XCTAssertEqual(attribution.assignments[ids[3]]?.helper, "VLBeacon SDK")
        XCTAssertEqual(attribution.apps.count, 1, "helpers are not listed as apps of their own")
    }

    func testHelperBeforeTheAppIsClaimedWhenTheAppShowsUp() {
        var attribution = AppAttribution()
        let beacon = add(&attribution, "VLBeacon/10.2.1 tvOS/27.2 (Apple TV)", at: 0)
        XCTAssertEqual(attribution.assignments[beacon]?.method, .helperAlone)
        let changed = attribution.add(id: UUID(), device: tv, date: start.addingTimeInterval(20), localApp: nil, tunnelAgent: nil,
                                      agent: AgentIdentity.parse(userAgent: "MyApp-tvOS/10.2.1"))
        XCTAssertTrue(changed.contains(beacon))
        XCTAssertEqual(attribution.assignments[beacon]?.appKey, "myapp")
        XCTAssertNil(attribution.apps["vlbeacon"], "the placeholder app goes away")
    }

    func testHelperVersionPicksTheRightAppWhenTwoAreActive() {
        var attribution = AppAttribution()
        _ = add(&attribution, "MyApp-tvOS/10.2.1", at: 0)
        _ = add(&attribution, "OtherApp/4.0", at: 10)
        let beacon = add(&attribution, "VLBeacon/10.2.1 tvOS/27.2 (Apple TV)", at: 20)
        let media = add(&attribution, "AppleCoreMedia/1.0.0.22K557 (Apple TV; U; CPU OS 27_2 like Mac OS X)", at: 21)
        XCTAssertEqual(attribution.assignments[beacon]?.appKey, "myapp", "matched by version")
        XCTAssertEqual(attribution.assignments[media]?.appKey, "otherapp", "no version to match: the most recent app")
    }

    func testHelpersStayOnTheirOwnDevice() {
        var attribution = AppAttribution()
        _ = add(&attribution, "MyApp-tvOS/10.2.1", device: "192.168.1.50")
        let media = add(&attribution, "AppleCoreMedia/1.0.0.22K557", device: tv, at: 1)
        XCTAssertEqual(attribution.assignments[media]?.appKey, "applecoremedia")
    }

    func testHelpersFarFromTheAppInTimeAreNotCredited() {
        var attribution = AppAttribution()
        _ = add(&attribution, "MyApp-tvOS/10.2.1", at: 0)
        let late = add(&attribution, "AppleCoreMedia/1.0.0.22K557", at: 60 * 60)
        XCTAssertEqual(attribution.assignments[late]?.appKey, "applecoremedia")
    }

    func testProcessNameWinsForSimulatorAndMacCalls() {
        var attribution = AppAttribution()
        let beacon = add(&attribution, "VLBeacon/10.2.1 iOS/18.0 (iPhone)", device: "simulator:ABC", localApp: "My App")
        XCTAssertEqual(attribution.assignments[beacon]?.appKey, "myapp")
        XCTAssertEqual(attribution.assignments[beacon]?.method, .process)
        XCTAssertEqual(attribution.apps["myapp"]?.displayName, "My App")
    }

    func testTunnelAgentNamesTheAppBehindAnSDKAgent() {
        var attribution = AppAttribution()
        let id = add(&attribution, "VLBeacon/10.2.1 tvOS/15.0 (Apple TV)", tunnel: "MyApp/7 CFNetwork/1240 Darwin/21.0.0")
        XCTAssertEqual(attribution.assignments[id]?.appKey, "myapp")
        XCTAssertEqual(attribution.assignments[id]?.method, .tunnel)
    }

    func testSystemServicesAreTheirOwnApps() {
        var attribution = AppAttribution()
        _ = add(&attribution, "MyApp-tvOS/10.2.1")
        let trust = add(&attribution, "trustd/1.0 CFNetwork/3826 Darwin/25.2.0", at: 1)
        XCTAssertEqual(attribution.assignments[trust]?.appKey, "trustd")
        XCTAssertEqual(attribution.apps["trustd"]?.isSystem, true)
    }

    func testConnectUserAgentIsReadFromThePreamble() {
        let preamble = "CONNECT api.example.com:443 HTTP/1.1\r\nHost: api.example.com:443\r\nUser-Agent: MyApp/7 CFNetwork/1240 Darwin/21.0.0\r\n\r\n"
        XCTAssertEqual(ConnectionRouter.header("user-agent", in: preamble), "MyApp/7 CFNetwork/1240 Darwin/21.0.0")
        XCTAssertNil(ConnectionRouter.header("User-Agent", in: "CONNECT a.com:443 HTTP/1.1\r\nHost: a.com\r\n\r\n"))
    }
}

final class AppleTVInstallerTests: XCTestCase {
    func testParsesInstalledProfiles() {
        let json = """
        {"result": {"configurationProfiles": [{"identifier": "com.networkinspector.profile", "name": "Pigeon",
          "payloadTypes": ["com.apple.security.root", "com.apple.wifi.managed"]}], "provisioningProfiles": []}}
        """
        XCTAssertEqual(AppleTVInstaller.parse(profilesJSON: Data(json.utf8)), ["com.networkinspector.profile"])
        XCTAssertEqual(AppleTVInstaller.parse(profilesJSON: Data(#"{"result": {"configurationProfiles": []}}"#.utf8)), [])
        XCTAssertNil(AppleTVInstaller.parse(profilesJSON: Data("{}".utf8)))
    }

    func testWiFiPasswordsLiveInAPrivateFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = WiFiPasswordStore(directory: directory, migrateFromKeychain: false)
        XCTAssertEqual(store.load(ssid: "Office"), "")
        store.save("secret", ssid: "Office")
        store.save("other", ssid: "Lab")
        XCTAssertEqual(WiFiPasswordStore(directory: directory, migrateFromKeychain: false).load(ssid: "Office"), "secret")
        XCTAssertEqual(store.load(ssid: "Lab"), "other")
        store.save("", ssid: "Lab")
        XCTAssertEqual(store.load(ssid: "Lab"), "")
        let permissions = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o600)
    }

    func testParsesPendingProfiles() {
        let json = """
        {"result": {"configurationProfiles": [{"identifier": "other.profile", "uuid": "U1"}],
          "partialConfigurationProfiles": [{"name": "Pigeon"}]}}
        """
        let profiles = AppleTVInstaller.parse(profileList: Data(json.utf8))
        XCTAssertEqual(profiles, [InstalledProfile(identifier: "other.profile", uuid: "U1", description: nil),
                                  InstalledProfile(identifier: ProfileBuilder.identifier, uuid: nil, description: nil, isPending: true)])
        XCTAssertEqual(AppleTVInstaller.parse(profilesJSON: Data(json.utf8)), ["other.profile"])
    }

    func testProfileStateOnTV() throws {
        let der: [UInt8] = Array("certificate".utf8)
        let settings = ProfileSettings(ssid: "Office", password: "secret", proxyHost: "192.168.1.42", proxyPort: 9090)
        let expected = try XCTUnwrap(ProfileBuilder.summary(of: ProfileBuilder.build(certificateDER: der, settings: settings)))
        XCTAssertEqual(expected.identifier, ProfileBuilder.identifier)

        let moved = ProfileSettings(ssid: "Office", password: "secret", proxyHost: "192.168.1.50", proxyPort: 9090)
        let old = try XCTUnwrap(ProfileBuilder.summary(of: ProfileBuilder.build(certificateDER: der, settings: moved)))
        XCTAssertEqual(old.uuid, expected.uuid, "The UUID comes from the certificate only")
        let otherMac = try XCTUnwrap(ProfileBuilder.summary(of: ProfileBuilder.build(certificateDER: Array("other".utf8), settings: settings)))

        let unrelated = InstalledProfile(identifier: "com.example.vpn", uuid: "X", description: nil)
        XCTAssertEqual(AppleTVInstaller.state(of: [], matching: expected), .notInstalled)
        XCTAssertEqual(AppleTVInstaller.state(of: [unrelated], matching: expected), .notInstalled)
        XCTAssertEqual(AppleTVInstaller.state(of: [unrelated, expected], matching: expected), .current)
        XCTAssertEqual(AppleTVInstaller.state(of: [old], matching: expected), .outdated)
        XCTAssertEqual(AppleTVInstaller.state(of: [otherMac], matching: expected), .otherMac)
        var pending = expected; pending.isPending = true
        XCTAssertEqual(AppleTVInstaller.state(of: [pending], matching: expected), .waiting)
        XCTAssertEqual(AppleTVInstaller.state(of: [old], matching: nil), .current, "Without a profile to compare, any Pigeon profile counts")

        // A TV profile with Wi-Fi isn't old just because the current settings leave Wi-Fi out.
        let certificateOnly = ProfileSettings(includeWiFi: false, proxyHost: "192.168.1.42", proxyPort: 9090)
        let expectedNoWiFi = try XCTUnwrap(ProfileBuilder.summary(of: ProfileBuilder.build(certificateDER: der, settings: certificateOnly)))
        XCTAssertEqual(AppleTVInstaller.state(of: [expected], matching: expectedNoWiFi), .current)
        XCTAssertEqual(AppleTVInstaller.state(of: [old], matching: expectedNoWiFi), .outdated)
        let otherNetwork = ProfileSettings(ssid: "Lab", password: "secret", proxyHost: "192.168.1.42", proxyPort: 9090)
        let onLab = try XCTUnwrap(ProfileBuilder.summary(of: ProfileBuilder.build(certificateDER: der, settings: otherNetwork)))
        XCTAssertEqual(AppleTVInstaller.state(of: [expected], matching: onLab), .outdated)

        XCTAssertEqual(ProfileBuilder.describedSettings("Installs the Pigeon certificate and joins My Wi-Fi through the proxy at 192.168.1.42:9090.").proxy, "192.168.1.42:9090")
        XCTAssertEqual(ProfileBuilder.describedSettings("Installs the Pigeon certificate and joins My Wi-Fi through the proxy at 192.168.1.42:9090.").ssid, "My Wi-Fi")
        XCTAssertEqual(ProfileBuilder.describedSettings("Installs the Pigeon certificate. Set the Wi-Fi proxy to 10.0.0.2:9090 by hand.").proxy, "10.0.0.2:9090")
    }

    func testRemovalOutcomes() {
        XCTAssertEqual(AppleTVInstaller.removalOutcome(succeeded: true, output: "Removing configuration profile:\n  Identifier: com.networkinspector.profile\n"), .removed)
        XCTAssertEqual(AppleTVInstaller.removalOutcome(succeeded: false, output: "ERROR: The configuration profile (Identifier: com.networkinspector.profile) was not found. (com.apple.dt.CoreDeviceError error 22701 (0x58AD))"), .notFound)
        XCTAssertEqual(AppleTVInstaller.removalOutcome(succeeded: false, output: "ERROR: The device is not able to fulfill the requested usage assertion requirements. (com.apple.dt.CoreDeviceError error 4016 (0xFB0))"),
                       .failed("The TV is asleep or can't be reached. Wake it with the remote and try again."))
        XCTAssertEqual(AppleTVInstaller.removalOutcome(succeeded: false, output: ""), .failed("devicectl couldn't remove the profile."))
    }

    func testPairedAppleTVsFromDevicectlJSON() {
        let json = #"""
        {"result":{"devices":[
          {"identifier":"A","deviceProperties":{"name":"Living Room","osVersionNumber":"27.2"},
           "hardwareProperties":{"platform":"tvOS","reality":"physical"},
           "connectionProperties":{"pairingState":"paired","tunnelState":"unavailable"}},
          {"identifier":"B","deviceProperties":{"name":"Office TV","osVersionNumber":"27.3"},
           "hardwareProperties":{"platform":"tvOS","reality":"physical"},
           "connectionProperties":{"pairingState":"paired","tunnelState":"disconnected"}},
          {"identifier":"C","deviceProperties":{"name":"Apple TV"},
           "hardwareProperties":{"platform":"tvOS","reality":"simulated"},
           "connectionProperties":{"pairingState":"paired"}},
          {"identifier":"D","deviceProperties":{"name":"Phone"},
           "hardwareProperties":{"platform":"iOS","reality":"physical"},
           "connectionProperties":{"pairingState":"paired","tunnelState":"connected"}},
          {"identifier":"E","deviceProperties":{"name":"Unpaired"},
           "hardwareProperties":{"platform":"tvOS","reality":"physical"},
           "connectionProperties":{"pairingState":"unpaired"}}
        ]}}
        """#
        let tvs = AppleTVInstaller.parse(devicesJSON: Data(json.utf8))
        XCTAssertEqual(tvs.map(\.name), ["Office TV", "Living Room"], "physical paired TVs only, awake first")
        XCTAssertEqual(tvs.first?.isReachable, true)
        XCTAssertEqual(tvs.last?.isReachable, false)
        XCTAssertEqual(tvs.last?.osVersion, "27.2")
    }

    func testAsleepErrorIsExplained() {
        let message = AppleTVInstaller.explain("ERROR: The device is not able to fulfill the requested usage assertion requirements. (com.apple.dt.CoreDeviceError error 4016 (0xFB0))")
        XCTAssertTrue(message.contains("asleep"))
    }

    func testValidationErrorShowsTheReasonLine() {
        let output = """
        ERROR: Profile validation failed:
               The profile has no payloads. (com.apple.dt.CoreDeviceError error 22104 (0x5658))
               ----------------------------------------
                   The operation couldn't be completed. (OSStatus error -25257.)
        """
        XCTAssertEqual(AppleTVInstaller.explain(output), "Profile validation failed: The profile has no payloads.")
        XCTAssertEqual(AppleTVInstaller.explain("ERROR: The provisioning profile CMS/PKCS#7 envelope is invalid."),
                       "The TV only takes a signed profile, and this one isn't signed.")
    }

    /// devicectl rejects unsigned profiles; signing must wrap the profile so it can be read back out.
    func testSignedProfileWrapsTheOriginal() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ca-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let authority = try CertificateAuthority(directory: directory)
        let profile = Data("<?xml version=\"1.0\"?><plist version=\"1.0\"><dict/></plist>".utf8)

        let signed = try AppleTVInstaller.sign(profile, certificate: authority.certificateURL, key: authority.keyURL)
        XCTAssertEqual(signed.first, 0x30, "a DER SEQUENCE, as CMS is")

        let file = directory.appendingPathComponent("signed.der")
        try signed.write(to: file)
        let out = directory.appendingPathComponent("content.plist")
        let verify = Process()
        verify.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        verify.arguments = ["smime", "-verify", "-noverify", "-inform", "der", "-in", file.path, "-out", out.path]
        verify.standardError = FileHandle.nullDevice
        try verify.run()
        verify.waitUntilExit()
        XCTAssertEqual(verify.terminationStatus, 0)
        XCTAssertEqual(try Data(contentsOf: out), profile)
    }
}

final class CurlParserTests: XCTestCase {
    func testChromeStyleCommand() throws {
        let command = """
        curl 'https://api.example.com/graphql?operationName=Home' \\
          -H 'accept: application/json' \\
          -H 'content-type: application/json' \\
          --data-raw '{"operationName":"Home","variables":{"id":"it'\\''s"}}' \\
          --compressed
        """
        let result = try CurlParser.parse(command)
        XCTAssertEqual(result.request.method, "POST")
        XCTAssertEqual(result.request.url, "https://api.example.com/graphql?operationName=Home")
        XCTAssertEqual(result.request.header("Content-Type"), "application/json")
        XCTAssertEqual(result.request.body, #"{"operationName":"Home","variables":{"id":"it's"}}"#)
        XCTAssertEqual(result.warnings, [])
    }

    func testOwnCopyCurlRoundTrips() throws {
        let original = ComposedRequest(method: "PUT", url: "https://api.example.com/v1/items/7?x=1",
                                       headers: [EditableField(name: "Authorization", value: "Bearer a'b")], body: "{\"a\":1}")
        let parsed = try CurlParser.parse(original.curlCommand).request
        XCTAssertEqual(parsed.method, "PUT")
        XCTAssertEqual(parsed.url, original.url)
        XCTAssertEqual(parsed.header("Authorization"), "Bearer a'b")
        XCTAssertEqual(parsed.body, original.body)
    }

    func testCapturedCallsCurlParses() throws {
        let record = HTTPRecord(clientAddress: "127.0.0.1", method: "GET", url: URL(string: "https://x.com/a?b=c")!,
                                requestHeaders: [HeaderField(name: "Accept", value: "*/*")], requestBody: Data(), graphQLOperation: nil)
        let parsed = try CurlParser.parse(record.curlCommand).request
        XCTAssertEqual(parsed.method, "GET")
        XCTAssertEqual(parsed.url, "https://x.com/a?b=c")
        XCTAssertEqual(parsed.header("Accept"), "*/*")
    }

    func testOptionsShorthandAndQuoting() throws {
        let result = try CurlParser.parse(#"curl -sSL -XDELETE -H"X-Token: a b" -u user:pass "https://x.com/a b" -A 'Agent/1'"#)
        XCTAssertEqual(result.request.method, "DELETE")
        XCTAssertEqual(result.request.header("X-Token"), "a b")
        XCTAssertEqual(result.request.header("Authorization"), "Basic " + Data("user:pass".utf8).base64EncodedString())
        XCTAssertEqual(result.request.header("User-Agent"), "Agent/1")
        XCTAssertEqual(result.request.url, "https://x.com/a b")
    }

    func testGetWithDataBuildsAQueryAndJSONFlagSetsHeaders() throws {
        let query = try CurlParser.parse("curl -G https://x.com/search -d q=swift --data-urlencode 'tag=a&b'").request
        XCTAssertEqual(query.method, "GET")
        XCTAssertEqual(query.url, "https://x.com/search?q=swift&tag=a%26b")
        XCTAssertEqual(query.body, "")

        let json = try CurlParser.parse(#"curl --json '{"a":1}' x.com/api"#).request
        XCTAssertEqual(json.method, "POST")
        XCTAssertEqual(json.url, "http://x.com/api")
        XCTAssertEqual(json.header("Accept"), "application/json")
    }

    func testDollarQuotesAndWindowsCmdCopy() throws {
        XCTAssertEqual(try CurlParser.parse("curl $'https://x.com' --data-raw $'line1\\nline2'").request.body, "line1\nline2")
        let cmd = "curl \"https://x.com/a\" ^\n  -H \"accept: ^\"json^\"\" ^\n  --data-raw \"{^\"a^\":1}\""
        let parsed = try CurlParser.parse(cmd).request
        XCTAssertEqual(parsed.header("accept"), "\"json\"")
        XCTAssertEqual(parsed.body, #"{"a":1}"#)
    }

    func testUnsupportedPartsAreWarnedAndErrorsAreClear() {
        XCTAssertEqual(try CurlParser.parse("curl -F file=@a.png https://x.com").warnings.count, 1)
        XCTAssertThrowsError(try CurlParser.parse("wget https://x.com")) { XCTAssertEqual($0 as? CurlParser.ParseError, .notCurl) }
        XCTAssertThrowsError(try CurlParser.parse("curl -H 'a: b'")) { XCTAssertEqual($0 as? CurlParser.ParseError, .missingURL) }
        XCTAssertThrowsError(try CurlParser.parse("curl 'https://x.com")) { XCTAssertEqual($0 as? CurlParser.ParseError, .unterminatedQuote) }
    }

    func testQueryRowsEditTheURL() {
        var request = ComposedRequest(url: "https://x.com/a?page=1&size=20")
        var rows = request.queryParameters
        XCTAssertEqual(rows.map(\.name), ["page", "size"])
        rows[0].value = "2"
        rows[1].isEnabled = false
        request.url = request.settingQuery(rows)
        XCTAssertEqual(request.url, "https://x.com/a?page=2")
    }
}

private struct EchoTools: MCPToolProvider {
    let tools = [MCPTool(name: "echo", description: "Echoes", inputSchema: ["type": "object"], readOnly: true)]
    func callTool(_ name: String, arguments: JSONValue) async -> MCPToolResult {
        .json(["said": arguments["text"] ?? .null])
    }
}

final class MCPProtocolTests: XCTestCase {
    private func call(_ json: String) async -> JSONValue? {
        guard let data = await MCPProtocol().handle(Data(json.utf8), provider: EchoTools()) else { return nil }
        return JSONValue.parse(data)
    }

    func testInitializeNegotiatesVersion() async {
        let known = await call(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26"}}"#)
        XCTAssertEqual(known?["result"]?["protocolVersion"], "2025-03-26")
        XCTAssertEqual(known?["result"]?["serverInfo"]?["version"], .string(MCPProtocol().version))
        XCTAssertNotNil(known?["result"]?["capabilities"]?["tools"])
        let future = await call(#"{"jsonrpc":"2.0","id":"a","method":"initialize","params":{"protocolVersion":"2099-01-01"}}"#)
        XCTAssertEqual(future?["result"]?["protocolVersion"], .string(MCPProtocol.supportedVersions[0]))
        XCTAssertEqual(future?["id"], "a")
    }

    func testNotificationsGetNoAnswer() async {
        let response = await call(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#)
        XCTAssertNil(response)
    }

    func testListAndCallTools() async {
        let list = await call(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)
        guard case .array(let tools)? = list?["result"]?["tools"] else { return XCTFail("no tools") }
        XCTAssertEqual(tools.first?["name"], "echo")
        XCTAssertEqual(tools.first?["annotations"]?["readOnlyHint"], true)

        let result = await call(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"echo","arguments":{"text":"hi"}}}"#)
        guard case .array(let content)? = result?["result"]?["content"], let text = content.first?["text"]?.string else {
            return XCTFail("no content")
        }
        XCTAssertEqual(JSONValue.parse(Data(text.utf8))?["said"], "hi")
        XCTAssertEqual(result?["result"]?["isError"], false)
    }

    func testErrors() async {
        let unknownTool = await call(#"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"nope"}}"#)
        XCTAssertEqual(unknownTool?["error"]?["code"], -32602)
        let unknownMethod = await call(#"{"jsonrpc":"2.0","id":5,"method":"resources/list"}"#)
        XCTAssertEqual(unknownMethod?["error"]?["code"], -32601)
        let garbage = await call("not json")
        XCTAssertEqual(garbage?["error"]?["code"], -32700)
    }

    func testBatchAndOrigin() async {
        let batch = await call(#"[{"jsonrpc":"2.0","id":1,"method":"ping"},{"jsonrpc":"2.0","method":"notifications/initialized"}]"#)
        guard case .array(let answers)? = batch else { return XCTFail("no batch") }
        XCTAssertEqual(answers.count, 1)
        XCTAssertTrue(MCPProtocol.isAllowedOrigin(nil))
        XCTAssertTrue(MCPProtocol.isAllowedOrigin("http://localhost:6274"))
        XCTAssertFalse(MCPProtocol.isAllowedOrigin("https://evil.example.com"))
    }
}

final class OverrideStatusTests: XCTestCase {
    /// A rule with -1 or 999 once crashed the proxy when it answered a call.
    func testOutOfRangeStatusIsSentAs500() {
        XCTAssertEqual(OverrideRule.validStatus(-1), 500)
        XCTAssertEqual(OverrideRule.validStatus(0), 500)
        XCTAssertEqual(OverrideRule.validStatus(999), 500)
        XCTAssertEqual(OverrideRule.validStatus(100), 100)
        XCTAssertEqual(OverrideRule.validStatus(503), 503)
        XCTAssertEqual(OverrideRule.validStatus(599), 599)
    }
}

final class PinTests: XCTestCase {
    func testTogglePinsAndUnpins() {
        var pins = Pins()
        pins.toggle(.host, "https://api.example.com")
        XCTAssertTrue(pins.contains(.host, "https://api.example.com"))
        XCTAssertFalse(pins.contains(.endpoint, "https://api.example.com"), "kinds are separate")
        pins.toggle(.host, "https://api.example.com")
        XCTAssertFalse(pins.contains(.host, "https://api.example.com"))
    }

    func testPinsSurviveARelaunch() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "PinTests-\(UUID())"))
        var pins = Pins()
        pins.toggle(.device, "192.168.1.42")
        pins.toggle(.app, "My App")
        pins.save(to: defaults)
        XCTAssertEqual(Pins.load(from: defaults), pins)
    }

    func testPinnedFirstKeepsOrderWithinEachPart() {
        XCTAssertEqual(["a", "b", "c", "d"].pinnedFirst { $0 == "c" || $0 == "b" }, ["b", "c", "a", "d"])
    }

    func testEndpointKeyIgnoresQueryAndSeparatesGraphQLOperations() {
        func record(_ url: String, _ method: String = "GET", operation: String? = nil) -> HTTPRecord {
            HTTPRecord(clientAddress: "127.0.0.1", method: method, url: URL(string: url)!, requestHeaders: [],
                       requestBody: Data(), graphQLOperation: operation)
        }
        XCTAssertEqual(record("https://api.x.com/v1/shows?page=1").endpointKey, record("https://api.x.com/v1/shows?page=2").endpointKey)
        XCTAssertNotEqual(record("https://api.x.com/v1/shows").endpointKey, record("https://api.x.com/v1/shows", "POST").endpointKey)
        XCTAssertNotEqual(record("https://x.com/graphql", "POST", operation: "Home").endpointKey,
                          record("https://x.com/graphql", "POST", operation: "Search").endpointKey)
    }
}

final class UpstreamTests: XCTestCase {
    /// Regression: "enable = false" keys still route through the system proxy, which loops back into us.
    func testUpstreamIgnoresTheSystemProxy() {
        XCTAssertTrue(Upstream.directConnection.isEmpty)
    }
}

/// Regression: URLSession joins repeated Set-Cookie headers with commas. Passed on as one line, clients kept
/// only the first cookie, which dropped ChatGPT's session token and Slack's device-bound cookie.
final class SetCookieSplittingTests: XCTestCase {
    func testJoinedCookiesSplitIntoOneHeaderEach() {
        let joined = "session=abc123; Path=/; HttpOnly, csrf=xyz789; Path=/; Expires=Wed, 21 Dec 2027 10:00:00 GMT, refresh=r0t4t3; Path=/; Secure; SameSite=Lax"
        XCTAssertEqual(HeaderField.splitSetCookie(joined), [
            "session=abc123; Path=/; HttpOnly",
            "csrf=xyz789; Path=/; Expires=Wed, 21 Dec 2027 10:00:00 GMT",
            "refresh=r0t4t3; Path=/; Secure; SameSite=Lax",
        ])
    }

    func testCommaInsideExpiresOrQuotesDoesNotSplit() {
        XCTAssertEqual(HeaderField.splitSetCookie("a=1; Expires=Thu, 01 Jan 1970 00:00:00 GMT"),
                       ["a=1; Expires=Thu, 01 Jan 1970 00:00:00 GMT"])
        XCTAssertEqual(HeaderField.splitSetCookie("a=\"x, y=z\"; Path=/"), ["a=\"x, y=z\"; Path=/"])
    }

    func testResponseHeadersGiveOneFieldPerCookieAndLeaveOtherHeadersAlone() throws {
        let url = try XCTUnwrap(URL(string: "https://chatgpt.com/"))
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
            "Set-Cookie": "__Secure-next-auth.session-token.0=part0; Path=/; Secure; HttpOnly, __Secure-next-auth.session-token.1=part1; Path=/; Secure; HttpOnly, oai-client-session-epoch=1; Path=/",
            "Vary": "Accept-Encoding, Origin",
        ]))
        let headers = HeaderField.responseHeaders(of: response)
        XCTAssertEqual(headers.filter { $0.name.lowercased() == "set-cookie" }.map(\.value), [
            "__Secure-next-auth.session-token.0=part0; Path=/; Secure; HttpOnly",
            "__Secure-next-auth.session-token.1=part1; Path=/; Secure; HttpOnly",
            "oai-client-session-epoch=1; Path=/",
        ])
        XCTAssertEqual(headers.filter { $0.name == "Vary" }.map(\.value), ["Accept-Encoding, Origin"])
    }
}

/// Regression: a path with a URL in its query (Google's `/ServiceLogin?continue=https://…`) was taken for a full
/// URL, lost its host, and failed with "unsupported URL".
final class TunnelURLTests: XCTestCase {
    func testPathWithURLInQueryKeepsTheTunnelHost() {
        let url = ProxyHTTPHandler.tunnelURL(uri: "/ServiceLogin?continue=https://mail.google.com/mail/&hl=en",
                                             host: "accounts.google.com", port: 443, decrypted: true)
        XCTAssertEqual(url?.absoluteString, "https://accounts.google.com/ServiceLogin?continue=https://mail.google.com/mail/&hl=en")
    }

    func testAbsoluteTargetIsUsedAsIs() {
        let url = ProxyHTTPHandler.tunnelURL(uri: "http://example.com/a?b=1", host: "example.com", port: 80, decrypted: false)
        XCTAssertEqual(url?.absoluteString, "http://example.com/a?b=1")
    }

    func testNonDefaultPortAndIPv6HostAreKept() {
        XCTAssertEqual(ProxyHTTPHandler.tunnelURL(uri: "/x", host: "api.example.com", port: 8443, decrypted: true)?.absoluteString,
                       "https://api.example.com:8443/x")
        XCTAssertEqual(ProxyHTTPHandler.tunnelURL(uri: "/x", host: "::1", port: 443, decrypted: true)?.absoluteString,
                       "https://[::1]/x")
    }
}

final class UpgradeDetectionTests: XCTestCase {
    func testWebSocketUpgradeIsDetected() {
        var head = HTTPRequestHead(version: .http1_1, method: .GET, uri: "/socket")
        head.headers.add(name: "Connection", value: "keep-alive, Upgrade")
        head.headers.add(name: "Upgrade", value: "websocket")
        XCTAssertTrue(ProxyHTTPHandler.isUpgrade(head))
    }

    func testPlainRequestIsNotAnUpgrade() {
        var head = HTTPRequestHead(version: .http1_1, method: .GET, uri: "/")
        head.headers.add(name: "Connection", value: "keep-alive")
        XCTAssertFalse(ProxyHTTPHandler.isUpgrade(head))
        head.headers.add(name: "Upgrade", value: "websocket")
        XCTAssertFalse(ProxyHTTPHandler.isUpgrade(head), "Upgrade without Connection: upgrade is not an upgrade request")
    }
}

final class LocalPagesTests: XCTestCase {
    private func pages(profileIncludesWiFi: Bool = false) -> LocalPages {
        LocalPages(
            certificateDER: [1, 2, 3],
            certificatePEM: "pem",
            profile: { Data("profile".utf8) },
            profileIncludesWiFi: { profileIncludesWiFi },
            setupIconPNG: nil
        )
    }

    func testProfileIsServedInlineSoIOSOffersToInstallIt() {
        let page = pages().response(for: "/tv")
        XCTAssertEqual(page.headers.first { $0.name == "Content-Type" }?.value, "application/x-apple-aspen-config")
        XCTAssertNil(page.headers.first { $0.name == "Content-Disposition" })
    }

    func testDetectsIPhoneBrowsersThatCannotInstallProfiles() {
        let chrome = "Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/140.0 Mobile/15E148 Safari/604.1"
        let safari = "Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1"
        XCTAssertEqual(LocalPages.nonSafariBrowser(chrome), "Chrome")
        XCTAssertNil(LocalPages.nonSafariBrowser(safari))
        XCTAssertNil(LocalPages.nonSafariBrowser(nil))
        let chromePage = String(decoding: pages().response(for: "/", userAgent: chrome).body, as: UTF8.self)
        XCTAssertTrue(chromePage.contains("Open this page in Safari"))
        XCTAssertTrue(chromePage.contains("disabled>Download profile"))
        XCTAssertFalse(chromePage.contains(#"href="/profile""#))
        let safariPage = String(decoding: pages().response(for: "/", userAgent: safari).body, as: UTF8.self)
        XCTAssertFalse(safariPage.contains("Open this page in Safari"))
        XCTAssertTrue(safariPage.contains(#"href="/profile">Download profile"#))
        XCTAssertTrue(safariPage.contains("Profile Downloaded"))
    }

    func testSetupShowsManualProxyStepOnlyWithoutWiFiPayload() {
        let manualPage = String(decoding: pages().response(for: "/iphone").body, as: UTF8.self)
        XCTAssertTrue(manualPage.contains("Wi-Fi proxy setup is manual."))
        XCTAssertTrue(manualPage.contains("Configure Wi-Fi proxy</h3>"))
        XCTAssertTrue(manualPage.contains(#"href="/cert">Download certificate only"#))
        let wifiPage = String(decoding: pages(profileIncludesWiFi: true).response(for: "/iphone").body, as: UTF8.self)
        XCTAssertTrue(wifiPage.contains("sets up the Wi-Fi proxy."))
        XCTAssertFalse(wifiPage.contains("Configure Wi-Fi proxy</h3>"))
    }
}

final class EventCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [TrafficEvent] = []

    func append(_ event: TrafficEvent) {
        lock.lock(); events.append(event); lock.unlock()
    }

    var updated: [HTTPRecord] {
        lock.lock(); defer { lock.unlock() }
        return events.compactMap { if case .updated(let record) = $0 { return record } else { return nil } }
    }
}

final class LogExportTests: XCTestCase {
    private func call(_ url: String = "https://api.example.com/v2/feed?page=1&access_token=abc", status: Int = 200,
                      body: String = #"{"items":[1,2]}"#, override: String? = nil) -> HTTPRecord {
        var record = HTTPRecord(
            startedAt: Date(timeIntervalSince1970: 1_800_000_000.25), clientAddress: "192.168.1.42", method: "POST", url: URL(string: url)!,
            requestHeaders: [HeaderField(name: "Authorization", value: "Bearer secret"), HeaderField(name: "Content-Type", value: "application/json"),
                             HeaderField(name: "Cookie", value: "sid=1; theme=dark")],
            requestBody: Data(#"{"user":"jane","password":"hunter2"}"#.utf8), graphQLOperation: nil)
        record.state = .completed
        record.statusCode = status
        record.responseHeaders = [HeaderField(name: "Content-Type", value: "application/json"),
                                  HeaderField(name: "Set-Cookie", value: "sid=xyz; Path=/; HttpOnly")]
        record.responseBody = Data(body.utf8)
        record.responseSize = record.responseBody.count
        record.duration = 0.182
        record.waitDuration = 0.150
        record.overrideName = override
        return record
    }

    private func object(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testHARHasTheRequiredFields() throws {
        let data = try LogExporter.export([call()], as: .har, options: ExportOptions(redactSecrets: false))
        let log = try XCTUnwrap(try object(data)["log"] as? [String: Any])
        XCTAssertEqual(log["version"] as? String, "1.2")
        let entry = try XCTUnwrap((log["entries"] as? [[String: Any]])?.first)
        XCTAssertEqual(entry["time"] as? Double, 182)
        let timings = try XCTUnwrap(entry["timings"] as? [String: Any])
        XCTAssertEqual(timings["wait"] as? Double, 150)
        XCTAssertEqual(timings["receive"] as? Double, 32)
        let response = try XCTUnwrap(entry["response"] as? [String: Any])
        XCTAssertEqual(response["status"] as? Int, 200)
        XCTAssertEqual(response["statusText"] as? String, "OK")
        XCTAssertEqual((response["content"] as? [String: Any])?["text"] as? String, #"{"items":[1,2]}"#)
        let request = try XCTUnwrap(entry["request"] as? [String: Any])
        XCTAssertEqual((request["queryString"] as? [[String: String]])?.first?["name"], "page")
        XCTAssertNotNil(request["postData"])
    }

    func testHARRoundTrip() throws {
        let original = call(override: "Feed fails")
        let data = try LogExporter.export([original], as: .har, options: ExportOptions(redactSecrets: false))
        let result = try LogImporter.read(data, fileName: "teammate.har")
        XCTAssertEqual(result.format, .har)
        let record = try XCTUnwrap(result.records.first)
        XCTAssertEqual(record.url, original.url)
        XCTAssertEqual(record.method, "POST")
        XCTAssertEqual(record.statusCode, 200)
        XCTAssertEqual(record.responseBody, original.responseBody)
        XCTAssertEqual(record.requestBody, original.requestBody)
        XCTAssertEqual(record.clientAddress, "file:teammate.har")
        XCTAssertEqual(record.overrideName, "Feed fails")
        XCTAssertEqual(record.duration ?? 0, 0.182, accuracy: 0.0001)
        XCTAssertEqual(record.startedAt.timeIntervalSince1970, original.startedAt.timeIntervalSince1970, accuracy: 0.001)
    }

    func testSecretsAreHiddenByDefault() throws {
        let text = String(decoding: try LogExporter.export([call()], as: .har), as: UTF8.self)
        XCTAssertFalse(text.contains("Bearer secret"))
        XCTAssertFalse(text.contains("hunter2"))
        XCTAssertFalse(text.contains("access_token=abc"))
        XCTAssertFalse(text.contains("xyz"))
        XCTAssertTrue(text.contains("sid=redacted; theme=redacted"))
        XCTAssertTrue(text.contains("sid=redacted; Path=/; HttpOnly"))
        XCTAssertTrue(text.contains("jane"), "Fields that aren't secrets stay")
        XCTAssertTrue(text.contains("page=1"))
    }

    func testBodiesCanBeLeftOut() throws {
        let data = try LogExporter.export([call()], as: .har, options: ExportOptions(includeBodies: false))
        let entry = try XCTUnwrap(((try object(data)["log"] as? [String: Any])?["entries"] as? [[String: Any]])?.first)
        let content = try XCTUnwrap((entry["response"] as? [String: Any])?["content"] as? [String: Any])
        XCTAssertNil(content["text"])
        XCTAssertEqual(content["size"] as? Int, 15, "The size of the real body is kept")
    }

    func testMockedCallsCanBeLeftOut() {
        let records = [call(), call(override: "Mock")]
        XCTAssertEqual(LogExporter.exportable(records, as: .csv, options: ExportOptions(includeMocked: false)).count, 1)
        XCTAssertEqual(LogExporter.exportable(records, as: .csv, options: ExportOptions()).count, 2)
    }

    func testCallsWithoutAnAnswerAreLeftOutOfHAR() {
        var pending = call()
        pending.state = .pending
        var tunneled = call()
        tunneled.state = .tunneled("Pinned")
        XCTAssertEqual(LogExporter.exportable([pending, tunneled, call()], as: .har, options: ExportOptions()).count, 1)
        XCTAssertEqual(LogExporter.exportable([pending, tunneled, call()], as: .pigeon, options: ExportOptions()).count, 3)
    }

    func testCharlesRoundTrip() throws {
        let original = call()
        let data = try LogExporter.export([original], as: .charles, options: ExportOptions(redactSecrets: false))
        let entries = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertEqual(entries.first?["host"] as? String, "api.example.com")
        XCTAssertEqual(entries.first?["query"] as? String, "page=1&access_token=abc")
        let result = try LogImporter.read(data, fileName: "session.chlsj")
        XCTAssertEqual(result.format, .charles)
        let record = try XCTUnwrap(result.records.first)
        XCTAssertEqual(record.url, original.url)
        XCTAssertEqual(record.statusCode, 200)
        XCTAssertEqual(record.responseBody, original.responseBody)
        XCTAssertEqual(record.waitDuration ?? 0, 0.150, accuracy: 0.0001)
    }

    func testPigeonSessionKeepsEverything() throws {
        var original = call(override: "Mock")
        original.localOrigin = .simulator(udid: "ABC", app: "MyApp")
        original.tunnelUserAgent = "MyApp/1.0"
        var failed = call()
        failed.state = .failed("Timed out")
        let data = try LogExporter.export([original, failed], as: .pigeon, options: ExportOptions(redactSecrets: false))
        let result = try LogImporter.read(data, fileName: "x.pigeon")
        XCTAssertEqual(result.format, .pigeon)
        let record = try XCTUnwrap(result.records.first)
        XCTAssertEqual(record.id, original.id)
        XCTAssertEqual(record.localOrigin, original.localOrigin)
        XCTAssertEqual(record.clientAddress, "192.168.1.42")
        XCTAssertEqual(record.tunnelUserAgent, "MyApp/1.0")
        XCTAssertEqual(record.overrideName, "Mock")
        XCTAssertEqual(record.waitDuration, original.waitDuration)
        XCTAssertEqual(result.records.last?.state, .failed("Timed out"))
    }

    func testCSVQuotesFieldsWithCommas() throws {
        var record = call("https://api.example.com/search?q=a,b")
        record.overrideName = #"Say "hi""#
        let text = String(decoding: try LogExporter.export([record], as: .csv, options: ExportOptions(redactSecrets: false)), as: UTF8.self)
        let lines = text.components(separatedBy: "\r\n")
        XCTAssertTrue(lines[0].hasPrefix("Started,Device,App,Method,Status,URL"))
        XCTAssertTrue(lines[1].contains(#""https://api.example.com/search?q=a,b""#))
        XCTAssertTrue(lines[1].contains(#""Say ""hi""""#))
    }

    func testPostmanCollectionGroupsByHost() throws {
        let data = try LogExporter.export([call(), call("https://cdn.example.com/a")], as: .postman, title: "My log")
        let collection = try object(data)
        XCTAssertEqual((collection["info"] as? [String: Any])?["schema"] as? String,
                       "https://schema.getpostman.com/json/collection/v2.1.0/collection.json")
        let folders = try XCTUnwrap(collection["item"] as? [[String: Any]])
        XCTAssertEqual(folders.map { $0["name"] as? String }, ["api.example.com", "cdn.example.com"])
        let request = try XCTUnwrap(((folders[0]["item"] as? [[String: Any]])?.first)?["request"] as? [String: Any])
        XCTAssertEqual(request["method"] as? String, "POST")
        XCTAssertEqual((request["body"] as? [String: Any])?["mode"] as? String, "raw")
    }

    func testCurlScriptHasOneCommandPerCall() throws {
        let text = String(decoding: try LogExporter.export([call(), call()], as: .curl), as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("#!/bin/sh"))
        XCTAssertEqual(text.components(separatedBy: "\ncurl -X POST").count, 3)
        XCTAssertFalse(text.contains("Bearer secret"))
    }

    func testCharlesBinarySessionExplainsWhatToDo() {
        XCTAssertThrowsError(try LogImporter.read(Data([0, 1, 2]), fileName: "old.chls")) { error in
            XCTAssertTrue(error.localizedDescription.contains("Export Session"))
        }
    }

    func testUnknownFileIsRefused() {
        XCTAssertThrowsError(try LogImporter.read(Data(#"{"hello":1}"#.utf8), fileName: "x.json"))
    }

    func testHARFromAnotherToolReads() throws {
        let har = #"""
        {"log":{"version":"1.2","creator":{"name":"WebInspector","version":"537.36"},"entries":[
          {"startedDateTime":"2026-12-16T10:43:01.123Z","time":95.5,
           "request":{"method":"GET","url":"https://api.example.com/v1/me","httpVersion":"h2","headers":[{"name":":authority","value":"api.example.com"},{"name":"accept","value":"*/*"}],"queryString":[],"cookies":[],"headersSize":-1,"bodySize":0},
           "response":{"status":404,"statusText":"","httpVersion":"h2","headers":[],"cookies":[],"content":{"size":9,"mimeType":"text/plain","text":"Tm90IGZvdW5k","encoding":"base64"},"redirectURL":"","headersSize":-1,"bodySize":-1},
           "cache":{},"timings":{"blocked":1,"dns":-1,"connect":-1,"send":0.5,"wait":80,"receive":14}},
          {"startedDateTime":"2026-12-16T10:43:02Z","time":0,"request":{"method":"GET","url":"not a url"},"response":{}}
        ]}}
        """#
        let result = try LogImporter.read(Data(har.utf8), fileName: "chrome.har")
        XCTAssertEqual(result.records.count, 1)
        XCTAssertEqual(result.skipped, 1)
        let record = try XCTUnwrap(result.records.first)
        XCTAssertEqual(record.statusCode, 404)
        XCTAssertEqual(String(decoding: record.responseBody, as: UTF8.self), "Not found")
        XCTAssertEqual(record.requestHeaders.map(\.name), ["accept"], "HTTP/2 pseudo-headers are dropped")
        XCTAssertEqual(record.waitDuration ?? 0, 0.0815, accuracy: 0.0001)
    }
}

final class TrafficQueryTests: XCTestCase {
    private func call(_ url: String, method: String = "GET", status: Int? = 200, duration: TimeInterval = 0.1) -> HTTPRecord {
        var record = HTTPRecord(clientAddress: "1.2.3.4", method: method, url: URL(string: url)!, requestHeaders: [],
                                requestBody: Data(), graphQLOperation: nil)
        if let status { record.state = .completed; record.statusCode = status }
        record.duration = duration
        return record
    }

    func testPlainWordsMatchTheURL() {
        XCTAssertTrue(TrafficQuery("feed").matches(call("https://api.example.com/v2/feed")))
        XCTAssertFalse(TrafficQuery("profile").matches(call("https://api.example.com/v2/feed")))
        XCTAssertTrue(TrafficQuery("").matches(call("https://a.example.com/")))
    }

    func testStatusTerms() {
        let notFound = call("https://a.example.com/", status: 404)
        XCTAssertTrue(TrafficQuery("status:4xx").matches(notFound))
        XCTAssertTrue(TrafficQuery("status:404").matches(notFound))
        XCTAssertTrue(TrafficQuery("status:>=400").matches(notFound))
        XCTAssertFalse(TrafficQuery("status:>404").matches(notFound))
        XCTAssertTrue(TrafficQuery("status:400-499").matches(notFound))
        XCTAssertFalse(TrafficQuery("status:5xx").matches(notFound))
    }

    func testFieldsFlagsAndNegation() {
        let post = call("https://api.example.com/graphql", method: "POST", status: 500, duration: 1.4)
        XCTAssertTrue(TrafficQuery("method:post host:api is:failed time>500").matches(post))
        XCTAssertTrue(TrafficQuery("is:slow").matches(post))
        XCTAssertFalse(TrafficQuery("-host:api").matches(post))
        XCTAssertFalse(TrafficQuery("time<1s").matches(post))
        XCTAssertTrue(TrafficQuery("app:MyApp").matches(post, app: "MyApp TV"))
        XCTAssertFalse(TrafficQuery("is:mocked").matches(post))
    }

    func testURLsStayPlainText() {
        let query = TrafficQuery("https://api.example.com")
        XCTAssertEqual(query.clauses.first?.term, .text("https://api.example.com"))
        XCTAssertTrue(query.matches(call("https://api.example.com/x")))
    }

    func testUnknownFlagIsReported() {
        XCTAssertEqual(TrafficQuery("is:weird feed").problems, ["is:weird"])
    }
}

final class JSONTreeTests: XCTestCase {
    func testTreeShowsKeysValuesAndCounts() {
        let content = BodyContent(data: Data(#"{"b":[1,"x"],"a":{"ok":true,"none":null}}"#.utf8), contentType: "application/json")
        XCTAssertEqual(content.availableFormats.first, .tree)
        let tree = content.jsonTree
        XCTAssertEqual(tree.map(\.key), ["a", "b"])
        XCTAssertEqual(tree[0].value, "{ 2 fields }")
        XCTAssertEqual(tree[0].children?.map(\.value), ["null", "true"])
        XCTAssertEqual(tree[1].children?.map(\.path), ["b[0]", "b[1]"])
        XCTAssertEqual(tree[1].children?[1].value, "\"x\"")
        XCTAssertEqual(tree[1].children?[0].kind, .number)
    }
}

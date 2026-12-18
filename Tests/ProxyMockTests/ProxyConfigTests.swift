import XCTest
@testable import ProxyMock

final class ProxyConfigTests: XCTestCase {
    func testTrafficIsProcessedWhenThereIsNoAllowList() {
        let config = ProxyConfig(
            mockRules: [],
            mapLocalRules: [],
            mapRemoteRules: [],
            breakpointRules: [],
            throttleLatencyMs: 0,
            isThrottleEnabled: false,
            domainFilterRules: []
        )

        XCTAssertEqual(config.filterAction(for: "retail-site2.abbank.vn:443"), .process)
    }

    func testAllowListMatchesHostWithPortAndHTTPFormatting() {
        let config = ProxyConfig(
            mockRules: [],
            mapLocalRules: [],
            mapRemoteRules: [],
            breakpointRules: [],
            throttleLatencyMs: 0,
            isThrottleEnabled: false,
            domainFilterRules: [
                DomainFilterRule(domain: "retail-site2.abbank.vn:443", listType: .allow)
            ]
        )

        XCTAssertEqual(config.filterAction(for: "retail-site2.abbank.vn:443"), .process)
        XCTAssertEqual(config.filterAction(for: "https://retail-site2.abbank.vn:443/api/config"), .process)
    }

    func testNonAllowListedHostStillPassesThroughWhenAllowListIsConfigured() {
        let config = ProxyConfig(
            mockRules: [],
            mapLocalRules: [],
            mapRemoteRules: [],
            breakpointRules: [],
            throttleLatencyMs: 0,
            isThrottleEnabled: false,
            domainFilterRules: [
                DomainFilterRule(domain: "api.example.com", listType: .allow)
            ]
        )

        XCTAssertEqual(config.filterAction(for: "other.example.com:443"), .passthrough)
    }
}

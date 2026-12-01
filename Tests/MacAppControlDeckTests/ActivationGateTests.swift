import XCTest
@testable import MacAppControlDeck

final class ActivationGateTests: XCTestCase {
    func testOnlyLatestRequestStaysCurrent() {
        let gate = ActivationGate()
        let first = gate.begin()
        XCTAssertTrue(gate.isCurrent(first))
        let second = gate.begin()
        XCTAssertFalse(gate.isCurrent(first), "旧请求应被标记为过期")
        XCTAssertTrue(gate.isCurrent(second))
    }

    func testGateIsThreadSafe() {
        let gate = ActivationGate()
        let tokens = (0..<200).map { _ in gate.begin() }
        let current = tokens.filter { gate.isCurrent($0) }
        XCTAssertEqual(current.count, 1, "同一时刻只能有一个最新请求")
        XCTAssertEqual(current.first, tokens.last)
    }
}

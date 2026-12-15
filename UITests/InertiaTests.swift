import XCTest

final class InertiaTests: XCTestCase {
    private func dragDistance(velocity: XCUIGestureVelocity) -> Double {
        let app = XCUIApplication()
        app.launch()
        let label = app.staticTexts["debugTime"]
        XCTAssertTrue(label.waitForExistence(timeout: 20))
        let win = app.windows.firstMatch
        let from = win.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25))
        let to = win.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.6))
        Thread.sleep(forTimeInterval: 2)       // lascia finire l'avvio
        let before = Double(label.label.split(separator: " ")[2]) ?? -1
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: velocity, thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 3)
        let parts = label.label.split(separator: " ")
        let t = Double(parts[0]) ?? -1
        print("INERZIA fotogramma più lento: prima \(before) s, dopo \(parts[2]) s")
        app.terminate()
        return t
    }

    func testFlickKeepsScrolling() throws {
        let slow = dragDistance(velocity: .slow)
        let fast = dragDistance(velocity: .fast)
        print("INERZIA lento=\(slow) lanciato=\(fast)")
        XCTAssertGreaterThan(fast, slow + 1, "il lancio deve proseguire oltre il dito")
    }
}

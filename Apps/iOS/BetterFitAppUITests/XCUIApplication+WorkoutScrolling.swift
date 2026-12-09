import XCTest

extension XCUIApplication {
    enum ScrollDirection {
        case earlier, later
    }

    func scrollInWorkout(
        to element: XCUIElement,
        toward direction: ScrollDirection = .later,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let picker = segmentedControls["session-page-picker"]
        let dock = buttons["session-primary-action"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(dock.waitForExistence(timeout: 5), file: file, line: line)
        scrollForTap(element, below: picker.frame.maxY, above: dock.frame.minY,
                     toward: direction, file: file, line: line)
    }

    // A row can report as hittable while its tap point is behind fixed chrome.
    func scrollForTap(
        _ element: XCUIElement,
        below top: CGFloat,
        above bottom: CGFloat,
        toward direction: ScrollDirection = .later,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let visibleHeight = bottom - top
        let screen = frame
        let upperY = (top + visibleHeight * 0.24 - screen.minY) / screen.height
        let lowerY = (bottom - visibleHeight * 0.24 - screen.minY) / screen.height
        let upper = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: upperY))
        let lower = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: lowerY))

        for _ in 0..<10 {
            let position = element.exists ? element.frame.midY : nil
            if let position, position > top + 8, position < bottom - 8, element.isHittable { return }

            let searchDirection = position.map { $0 < top + 8 ? ScrollDirection.earlier : .later } ?? direction
            let start = searchDirection == .earlier ? upper : lower
            let end = searchDirection == .earlier ? lower : upper
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
        }

        XCTFail("Could not scroll \(element) between the workout controls", file: file, line: line)
    }
}

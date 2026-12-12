// Copyright (c) 2026 Hanlin contributors. Licensed under the MIT License.

import XCTest
@testable import SwiftStreamingMarkdown

final class MotionLabWordProgressTests: XCTestCase {
  func testOriginalQuinticCurveIsBoundedAndMonotonic() {
    XCTAssertEqual(motionLabWordProgress(-1), 0)
    XCTAssertEqual(motionLabWordProgress(0), 0)
    XCTAssertEqual(motionLabWordProgress(0.5), 0.5, accuracy: 0.000001)
    XCTAssertEqual(motionLabWordProgress(1), 1)
    XCTAssertEqual(motionLabWordProgress(2), 1)
    let samples = (0...100).map { motionLabWordProgress(Double($0) / 100) }
    XCTAssertTrue(zip(samples, samples.dropFirst()).allSatisfy { $0 <= $1 })
  }
}

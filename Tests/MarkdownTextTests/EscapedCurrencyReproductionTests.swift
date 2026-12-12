//
//  Copyright (c) Microsoft Corporation. All rights reserved.
//  Licensed under the MIT License. See LICENSE in the project root for license information.
//

import XCTest
@testable import SwiftStreamingMarkdown

final class EscapedCurrencyReproductionTests: XCTestCase {
  func testEscapedCurrencyDoesNotHideFollowingFormula() {
    let input = #"Price \$10 ($x^2$). שלום"#
    let expected = #"Price \$10 (`\#(LaTexPreProcessorImpl.inlineCodePrefix)x^2\#(LaTexPreProcessorImpl.inlineCodeSuffix)`). שלום"#
    XCTAssertEqual(LaTexPreProcessorImpl().process(input: input), expected)
  }
}

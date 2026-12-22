//
//  Copyright (c) Microsoft Corporation. All rights reserved.
//  Licensed under the MIT License. See LICENSE in the project root for license information.
//

import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
import UniformTypeIdentifiers

struct LatexAttachmentData: Codable, Equatable {
  let latex: String
  let fontSize: CGFloat
  let lightTextColor: String
  let darkTextColor: String
}

final class LatexAttachment: NSTextAttachment, ParsedTextAttachment {
  let formula: LatexAttachmentData

  init?(formula: LatexAttachmentData) {
    guard let payload = try? JSONEncoder().encode(formula) else { return nil }
    self.formula = formula
    super.init(data: payload, ofType: UTType.data.identifier)
  }

  required init?(coder: NSCoder) { return nil }

  func looksSame(as other: NSTextAttachment) -> Bool {
    (other as? LatexAttachment)?.formula == formula
  }
}

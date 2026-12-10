// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

// Plain-Swift helpers for what `CharacterSet` and `Character.isNumber` did, so that the portable core stays inside what Skip's
// transpiler supports. Public: a host's Kotlin may use them too.

public func isDigit(_ character: Character?) -> Bool {
    guard let character else { return false }
    return "0123456789".contains(character)
}

public func trimmedSpaces(_ text: String) -> String { trimmed(text, newlines: false) }

public func trimmedWhitespace(_ text: String) -> String { trimmed(text, newlines: true) }

private func trimmed(_ text: String, newlines: Bool) -> String {
    func isSpace(_ c: Character) -> Bool { c == " " || c == "\t" || (newlines && (c == "\n" || c == "\r")) }
    var start = text.startIndex
    var end = text.endIndex
    while start < end && isSpace(text[start]) { start = text.index(after: start) }
    while end > start && isSpace(text[text.index(before: end)]) { end = text.index(before: end) }
    return String(text[start..<end])
}

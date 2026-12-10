// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

import Foundation

/// The display options of a module as one value: the choices a reader makes about what to show (Strong's
/// numbers, notes, headings, red letter and so on). Where a host keeps them is its own business, and so is
/// handing them to the library that parses and presents its text (0.4.0).
public struct ScriptureDisplayOptions: Equatable, Sendable {
    public var strongs = false
    public var morph = false
    public var crossReferences = false
    public var footnotes = false
    public var headings = false
    public var redLetter = false
    public var versePerLine = false
    public var greekAccents = false
    public var hebrewPoints = false
    public var hebrewCantillation = false
    public var glosses = false

    public init() {}
}

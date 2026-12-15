// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import ScriptureViewer

/// The tests' chapters, as eBiblia's text JSON (Fixtures/README.md). `chapter()` is a small invented chapter in OSIS with one of
/// everything the styler and the view must handle: verse numbers, a Strong's marker, italic, a footnote, red letter, a
/// morphology marker, a character outside the Basic Multilingual Plane, a poetry line, nested bold and italic, small text and a link.
/// No module text (plan D24).
enum ChapterFixture {

	static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")

	/// A fixture by its name ("psalm23_titles").
	static func named(_ name: String) -> EbScriptureText {
		do {
			return try EbScriptureText(json: Data(contentsOf: folder.appendingPathComponent(name + ".json")))
		} catch {
			fatalError("the fixture \(name) cannot be read: \(error)")
		}
	}

	/// The invented chapter, with Strong's numbers, morphology, notes and red letter shown.
	static func chapter() -> EbScriptureText {
		named("chapter_basic")
	}
}

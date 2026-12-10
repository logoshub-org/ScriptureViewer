// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

#if canImport(UIKit)
import UIKit
import XCTest
import ScriptureText
@testable import ScriptureViewer

/// Phase 3b exit: the attribute dump of the styled fixture matches its golden
/// file, and the semantic → visual mapping holds (legacy CSS contract).
final class ScriptureTextStylerTests: XCTestCase {

	private static let fixturesDirectory = URL(fileURLWithPath: #filePath)
		.deletingLastPathComponent()
		.appendingPathComponent("Fixtures")

	private func styledFixture(theme: ScriptureTextTheme) throws -> (ScriptureText, NSAttributedString) {
		let model = ChapterFixture.chapter()
		return (model, ScriptureTextStyler().attributedString(for: model, theme: theme))
	}

	func testDayThemeDumpMatchesGolden() throws {
		let (_, styled) = try styledFixture(theme: ScriptureTextTheme())
		let dump = Self.dump(styled)
		let goldenURL = Self.fixturesDirectory.appendingPathComponent("chapter_basic.attributes.golden.txt")
		if ProcessInfo.processInfo.environment["RECORD_GOLDEN"] == "1" {
			try FileManager.default.createDirectory(at: Self.fixturesDirectory, withIntermediateDirectories: true)
			try dump.write(to: goldenURL, atomically: true, encoding: .utf8)
		}
		XCTAssertEqual(dump, try String(contentsOf: goldenURL, encoding: .utf8))
	}

	func testLegacyCSSContractHolds() throws {
		let theme = ScriptureTextTheme()   // day, Helvetica Neue 14, iPhone
		let (model, styled) = try styledFixture(theme: theme)

		// Verse 2's whole range carries scriptureVerse for tracking…
		let v2 = model.verses[1]
		var attrs = styled.attributes(at: v2.start + 5, effectiveRange: nil)
		XCTAssertEqual(attrs[ScriptureTextStyler.scriptureVerse] as? Int, 2)

		// …and its number marker is 70% superscript in the text colour.
		attrs = styled.attributes(at: v2.start, effectiveRange: nil)
		XCTAssertEqual((attrs[.font] as? UIFont)?.pointSize, theme.superscriptFontSize)
		XCTAssertEqual(attrs[.baselineOffset] as? CGFloat, theme.superscriptBaselineOffset)
		XCTAssertEqual(attrs[.foregroundColor] as? UIColor, theme.textColor)

		// Strong's marker: gray, italic, superscript, with its key payload.
		let strongs = model.spans.first { if case .strongs = $0.attribute { return true }; return false }!
		attrs = styled.attributes(at: strongs.start, effectiveRange: nil)
		XCTAssertEqual(attrs[ScriptureTextStyler.scriptureStrongs] as? String, "strong:H7225", "a leading zero is not part of the number (D268)")
		XCTAssertEqual(attrs[.foregroundColor] as? UIColor, theme.markerColor)
		let strongsFont = try XCTUnwrap(attrs[.font] as? UIFont)
		XCTAssertTrue(strongsFont.fontDescriptor.symbolicTraits.contains(.traitItalic))

		// Red letter.
		let red = model.spans.first { $0.attribute == .redLetter }!
		attrs = styled.attributes(at: red.start, effectiveRange: nil)
		XCTAssertEqual(attrs[.foregroundColor] as? UIColor, theme.redLetterColor)

		// Misnesting repair: "both" ends up bold AND italic.
		let both = model.spans.first { $0.attribute == .bold }!
		let bothFont = try XCTUnwrap(
			styled.attributes(at: both.start + 4, effectiveRange: nil)[.font] as? UIFont)
		XCTAssertTrue(bothFont.fontDescriptor.symbolicTraits.contains(.traitBold))
		XCTAssertTrue(bothFont.fontDescriptor.symbolicTraits.contains(.traitItalic))

		// Link: fuchsia, scriptureLink carries the target (not .link, which would make UITextView open it).
		let link = model.spans.first { if case .link = $0.attribute { return true }; return false }!
		attrs = styled.attributes(at: link.start, effectiveRange: nil)
		XCTAssertEqual(attrs[ScriptureTextStyler.scriptureLink] as? String, "osis:John.3.16")
		XCTAssertNil(attrs[.link])
		XCTAssertEqual(attrs[.foregroundColor] as? UIColor, theme.linkColor)

		// A q1 poetry line: indented 1em, and wrapped lines flush with its first line.
		let poetry = model.spans.first { $0.attribute == .block(.q1) }!
		let para = try XCTUnwrap(
			styled.attributes(at: poetry.start, effectiveRange: nil)[.paragraphStyle] as? NSParagraphStyle)
		XCTAssertEqual(para.firstLineHeadIndent, theme.fontSize)
		XCTAssertEqual(para.headIndent, theme.fontSize)
	}

	func testNightModeFlipsTheColours() throws {
		let (model, styled) = try styledFixture(theme: ScriptureTextTheme(nightMode: true))
		let attrs = styled.attributes(at: model.verses[0].start + 3, effectiveRange: nil)
		XCTAssertEqual(attrs[.foregroundColor] as? UIColor, .white)
	}

	/// A sepia or grey page (0.2.8): its own text and page colours by day; night mode keeps white on black whatever the page.
	func testASepiaOrGreyPageColoursTheTextAndNightIgnoresIt() throws {
		for page in [ScriptureViewerPage.sepia, .grey] {
			let theme = ScriptureTextTheme(ScriptureViewerTheme(page: page))
			XCTAssertEqual(theme.backgroundColor, ScriptureTextTheme.colour(fromHex: page.backgroundHex))
			let (model, styled) = try styledFixture(theme: theme)
			let attrs = styled.attributes(at: model.verses[0].start + 3, effectiveRange: nil)
			XCTAssertEqual(attrs[.foregroundColor] as? UIColor, ScriptureTextTheme.colour(fromHex: page.textHex), "\(page)")
			let night = ScriptureTextTheme(ScriptureViewerTheme(nightMode: true, page: page))
			XCTAssertEqual(night.backgroundColor, .black)
			XCTAssertEqual(night.textColor, .white)
			XCTAssertEqual(night.redLetterColor, ScriptureTextTheme(nightMode: true).redLetterColor)
		}
		let white = ScriptureTextTheme(ScriptureViewerTheme(page: .white))
		XCTAssertEqual(white.textColor, .black, "the white page is as it always was")
		XCTAssertEqual(white.markerColor, .gray)
	}

	/// Every colour on a sepia or grey page reads at least as well as on white (WCAG contrast): the text by far, the red letters, the
	/// markers and the links no worse than they always have.
	func testEachPagesColoursReadAtLeastAsWellAsOnWhite() {
		func luminance(_ colour: UIColor) -> Double {
			var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
			colour.getRed(&r, green: &g, blue: &b, alpha: &a)
			func linear(_ c: CGFloat) -> Double { let c = Double(c); return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
			return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
		}
		func contrast(_ one: UIColor, _ other: UIColor) -> Double {
			let (l1, l2) = (luminance(one), luminance(other))
			return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
		}
		let white = ScriptureTextTheme()
		for page in [ScriptureViewerPage.sepia, .grey] {
			let theme = ScriptureTextTheme(ScriptureViewerTheme(page: page))
			XCTAssertGreaterThanOrEqual(contrast(theme.textColor, theme.backgroundColor), 7, "\(page): the text")
			for (role, colour, onWhite) in [("red letters", theme.redLetterColor, white.redLetterColor), ("markers", theme.markerColor, white.markerColor),
			                                ("links", theme.linkColor, white.linkColor)] {
				XCTAssertGreaterThanOrEqual(contrast(colour, theme.backgroundColor), contrast(onWhite, white.backgroundColor) - 0.01, "\(page): \(role)")
			}
		}
	}

	// MARK: Attribute dump

	private static func dump(_ text: NSAttributedString) -> String {
		var lines: [String] = []
		text.enumerateAttributes(in: NSRange(location: 0, length: text.length), options: []) { attrs, range, _ in
			let snippet = (text.string as NSString).substring(with: range)
				.replacingOccurrences(of: "\n", with: "⏎")
			var parts: [String] = []
			for (key, value) in attrs.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
				parts.append("\(key.rawValue)=\(describe(value))")
			}
			lines.append("\(range.location)+\(range.length) [\(snippet)] \(parts.joined(separator: " "))")
		}
		return lines.joined(separator: "\n") + "\n"
	}

	private static func describe(_ value: Any) -> String {
		switch value {
		case let font as UIFont:
			let traits = font.fontDescriptor.symbolicTraits
			let suffix = (traits.contains(.traitBold) ? "B" : "") + (traits.contains(.traitItalic) ? "I" : "")
			return "\(font.fontName)@\(font.pointSize)\(suffix.isEmpty ? "" : "+" + suffix)"
		case let color as UIColor:
			var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
			color.getRed(&r, green: &g, blue: &b, alpha: &a)
			return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
		case let style as NSParagraphStyle:
			return "para(lh:\(String(format: "%.2f", style.minimumLineHeight)),head:\(style.headIndent),first:\(style.firstLineHeadIndent))"
		case let url as URL:
			return url.absoluteString
		default:
			return String(describing: value)
		}
	}
}

extension ScriptureTextStylerTests {
	/// Chapter and psalm titles from raw OSIS are styled by role: the chapter's title bold, as the legacy web view showed it;
	/// the psalm's title italic (0.5.0: it is the psalm's own text, not a heading).
	func testRawOSISTitlesAreStyledByRole() {
		// <title type="chapter">PSALM 23.</title><title type="psalm" canonical="true">A Psalm of David.</title> before verse 1
		let model = ChapterFixture.encoded("psalm23_titles")
		let styled = ScriptureTextStyler().attributedString(for: model, theme: ScriptureTextTheme())
		for (needle, label, trait) in [("PSALM 23.", "chapter title", UIFontDescriptor.SymbolicTraits.traitBold),
		                               ("A Psalm of David.", "psalm title", .traitItalic)] {
			let at = (styled.string as NSString).range(of: needle).location
			XCTAssertNotEqual(at, NSNotFound, label)
			let font = styled.attribute(.font, at: at, effectiveRange: nil) as? UIFont
			XCTAssertTrue(font?.fontDescriptor.symbolicTraits.contains(trait) == true, "\(label): \(String(describing: font))")
		}
	}
}

extension ScriptureTextStylerTests {
	/// The legacy CSS says `line-height: 1.4`: 1.4 times the font size, not 1.4 times the
	/// font's own (taller) line height.
	func testBodyLineHeightIsTheCSSMultipleOfTheFontSize() {
		let phone = ScriptureTextTheme(fontSize: 20)
		XCTAssertEqual(phone.baseParagraphStyle().minimumLineHeight, 28, accuracy: 0.01)
		XCTAssertEqual(phone.baseParagraphStyle().lineHeightMultiple, 0, "UIKit's own multiple is not used")
		XCTAssertEqual(ScriptureTextTheme(fontSize: 20, isPad: true).baseParagraphStyle().minimumLineHeight, 32, accuracy: 0.01)
	}

	/// Psalm 119's "א ALEPH." starts with a Hebrew letter; a left-to-right Bible still sets it left to right (owner, 2026-11-03).
	func testParagraphDirectionFollowsTheModuleNotTheFirstLetter() {
		XCTAssertEqual(ScriptureTextTheme().baseParagraphStyle().baseWritingDirection, .leftToRight)
		XCTAssertEqual(ScriptureTextTheme(rightToLeft: true).baseParagraphStyle().baseWritingDirection, .rightToLeft)
	}
}

extension ScriptureTextStylerTests {
	/// With `lexicalLinks`, a word that carries a Strong's number or a morphology code is marked for the viewer's own underline in the
	/// marker colour, not the system's; a word without lexical data, and every word without `lexicalLinks`, is not (plan D269, 0.3.1).
	func testLexicalLinksUnderlineTaggedWordsQuietly() {
		// In the <w lemma="strong:H7225">beginning</w> God <w morph="robinson:N-NSF">created</w>.
		let model = ChapterFixture.encoded("lexical_words")
		let linked = ScriptureTextStyler().attributedString(for: model, theme: ScriptureTextTheme(lexicalLinks: true))
		let plain = ScriptureTextStyler().attributedString(for: model, theme: ScriptureTextTheme())
		let text = linked.string as NSString
		for word in ["beginning", "created"] {
			let at = text.range(of: word).location
			XCTAssertEqual(linked.attribute(ScriptureTextStyler.linkUnderline, at: at, effectiveRange: nil) as? UIColor,
			               ScriptureTextTheme().markerColor, word)
			XCTAssertNil(linked.attribute(.underlineStyle, at: at, effectiveRange: nil), "\(word): not the system's underline")
			XCTAssertNil(plain.attribute(ScriptureTextStyler.linkUnderline, at: at, effectiveRange: nil), "\(word) without lexicalLinks")
		}
		XCTAssertNil(linked.attribute(ScriptureTextStyler.linkUnderline, at: text.range(of: "God").location, effectiveRange: nil),
		             "an untagged word")
	}

	/// The underline stops short of each end of its word, so two linked words a space apart have two lines with a clear gap: a tenth
	/// of the font size at each end, never more than a fifth of the word's width (0.3.1).
	func testALinkUnderlineStopsShortOfEachEndOfItsWord() {
		// In the <w lemma="strong:H7225">beginning</w> <w lemma="strong:H430">God</w>.
		let model = ChapterFixture.encoded("lexical_two_words")
		let linked = ScriptureTextStyler().attributedString(for: model, theme: ScriptureTextTheme(lexicalLinks: true))
		let text = linked.string as NSString
		let beginning = text.range(of: "beginning"), god = text.range(of: "God")
		// ten points a character, so the edges are easy to follow
		let segments = LinkUnderline.segments(in: linked, range: NSRange(location: 0, length: linked.length), baseline: 20) {
			CGFloat($0 * 10)
		}
		XCTAssertEqual(segments.count, 2, "one line for each linked word")
		guard segments.count == 2 else { return }
		let size = (linked.attribute(.font, at: beginning.location, effectiveRange: nil) as? UIFont)?.pointSize ?? 17
		let inset = LinkUnderline.inset(width: CGFloat(beginning.length * 10), fontSize: size)
		XCTAssertGreaterThan(inset, 0)
		XCTAssertEqual(segments[0].rect.minX, CGFloat(beginning.location * 10) + inset, accuracy: 0.001)
		XCTAssertEqual(segments[0].rect.maxX, CGFloat(NSMaxRange(beginning) * 10) - inset, accuracy: 0.001)
		XCTAssertGreaterThan(segments[1].rect.minX - segments[0].rect.maxX, 10, "the gap is wider than the space between the words")
		XCTAssertEqual(segments[1].rect.maxX, CGFloat(NSMaxRange(god) * 10) - LinkUnderline.inset(width: 30, fontSize: size), accuracy: 0.001)
		XCTAssertGreaterThan(segments[0].rect.minY, 20, "below the baseline")
		XCTAssertEqual(segments[0].colour, ScriptureTextTheme().markerColor)
		// a one-letter word keeps most of its line
		XCTAssertEqual(LinkUnderline.inset(width: 8, fontSize: 40), 1.6, accuracy: 0.001)
	}
}
extension ScriptureTextStylerTests {
	/// USFM 3's roles, superscript and ruby (0.5.0), from an invented USFM chapter the library parsed: the roles take the classic
	/// sheet's look, superscript is raised and smaller in the text's own colour, and a ruby base carries its gloss, drawn over it, with
	/// room made above its paragraph's lines; its own look is unchanged.
	func testUSFMRolesSuperscriptAndRuby() throws {
		let model = ChapterFixture.encoded("usfm_roles")
		let theme = ScriptureTextTheme()
		let styled = ScriptureTextStyler().attributedString(for: model, theme: theme)
		let text = styled.string as NSString
		func paragraph(_ needle: String) -> NSParagraphStyle? {
			styled.attribute(.paragraphStyle, at: text.range(of: needle).location, effectiveRange: nil) as? NSParagraphStyle
		}
		XCTAssertEqual(paragraph("A centred inscription")?.alignment, .center)
		XCTAssertEqual(paragraph("A refrain on the right")?.alignment, .right)
		let hanging = try XCTUnwrap(paragraph("A hanging paragraph"))
		XCTAssertLessThan(hanging.firstLineHeadIndent, hanging.headIndent, "\\ph1 hangs")

		let st = text.range(of: "st day").location
		let body = try XCTUnwrap(styled.attribute(.font, at: st - 2, effectiveRange: nil) as? UIFont)
		let raised = try XCTUnwrap(styled.attribute(.font, at: st, effectiveRange: nil) as? UIFont)
		XCTAssertLessThan(raised.pointSize, body.pointSize)
		XCTAssertGreaterThan(styled.attribute(.baselineOffset, at: st, effectiveRange: nil) as? CGFloat ?? 0, 0)
		XCTAssertEqual(styled.attribute(.foregroundColor, at: st, effectiveRange: nil) as? UIColor,
		               styled.attribute(.foregroundColor, at: st - 2, effectiveRange: nil) as? UIColor, "the text's own colour")

		for (base, gloss) in [("漢", "hàn"), ("字", "zì")] {
			let at = text.range(of: base).location
			let value = styled.attribute(ScriptureTextStyler.rubyGloss, at: at, effectiveRange: nil) as? ScriptureTextStyler.RubyGloss
			XCTAssertEqual(value?.text, gloss)
			XCTAssertEqual(value?.scale, 0.5)
		}
		let plain = try XCTUnwrap(paragraph("A centred inscription"))
		let ruby = try XCTUnwrap(paragraph("An indented paragraph"))
		XCTAssertGreaterThan(ruby.lineSpacing, plain.lineSpacing, "room for the glosses between lines")
		XCTAssertGreaterThan(ruby.paragraphSpacingBefore, 0, "and above the first")

		// each gloss is centred over its base, above the line, and in the base's colour
		let range = text.paragraphRange(for: text.range(of: "漢"))
		let glosses = RubyGlossDrawing.glosses(in: styled, range: range, baseline: 40) { CGFloat($0 * 10) }
		XCTAssertEqual(glosses.map(\.text.string), ["hàn", "zì"])
		for (index, base) in ["漢", "字"].enumerated() {
			let at = text.range(of: base).location
			let width = glosses[index].text.size().width
			XCTAssertEqual(glosses[index].at.x + width / 2, CGFloat(at * 10) + 5, accuracy: 0.001)
			XCTAssertLessThan(glosses[index].at.y, 40 - body.ascender)
		}
	}
}

#endif

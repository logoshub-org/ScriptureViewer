// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

#if canImport(UIKit)

import UIKit
import ScriptureText

/// ScriptureText → NSAttributedString (plan Phase 3b): resolves the model's
/// semantic spans to fonts, colours and paragraph styles through ScriptureTextTheme,
/// and sets the custom keys tap routing and verse tracking need. The iOS half
/// of the `UniversalAttributedString` idea (D31); Android's counterpart maps
/// the same model to Spannable/AnnotatedString.
package struct ScriptureTextStyler {

	/// Custom attribute keys. `scriptureVerse` covers each verse's whole range (for
	/// current-verse tracking) and its number marker; the others mark tappable
	/// runs, routed in Phase 5 with `dataForLink:` semantics.
	package static let scriptureVerse = NSAttributedString.Key("scriptureVerse")
	package static let scriptureStrongs = NSAttributedString.Key("scriptureStrongs")
	package static let scriptureMorph = NSAttributedString.Key("scriptureMorph")
	package static let scriptureFootnoteID = NSAttributedString.Key("scriptureFootnoteID")
	package static let scriptureLink = NSAttributedString.Key("scriptureLink")
	/// A word drawn as a link: the colour of its underline, which `LinkUnderlineFragment` draws short of each end (0.3.1).
	package static let linkUnderline = NSAttributedString.Key("scriptureLinkUnderline")
	/// Base text with a gloss over it (`ruby`, 0.5.0): its `RubyGloss`, which `LinkUnderlineFragment` draws above the line.
	package static let rubyGloss = NSAttributedString.Key("scriptureRubyGloss")

	/// A ruby gloss: its text, and its size as a multiple of its base's.
	package final class RubyGloss: NSObject {
		package let text: String
		package let scale: CGFloat

		package init(text: String, scale: CGFloat) {
			self.text = text
			self.scale = scale
		}

		override package func isEqual(_ object: Any?) -> Bool {
			guard let other = object as? RubyGloss else { return false }
			return other.text == text && other.scale == scale
		}

		override package var hash: Int { text.hashValue }
	}

	package func attributedString(for scripture: ScriptureText, theme: ScriptureTextTheme) -> NSAttributedString {
		let result = NSMutableAttributedString(string: scripture.text, attributes: [
			.font: theme.bodyFont,
			.foregroundColor: theme.textColor,
			.paragraphStyle: theme.baseParagraphStyle(),
		])

		// Verse ranges first, so spans can refine inside them.
		for verse in scripture.verses {
			result.addAttribute(Self.scriptureVerse, value: verse.verse,
			                    range: NSRange(location: verse.start, length: verse.length))
		}

		// Paragraph roles resolve against the portable sheet (D41), once, for every platform.
		for block in theme.styleSheet.resolveBlocks(in: scripture) {
			let range = NSRange(location: block.start, length: block.length)
			result.addAttribute(.paragraphStyle, value: theme.paragraphStyle(for: block), range: range)
			if block.style.sizeScale != 1 {
				setFontSize((theme.fontSize * CGFloat(block.style.sizeScale)).rounded(), in: result, range: range)
			}
			var traits: UIFontDescriptor.SymbolicTraits = []
			if block.style.bold { traits.insert(.traitBold) }
			if block.style.italic { traits.insert(.traitItalic) }
			if !traits.isEmpty { addTraits(traits, to: result, range: range) }
		}

		// Marker runs set their own size from the body size, so they go last: SWORD's HTML wraps
		// a Strong's number in `<small>`, and a later `.small` span must not undo the marker size.
		let isMarker: (ScriptureText.Span) -> Bool = {
			switch $0.attribute {
			case .strongs, .morph, .footnote: return true
			default: return false
			}
		}
		for span in scripture.spans.filter({ !isMarker($0) }) + scripture.spans.filter(isMarker) {
			let range = NSRange(location: span.start, length: span.length)
			switch span.attribute {

			case .block:
				break    // applied above

			case .verseNumber(let verse):
				setFontSize(theme.fontSize(for: theme.styleSheet.verseNumber), in: result, range: range)
				result.addAttributes([
					.baselineOffset: theme.baselineOffset(for: theme.styleSheet.verseNumber),
					Self.scriptureVerse: verse,
				], range: range)

			case .redLetter:
				result.addAttribute(.foregroundColor, value: theme.redLetterColor, range: range)

			case .small:
				setFontSize(theme.smallFontSize, in: result, range: range)

			case .bold:
				addTraits(.traitBold, to: result, range: range)

			case .italic:
				addTraits(.traitItalic, to: result, range: range)

			case .strongs(let number):
				styleMarker(in: result, range: range, theme: theme, style: theme.styleSheet.lexicalMarker)
				result.addAttribute(Self.scriptureStrongs, value: number.token, range: range)

			case .morph(let code):
				styleMarker(in: result, range: range, theme: theme, style: theme.styleSheet.lexicalMarker)
				result.addAttribute(Self.scriptureMorph, value: code.token, range: range)

			case .footnote(let id):
				styleMarker(in: result, range: range, theme: theme, style: theme.styleSheet.footnoteMarker)
				result.addAttribute(Self.scriptureFootnoteID, value: id, range: range)

			case .word(let data):
				// A word's own lexical data: tappable; drawn as a link, a quiet underline, when the theme asks (D269). The underline is
				// the viewer's own, stopping short of each end of the word, so words side by side read apart (0.3.1).
				if let lemma = data.lemmaText { result.addAttribute(Self.scriptureStrongs, value: lemma, range: range) }
				if let morph = data.morphText { result.addAttribute(Self.scriptureMorph, value: morph, range: range) }
				if theme.lexicalLinks && (!data.strongs.isEmpty || !data.morphology.isEmpty) {
					result.addAttribute(Self.linkUnderline, value: theme.markerColor, range: range)
				}

			case .divineName:
				setDivineNameSize(in: result, range: range, theme: theme)

			case .superscript:
				// Raised and smaller, in the colour of the text it is in (red in the words of Christ) unless the sheet names one.
				let style = theme.styleSheet.superscript
				setFontSize(theme.fontSize(for: style), in: result, range: range)
				if style.italic { addTraits(.traitItalic, to: result, range: range) }
				result.addAttribute(.baselineOffset, value: theme.baselineOffset(for: style), range: range)
				if style.color != .text { result.addAttribute(.foregroundColor, value: theme.color(for: style.color), range: range) }

			case .ruby(let gloss):
				let scale = CGFloat(theme.styleSheet.rubyScale)
				result.addAttribute(Self.rubyGloss, value: RubyGloss(text: gloss, scale: scale), range: range)
				makeRoomForRuby(in: result, range: range, height: theme.fontSize * scale * 1.2)

			case .link(let target):
				// Not NSAttributedString's `.link`: UITextView would open the URL itself. The view
				// finds the tap and the host decides (D58); this key records the target for tests
				// and accessibility.
				result.addAttribute(Self.scriptureLink, value: target, range: range)
				result.addAttribute(.foregroundColor, value: theme.linkColor, range: range)
			}
		}
		return result
	}

	/// A gloss is drawn above its line, so the lines of its paragraph are set that much further apart, and the first that much
	/// lower.
	private func makeRoomForRuby(in text: NSMutableAttributedString, range: NSRange, height: CGFloat) {
		let paragraph = (text.string as NSString).paragraphRange(for: range)
		guard text.attribute(Self.rubyRoom, at: paragraph.location, effectiveRange: nil) == nil else { return }
		text.enumerateAttribute(.paragraphStyle, in: paragraph, options: []) { value, subrange, _ in
			guard let style = (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle else { return }
			style.lineSpacing += height
			style.paragraphSpacingBefore += height
			text.addAttribute(.paragraphStyle, value: style, range: subrange)
		}
		text.addAttribute(Self.rubyRoom, value: true, range: paragraph)
	}

	/// A paragraph already given room for its glosses.
	private static let rubyRoom = NSAttributedString.Key("scriptureRubyRoom")

	// MARK: Font helpers (trait- and size-preserving)

	/// Strong's, morph and footnote markers: a raised, smaller, coloured run, per the sheet.
	private func styleMarker(in text: NSMutableAttributedString, range: NSRange,
	                         theme: ScriptureTextTheme, style: ScriptureStyleSheet.Superscript) {
		setFontSize(theme.fontSize(for: style), in: text, range: range)
		if style.italic { addTraits(.traitItalic, to: text, range: range) }
		text.addAttributes([
			.foregroundColor: theme.color(for: style.color),
			.baselineOffset: theme.baselineOffset(for: style),
		], range: range)
	}

	/// OSIS `<divineName>`: the text is already capitals; the first letter keeps the body
	/// size and the rest is smaller, as SWORD's HTML sets it (L + smaller ORD). Real small
	/// capitals would need a font that has them; Helvetica Neue does not.
	private func setDivineNameSize(in text: NSMutableAttributedString, range: NSRange, theme: ScriptureTextTheme) {
		guard range.length > 0 else { return }
		let first = (text.string as NSString).rangeOfComposedCharacterSequence(at: range.location)
		let tailStart = min(first.location + first.length, range.location + range.length)
		let tail = NSRange(location: tailStart, length: range.location + range.length - tailStart)
		guard tail.length > 0 else { return }
		setFontSize(theme.divineNameFontSize, in: text, range: tail)
	}

	private func setFontSize(_ size: CGFloat, in text: NSMutableAttributedString, range: NSRange) {
		mutateFonts(in: text, range: range) { UIFont(descriptor: $0.fontDescriptor, size: size) }
	}

	private func addTraits(_ traits: UIFontDescriptor.SymbolicTraits,
	                       to text: NSMutableAttributedString, range: NSRange) {
		mutateFonts(in: text, range: range) { font in
			let merged = font.fontDescriptor.symbolicTraits.union(traits)
			guard let descriptor = font.fontDescriptor.withSymbolicTraits(merged) else { return font }
			return UIFont(descriptor: descriptor, size: font.pointSize)
		}
	}

	private func mutateFonts(in text: NSMutableAttributedString, range: NSRange,
	                         _ transform: (UIFont) -> UIFont) {
		text.enumerateAttribute(.font, in: range, options: []) { value, subrange, _ in
			guard let font = value as? UIFont else { return }
			text.addAttribute(.font, value: transform(font), range: subrange)
		}
	}
}

#endif

// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

#if canImport(UIKit)

import UIKit

/// The underline under a word drawn as a link (`ScriptureViewerTheme.lexicalLinks`, 0.3.1). The system's underline runs the whole
/// width of the word's glyphs, so two linked words a space apart read as one line; this one stops short of each end, so each word, or
/// each group of words one number belongs to, has a line of its own. The styler marks the text with `ScriptureTextStyler.linkUnderline`
/// (the line's colour), and TextKit 2 draws it through `LinkUnderlineFragment`.
enum LinkUnderline {

	/// How far the line stops short of each end of a word, at a font size: a tenth of the size, and never more than a fifth of the
	/// word's width, so a one-letter word keeps most of its line.
	static func inset(width: CGFloat, fontSize: CGFloat) -> CGFloat {
		min(fontSize * 0.1, max(width, 0) * 0.2)
	}

	/// How far below the baseline the line's middle is, and how thick it is.
	static func offset(fontSize: CGFloat) -> CGFloat { max(fontSize * 0.13, 1.5) }
	static func thickness(fontSize: CGFloat) -> CGFloat { max(fontSize / 18, 1) }

	/// The lines under one line of text: for each run marked as a link, from its first character's left edge to its last's right
	/// edge, inset at both ends, in the line's own coordinates (x along the line, y the baseline's offset below the line's top).
	/// `location` gives a character's x on the line (the line's `locationForCharacter(at:)`).
	static func segments(in line: NSAttributedString, range: NSRange, baseline: CGFloat,
	                     location: (Int) -> CGFloat) -> [(rect: CGRect, colour: UIColor)] {
		var result: [(rect: CGRect, colour: UIColor)] = []
		line.enumerateAttribute(ScriptureTextStyler.linkUnderline, in: range) { value, run, _ in
			guard var colour = value as? UIColor, run.length > 0 else { return }
			let font = line.attribute(.font, at: run.location, effectiveRange: nil) as? UIFont
			let size = font?.pointSize ?? 17
			let start = location(run.location)
			let end = location(NSMaxRange(run))
			let left = min(start, end), right = max(start, end)
			let inset = inset(width: right - left, fontSize: size)
			guard right - left - 2 * inset > 0 else { return }
			// The line fades with its word (the text dimmed round a verse in focus).
			if let text = line.attribute(.foregroundColor, at: run.location, effectiveRange: nil) as? UIColor {
				var alpha: CGFloat = 1
				text.getRed(nil, green: nil, blue: nil, alpha: &alpha)
				if alpha < 1 { colour = colour.withAlphaComponent(alpha) }
			}
			let thickness = thickness(fontSize: size)
			let y = baseline + offset(fontSize: size) - thickness / 2
			result.append((CGRect(x: left + inset, y: y, width: right - left - 2 * inset, height: thickness), colour))
		}
		return result
	}
}

/// A paragraph's layout that draws the link underlines of its lines after its text.
final class LinkUnderlineFragment: NSTextLayoutFragment {

	override func draw(at point: CGPoint, in context: CGContext) {
		super.draw(at: point, in: context)
		for line in textLineFragments {
			let string = line.attributedString
			let range = line.characterRange
			guard range.length > 0, NSMaxRange(range) <= string.length else { continue }
			let bounds = line.typographicBounds
			let segments = LinkUnderline.segments(in: string, range: range, baseline: line.glyphOrigin.y) {
				line.locationForCharacter(at: $0).x
			}
			for segment in segments {
				context.setFillColor(segment.colour.cgColor)
				context.fill(segment.rect.offsetBy(dx: point.x + bounds.minX, dy: point.y + bounds.minY))
			}
		}
	}

	/// The lines sit in the descender's space; this keeps them inside what is redrawn even on a line without descenders.
	override var renderingSurfaceBounds: CGRect {
		let base = super.renderingSurfaceBounds
		return base.insetBy(dx: 0, dy: -4)
	}
}

/// Gives TextKit 2 the fragments that draw the underlines.
final class LinkUnderlineLayout: NSObject, NSTextLayoutManagerDelegate {
	func textLayoutManager(_ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation,
	                       in textElement: NSTextElement) -> NSTextLayoutFragment {
		LinkUnderlineFragment(textElement: textElement, range: textElement.elementRange)
	}
}

#endif

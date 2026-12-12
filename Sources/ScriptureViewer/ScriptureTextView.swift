// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

#if canImport(UIKit)

import UIKit
import ScriptureText

/// What the reading view reports to its host: scrolling, the end of the chapter, taps and swipes, and the
/// selection menu's choices.
@MainActor
public protocol ScriptureTextViewDelegate: AnyObject {
	func scriptureTextViewTopReloadTriggered(_ view: ScriptureTextView)
	func scriptureTextViewBottomReloadTriggered(_ view: ScriptureTextView)
	func scriptureTextViewScrollHappened(_ view: ScriptureTextView, newOffsetY: CGFloat)
	func switchToFullscreen()

	// The reader's own gestures (plan D76): what the original app's gesture layer did, as reports. The host decides.
	/// A single tap on text that is not a marker, link or verse number, with no text selected and not stopping a scroll.
	/// A tap on a word that only carries lexical data counts as plain.
	func scriptureTextViewDidTapPlainText(_ view: ScriptureTextView)
	/// A two-finger tap anywhere on the text.
	func scriptureTextViewDidTapWithTwoFingers(_ view: ScriptureTextView)
	/// A quick one-finger horizontal swipe, with no text selected. Left and right are the directions on screen.
	func scriptureTextViewDidSwipeLeft(_ view: ScriptureTextView)
	func scriptureTextViewDidSwipeRight(_ view: ScriptureTextView)
	/// Whether the selection menu offers Add Bookmark (the Bible tab does), and the call for it: the first and last verse
	/// the selection touches, which are the same for one verse.
	func scriptureTextViewOffersBookmark(_ view: ScriptureTextView) -> Bool
	func scriptureTextView(_ view: ScriptureTextView, bookmarkVersesFrom first: Int, to last: Int)
	/// A three-finger vertical drag of at least 100 points; reported once per drag.
	func scriptureTextViewDidDragWithThreeFingers(_ view: ScriptureTextView)
	/// The reader has scrolled to the end of the text, or the text fits the screen and all of it is showing. Reported once
	/// for each text shown (a devotional or a reading plan counts a day as read from it).
	func scriptureTextViewReachedEnd(_ view: ScriptureTextView)
}

/// The reports a host does not care about are ignored.
extension ScriptureTextViewDelegate {
	public func scriptureTextViewDidTapPlainText(_ view: ScriptureTextView) {}
	public func scriptureTextViewDidTapWithTwoFingers(_ view: ScriptureTextView) {}
	public func scriptureTextViewDidSwipeLeft(_ view: ScriptureTextView) {}
	public func scriptureTextViewDidSwipeRight(_ view: ScriptureTextView) {}
	public func scriptureTextViewOffersBookmark(_ view: ScriptureTextView) -> Bool { false }
	public func scriptureTextView(_ view: ScriptureTextView, bookmarkVersesFrom first: Int, to last: Int) {}
	public func scriptureTextViewDidDragWithThreeFingers(_ view: ScriptureTextView) {}
	public func scriptureTextViewReachedEnd(_ view: ScriptureTextView) {}
	public func switchToFullscreen() {}
}

/// The native reading surface (plan Phase 4): a TextKit 2 UITextView showing a
/// styled ScriptureText, with verse-exact scrolling, current-verse tracking,
/// the legacy pull-to-navigate thresholds and auto-fullscreen behaviour.
///
/// Layout rules (plan U2): no UIScreen/status-bar/orientation APIs; the view
/// pins to its container, reads its own insets, and re-anchors to the current
/// verse when its bounds change.
///
/// TextKit 2 only: text layout is accessed exclusively through
/// `textLayoutManager`. Never touch `UITextView.layoutManager` — doing so
/// silently and permanently downgrades the view to TextKit 1.

public final class ScriptureTextView: UIView {

	public weak var scriptureDelegate: ScriptureTextViewDelegate?
	public var autoFullscreenMode = false
	/// The host's bar hides as the text scrolls down and comes back scrolling up and at the top (plan D107); a push past the end of the
	/// text, or on a text too short to scroll, shows or hides it (0.2.8). A tap on the text leaves it alone. The reader turns it on; the
	/// detail pane and the lists do not. A text too short to scroll still gives a little under the finger and springs back, so the
	/// push can be made and felt.
	public var hidesTabBarOnScroll = false {
		didSet { textView.alwaysBounceVertical = hidesTabBarOnScroll }
	}
	/// The selection menu's Add Bookmark, in the app's language (the host sets it: this file has no strings of its own).
	public var bookmarkMenuTitle = "Add Bookmark"
	/// Whether pulling past the top or bottom of the text goes to the previous or next chapter. The reader turns it off:
	/// a swipe left or right does that, and the pull fought with the bar hiding at the end of the text.
	public var pullChangesChapter = true
	private var barScrollRule = ScriptureBarScrollRule()
	/// Whether a push past the end shows or hides the bar (`ScriptureViewerConfiguration.barFollowsPushPastEnd`, 0.2.12).
	package var barFollowsPushPastEnd = true
	/// Whether a pull at the top toggles the bar, or only shows it (`ScriptureViewerConfiguration.barTogglesOnPullAtTop`, 0.2.13).
	package var barTogglesOnPullAtTop = false
	/// Whether scrolling up brings the bar back (`ScriptureViewerConfiguration.barShowsOnScrollUp`, 0.2.12).
	package var barShowsOnScrollUp: Bool {
		get { barScrollRule.showsOnScrollUp }
		set { barScrollRule.showsOnScrollUp = newValue }
	}
	/// This drag has pushed past the end and moved the bar: once per drag.
	private var pushToggledBar = false
	/// Whether the rule has the bar hidden (tests).
	package var barHidden: Bool { barScrollRule.hidden }
	public private(set) var topLength: CGFloat = 0
	public private(set) var bottomLength: CGFloat = 0

	/// The verse at the top of the visible area; starts at 1 per chapter.
	public private(set) var currentVerse = 1

	/// The underlying scroll view.
	public var scrollView: UIScrollView { textView }

	private let textView: ReaderTextView
	private let styler = ScriptureTextStyler()
	/// Draws the underlines of words shown as links (TextKit 2 holds its delegate weakly).
	private let linkUnderlines = LinkUnderlineLayout()
	private var scripture: ScriptureText?
	private var currentTheme = ScriptureTextTheme()
	/// The styled text before any highlight, to put back what a highlight covered.
	private var baseText: NSAttributedString?
	/// The text on show (tests, and hosts that need to know what the screen holds).
	package var displayedText: String { scripture?.text ?? "" }

	/// Called for a tap on something interactive (a marker, a link, a verse number, a word with
	/// lexical data); plain text and taps while text is selected do not call it (plan D58).
	package var onTap: ((TapTarget) -> Void)?
	/// The SwiftUI `ScriptureViewer` listens through these (the contract's events, plan D157): the selection changed, an item the
	/// host added to the selection menu was chosen, and the scroll rule's wish for the host's bars (true: hide). The
	/// bars are the host's business: the view only asks.
	package var onSelectionChange: ((NSRange) -> Void)?
	package var menuItems: [ScriptureMenuItem] = []
	package var onMenuItem: ((String, NSRange) -> Void)?
	/// The host shows its own selection menu (`ScriptureViewerConfiguration.hostSelectionMenu`): told when the system's would be shown.
	package var hostsSelectionMenu = false
	package var onSelectionMenu: ((NSRange) -> Void)?
	/// The host's selection menu is to go: a touch on the text began with something selected (a handle taken up, a scroll). iOS hides
	/// its own menu then, and asks for it again (`editMenuForTextIn`) as the touch ends.
	package var onSelectionMenuHide: (() -> Void)?
	/// A touch put the host's menu away and iOS has not asked for its menu since.
	private var hostMenuPutAway = false
	package var onChromeRequest: ((Bool) -> Void)?
	/// The selection menu's Share (see `ScriptureViewerEvents.onShare`); without it the system's share sheet.
	package var onShare: ((String) -> Void)?
	private var lastLayoutSize = CGSize.zero
	private var lastReportedOffsetY: CGFloat = 0

	// The pull-to-navigate thresholds.
	private var pullThreshold: CGFloat {
		UIDevice.current.userInterfaceIdiom == .pad ? -130 : -65
	}

	public override init(frame: CGRect) {
		textView = ReaderTextView(usingTextLayoutManager: true)
		super.init(frame: frame)
		assert(textView.textLayoutManager != nil, "TextKit 2 unavailable — see plan §3")
		textView.textLayoutManager?.delegate = linkUnderlines
		textView.isEditable = false
		textView.isSelectable = true
		textView.contentInsetAdjustmentBehavior = .never
		textView.textContainer.lineFragmentPadding = 0
		textView.delegate = self
		textView.accessibilityIdentifier = "scriptureText"   // for the UI tests, and for anything that must find the reading text
		textView.copyText = { [weak self] in self?.copiedSelection() }
		textView.frame = bounds
		textView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
		addSubview(textView)

		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
		tap.delegate = self
		tap.cancelsTouchesInView = false
		textView.addGestureRecognizer(tap)
		installReaderGestures()
	}

	/// The tap target under a point of the text view's content, or nil.
	package func tapTarget(at point: CGPoint) -> TapTarget? {
		guard let scripture, !scripture.text.isEmpty else { return nil }
		let position = textView.closestPosition(to: point)
		guard let position else { return nil }
		let offset = textView.offset(from: textView.beginningOfDocument, to: position)
		// closestPosition snaps to the nearest character; only accept a tap that is on one, give or take a few points.
		// The caret may sit before or after the character tapped, and a tap in the slack beside a narrow character can snap
		// one further along, so try the characters around it.
		// A verse number or a note marker is a character or two wide and sits against a word, which may itself be
		// tappable (a word with Strong's numbers): within the slack the small target wins, so "1In" opens verse 1's menu.
		var word: TapTarget?
		for candidate in [offset, offset - 1, offset - 2, offset + 1] where candidate >= 0 && candidate < scripture.text.utf16.count {
			guard let rect = rectOfCharacter(atUTF16Offset: candidate), rect.insetBy(dx: -6, dy: -6).contains(point),
			      let target = scripture.tapTarget(atUTF16Offset: candidate) else { continue }
			if target.kind != .word { return target }
			// A word is taken as before (the caret's character or the one before it); others only when tapped squarely.
			if word == nil, candidate == offset || candidate == offset - 1 || rect.contains(point) { word = target }
		}
		return word
	}

	/// The rect of one character in the text view's content coordinates (tests and hit testing).
	package func rectOfCharacter(atUTF16Offset offset: Int) -> CGRect? {
		guard let start = textView.position(from: textView.beginningOfDocument, offset: offset),
		      let end = textView.position(from: start, offset: 1),
		      let range = textView.textRange(from: start, to: end) else { return nil }
		let rect = textView.firstRect(for: range)
		return rect.isNull || rect.isInfinite ? nil : rect
	}

	@objc private func handleTap(_ gesture: UITapGestureRecognizer) {
		guard gesture.state == .ended, textView.selectedRange.length == 0, let onTap else { return }
		if let target = tapTarget(at: gesture.location(in: textView)) {
			clearVerseFocus()          // a tap is as much a sign the reader is reading as a scroll is
			onTap(target)
		}
	}

	// MARK: Copy (plan D38, D76)

	/// The reference line for copied text: given the first and last verse, the host's name for them, e.g.
	/// "John 3:16–18 (KJV)", put above the copied text. Without it, copied text has no reference line.
	public var copyReference: ((Int, Int) -> String?)?

	/// The selected text as the reader copies it: the reference line when the selection takes in a verse number, then the
	/// words without note letters, markers or joiners. Nil when nothing is selected.
	package func copiedSelection() -> String? {
		let range = textView.selectedRange
		guard let scripture, range.length > 0 else { return nil }
		return formatted(scripture.copiedText(utf16Start: range.location, length: range.length))
	}

	/// The first and last verse the selection touches, or nil when nothing is selected or it holds no verse.
	package func selectedVerses() -> ClosedRange<Int>? {
		let range = textView.selectedRange
		guard let scripture, range.length > 0, let verses = scripture.copiedText(utf16Start: range.location, length: range.length).verses
		else { return nil }
		return verses.lowerBound...verses.upperBound
	}

	private func formatted(_ copied: ScriptureText.CopiedText) -> String {
		guard copied.takesInVerseNumber, let verses = copied.verses, let reference = copyReference?(verses.lowerBound, verses.upperBound),
		      !reference.isEmpty else { return copied.text }
		return reference + "\n" + copied.text
	}

	// MARK: Reader gestures (plan D76)

	/// The reader's gestures, in the order they are checked: a plain tap (which waits for a double tap to fail, so
	/// double-tapping a word still selects it), a two-finger tap, left and right swipes, a three-finger drag.
	package private(set) var readerGestures: [UIGestureRecognizer] = []
	private let doubleTapGuard = UITapGestureRecognizer()
	/// Whether the touch that started the current gesture began with text selected, or while the text was scrolling.
	private var touchBeganWithSelection = false
	private var touchBeganWhileScrolling = false
	private var threeFingerDragReported = false

	private func installReaderGestures() {
		doubleTapGuard.numberOfTapsRequired = 2
		doubleTapGuard.cancelsTouchesInView = false
		doubleTapGuard.delegate = self

		let plain = UITapGestureRecognizer(target: self, action: #selector(handlePlainTap(_:)))
		plain.require(toFail: doubleTapGuard)
		let twoFinger = UITapGestureRecognizer(target: self, action: #selector(handleTwoFingerTap(_:)))
		twoFinger.numberOfTouchesRequired = 2
		let left = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipe(_:)))
		left.direction = .left
		let right = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipe(_:)))
		right.direction = .right
		let threeFinger = UIPanGestureRecognizer(target: self, action: #selector(handleThreeFingerDrag(_:)))
		threeFinger.minimumNumberOfTouches = 3
		threeFinger.maximumNumberOfTouches = 3

		readerGestures = [plain, twoFinger, left, right, threeFinger]
		for gesture in [doubleTapGuard] + readerGestures {
			gesture.delegate = self
			gesture.cancelsTouchesInView = false
			textView.addGestureRecognizer(gesture)
		}
	}

	@objc private func handlePlainTap(_ gesture: UITapGestureRecognizer) {
		guard gesture.state == .ended else { return }
		reportPlainTap(at: gesture.location(in: textView))
	}

	/// The rule for a plain tap, apart from the gesture so that tests can drive it.
	package func reportPlainTap(at point: CGPoint) {
		guard !touchBeganWithSelection, !touchBeganWhileScrolling, textView.selectedRange.length == 0 else { return }
		clearVerseFocus()          // a short chapter cannot scroll, so a tap on the text ends the focus too
		if let target = tapTarget(at: point), target.kind != .word { return }
		// The host's bar does not follow a tap (0.2.8): scrolling and a push past the end move it.
		scriptureDelegate?.scriptureTextViewDidTapPlainText(self)
	}

	@objc private func handleTwoFingerTap(_ gesture: UITapGestureRecognizer) {
		guard gesture.state == .ended else { return }
		scriptureDelegate?.scriptureTextViewDidTapWithTwoFingers(self)
	}

	@objc private func handleSwipe(_ gesture: UISwipeGestureRecognizer) {
		guard gesture.state == .ended else { return }
		reportSwipe(left: gesture.direction == .left)
	}

	package func reportSwipe(left: Bool) {
		// A drag that started a selection, or one that moves selection handles, is not a swipe.
		guard !touchBeganWithSelection, textView.selectedRange.length == 0 else { return }
		if left { scriptureDelegate?.scriptureTextViewDidSwipeLeft(self) } else { scriptureDelegate?.scriptureTextViewDidSwipeRight(self) }
	}

	@objc private func handleThreeFingerDrag(_ gesture: UIPanGestureRecognizer) {
		switch gesture.state {
		case .began: threeFingerDragReported = false
		case .changed: reportThreeFingerDrag(verticalDistance: gesture.translation(in: textView).y)
		default: break
		}
	}

	package func reportThreeFingerDrag(verticalDistance: CGFloat) {
		guard !threeFingerDragReported, abs(verticalDistance) >= 100 else { return }
		threeFingerDragReported = true
		scriptureDelegate?.scriptureTextViewDidDragWithThreeFingers(self)
	}

	/// Starts a new three-finger drag (tests; the gesture does this itself).
	package func resetThreeFingerDrag() { threeFingerDragReported = false }

	@available(*, unavailable)
	package required init?(coder: NSCoder) { fatalError("not used") }

	// MARK: Content

	public func display(_ scripture: ScriptureText, theme: ScriptureTextTheme) {
		// The first text a view shows (the app opening, a tab first shown) leaves the bar as it is: the reader is finding their way.
		let replacing = self.scripture != nil
		self.scripture = scripture
		style(theme)
		currentVerse = 1
		lastReportedOffsetY = 0
		// A new chapter starts at its top. Without this, text laid out before the view had
		// its final size (zero width wraps every character) leaves the offset part-way down.
		textView.layoutIfNeeded()
		textView.setContentOffset(CGPoint(x: 0, y: -topLength), animated: false)
		reportedEnd = false
		barSettlesForNewText = replacing
		// Text that fits the screen has been read to its end as soon as it shows. The text view measures its text as it is laid
		// out (laying it out here would move the offset), so look again shortly after, for text not yet measured. The host's bar
		// is settled for the new text at the same moments.
		for delay in [0.0, 0.15, 0.5] {
			DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
				self?.reportEndIfAtBottom(userDriven: false)
				self?.settleBarForNewText(last: delay == 0.5)
			}
		}
	}

	/// A new text is on show and the reader has not touched it yet: the host's bar is still to follow it.
	private var barSettlesForNewText = false

	/// The host's bar for a new text that replaces one on show (0.2.9; a chapter, a verse chosen, a devotional's day): away for a
	/// text longer than the screen, so the reading starts with the whole screen;
	/// there for a text that fits, which is read at a glance and left for something else. Looked at again as the text is measured,
	/// until the reader touches it (the scroll rule then has it) or the last look.
	package func settleBarForNewText(last: Bool) {
		// A drag begun since the text showed hands it to the scroll rule (`scrollViewWillBeginDragging`); the swipe that brought the
		// text, which moves the scroll view a little as it goes, does not.
		guard barSettlesForNewText, hidesTabBarOnScroll, let onChromeRequest else { return }
		guard let fits = textFitsView else { return }
		let offset = Double(textView.contentOffset.y + textView.adjustedContentInset.top)
		if fits { barScrollRule.reset(at: offset) } else { barScrollRule.forceHidden(at: offset) }
		onChromeRequest(!fits)
		if last { barSettlesForNewText = false }
	}

	/// Whether the whole text fits the visible area; nil before the view and its text have a size.
	private var textFitsView: Bool? {
		guard scripture != nil, textView.bounds.height > 0, textView.contentSize.height > 0 else { return nil }
		return textView.contentSize.height + textView.adjustedContentInset.top + textView.adjustedContentInset.bottom <= textView.bounds.height + 1
	}

	/// The text on show in another theme (night mode, a font, a size): styled again where the reader is, not from its top. The
	/// verse at the top stays at the top, the very top (heading and all) stays the very top, and an end once reached stays
	/// reached. The focus, the selection and the highlights go, as for a new text; the host paints its highlights again.
	package func restyle(theme: ScriptureTextTheme) {
		guard scripture != nil else { return }
		let atTop = textView.contentOffset.y <= -topLength + 1
		let verse = currentVerse
		style(theme)
		measureWholeText()
		if atTop {
			textView.setContentOffset(CGPoint(x: 0, y: -topLength), animated: false)
		} else {
			scrollToVerse(verse, animated: false)
		}
		currentVerse = verse
		// Report the place even when the offset did not move (the scroll callback only reports a move).
		lastReportedOffsetY = max(textView.contentOffset.y + topLength, 0)
		scriptureDelegate?.scriptureTextViewScrollHappened(self, newOffsetY: lastReportedOffsetY)
	}

	/// Styles the text on show in a theme's fonts and colours, with nothing marked until the host says so. The scroll is the caller's.
	private func style(_ theme: ScriptureTextTheme) {
		guard let scripture else { return }
		currentTheme = theme
		bookmarkHighlights = []
		searchHighlights = []
		highlights = []
		paintedHighlights = []
		focusedVerse = nil
		dimmedRanges = []
		let styled = styler.attributedString(for: scripture, theme: theme)
		baseText = styled
		textView.attributedText = styled
		textView.backgroundColor = theme.backgroundColor
		backgroundColor = theme.backgroundColor
		applySideInsets()
	}

	// MARK: Reaching the end

	/// Whether the end of the current text has been reported; cleared by `display`.
	private var reportedEnd = false
	/// How close to the bottom counts as the end, in points: the last line is in view.
	private static let endSlack: CGFloat = 40

	/// Reports the end of the text once: when the text fits the view, or when the reader has scrolled to the bottom
	/// (`userDriven`: a scroll by the reader, not the view putting the text in place).
	package func reportEndIfAtBottom(userDriven: Bool) {
		guard !reportedEnd, scripture != nil, textView.bounds.height > 0 else { return }
		let content = textView.contentSize.height
		guard content > 0 else { return }
		let visibleBottom = textView.contentOffset.y + textView.bounds.height - textView.adjustedContentInset.bottom
		let fits = content + textView.adjustedContentInset.top + textView.adjustedContentInset.bottom <= textView.bounds.height + 1
		guard fits || (userDriven && visibleBottom >= content - Self.endSlack) else { return }
		reportedEnd = true
		scriptureDelegate?.scriptureTextViewReachedEnd(self)
	}

	// MARK: Highlights (plan D38)

	/// What is marked now, kept so a restyle can paint it again.
	private var highlights: [Highlight] = []
	private var paintedHighlights: [ResolvedHighlight] = []
	/// Whatever the host last asked for, by source, so bookmarks and a search can come and go separately.
	private var bookmarkHighlights: [Highlight] = []
	private var searchHighlights: [Highlight] = []

	/// Bookmarked verses, each in its folder's colour (`#RRGGBB`, or empty for none). Replaces the
	/// previous bookmark highlights; search highlights stay.
	public func setBookmarkHighlights(verses: [NSNumber], hexColours: [String]) {
		bookmarkHighlights = zip(verses, hexColours).map { verse, hex in
			Highlight(.verse(verse.intValue), style: .bookmark(colour: hex.isEmpty ? nil : hex))
		}
		applyHighlights()
	}

	/// Marks every occurrence of the words of a search, ignoring case. An empty list clears it.
	public func highlightSearchTerms(_ terms: [String]) {
		searchHighlights = scripture?.searchHits(for: terms) ?? []
		applyHighlights()
	}

	/// Marks the words that carry a Strong's number, after a Strong's search (plan D76).
	public func highlightStrongs(_ number: String) {
		searchHighlights = scripture?.strongsHits(for: number) ?? []
		applyHighlights()
	}

	package func clearHighlights() {
		bookmarkHighlights = []
		searchHighlights = []
		applyHighlights()
	}

	/// Paints the highlights as a background and a text colour on the text storage: the text and
	/// its layout are untouched, so nothing is rebuilt and the selection and scroll position stay
	/// as they are. (TextKit 2's rendering attributes were tried first: the layout manager drops
	/// them whenever it invalidates and UITextView does not redraw when they are added.)
	private func applyHighlights() {
		highlights = bookmarkHighlights + searchHighlights
		guard let scripture, let base = baseText else { return }
		let storage = textView.textStorage
		let length = storage.length
		storage.beginEditing()
		// Undim, then dim again around the verse in focus (plan D78): the text outside it at a third of its colour.
		for range in dimmedRanges where NSMaxRange(range) <= length {
			base.enumerateAttribute(.foregroundColor, in: range) { value, run, _ in
				storage.addAttribute(.foregroundColor, value: value ?? currentTheme.textColor, range: run)
			}
		}
		dimmedRanges = []
		if let focused = focusedVerse, let verse = scripture.verseRange(containing: focused) {
			let end = min(verse.start + verse.length, length)
			dimmedRanges = [NSRange(location: 0, length: min(verse.start, length)), NSRange(location: end, length: length - end)]
				.filter { $0.length > 0 }
			for range in dimmedRanges {
				base.enumerateAttribute(.foregroundColor, in: range) { value, run, _ in
					let colour = (value as? UIColor) ?? currentTheme.textColor
					storage.addAttribute(.foregroundColor, value: colour.withAlphaComponent(0.35), range: run)
				}
			}
		}
		// Back to the styled text where the last highlights were, then the new ones.
		for old in paintedHighlights where old.start + old.length <= length {
			let range = NSRange(location: old.start, length: old.length)
			storage.removeAttribute(.backgroundColor, range: range)
			base.enumerateAttribute(.foregroundColor, in: range) { value, run, _ in
				storage.addAttribute(.foregroundColor, value: value ?? currentTheme.textColor, range: run)
			}
		}
		paintedHighlights = scripture.resolve(highlights)
		for highlight in paintedHighlights where highlight.start + highlight.length <= length {
			storage.addAttributes(currentTheme.highlightAttributes(for: highlight.style),
			                      range: NSRange(location: highlight.start, length: highlight.length))
		}
		storage.endEditing()
	}

	/// The text that will be drawn on a highlight background (tests).
	package func highlightedStrings() -> [String] {
		guard let scripture else { return [] }
		return paintedHighlights.sorted { $0.start < $1.start }
			.compactMap { scripture.substring(utf16Start: $0.start, length: $0.length) }
	}

	/// The ranges painted now (tests).
	package var paintedHighlightRanges: [ResolvedHighlight] { paintedHighlights }

	/// RTL modules: flipped layout direction (plan Phase 4).
	public var rightToLeft = false {
		didSet {
			semanticContentAttribute = rightToLeft ? .forceRightToLeft : .unspecified
			textView.semanticContentAttribute = semanticContentAttribute
			textView.textAlignment = .natural
		}
	}

	// MARK: Verse geometry (TextKit 2)

	/// The rect of a verse's first line, in the text view's content
	/// coordinates, after ensuring layout up to the verse (plan §3).
	package func rectOfVerse(_ verse: Int) -> CGRect? {
		guard let scripture,
		      let range = scripture.verseRange(containing: verse),   // a verse of a bridge scrolls to the bridge
		      let layoutManager = textView.textLayoutManager,
		      let contentManager = layoutManager.textContentManager
		else { return nil }
		let documentStart = contentManager.documentRange.location
		guard let start = contentManager.location(documentStart, offsetBy: range.start),
		      let end = contentManager.location(start, offsetBy: range.length),
		      let textRange = NSTextRange(location: start, end: end),
		      let fromStart = NSTextRange(location: documentStart, end: end)
		else { return nil }

		layoutManager.ensureLayout(for: fromStart)
		var rect: CGRect?
		layoutManager.enumerateTextSegments(in: textRange, type: .standard, options: []) { _, frame, _, _ in
			rect = frame
			return false   // the first segment is the verse's first line
		}
		guard var result = rect else { return nil }
		result.origin.y += textView.textContainerInset.top
		result.origin.x += textView.textContainerInset.left
		return result
	}

	/// Where a verse's first line is on screen, in `view`'s coordinates (the window's when nil): for a menu or a share sheet that
	/// comes from the verse. Nil when the text has no such verse.
	package func frameOfVerse(_ verse: Int, in view: UIView?) -> CGRect? {
		rectOfVerse(verse).map { textView.convert($0, to: view) }
	}

	/// Where the selection is: the rectangle round its lines, in `view`'s coordinates (nil: the window's); nil with nothing selected.
	package func frameOfSelection(in view: UIView?) -> CGRect? {
		guard let range = textView.selectedTextRange, !range.isEmpty else { return nil }
		let rects = textView.selectionRects(for: range).map(\.rect).filter { !$0.isEmpty && !$0.isNull }
		guard let first = rects.first else { return nil }
		return textView.convert(rects.dropFirst().reduce(first) { $0.union($1) }, to: view)
	}

	/// Scrolls so the verse's first line sits at the top of the visible area
	/// (under any bars described by `topLength`).
	// MARK: Verse focus (plan D78)

	/// The verse brought into view by navigation, shown at full strength with the rest dimmed until the reader
	/// scrolls. Nil when nothing is in focus.
	package private(set) var focusedVerse: Int?
	private var dimmedRanges: [NSRange] = []

	/// Goes to a verse the reader asked for: near the top with a little space above it (as far as the text allows,
	/// so a short chapter does not scroll past its end), and dims the text around it until the reader scrolls.
	public func focusVerse(_ verse: Int) {
		measureWholeText()
		guard let rect = rectOfVerse(verse) else { return }
		let visible = textView.bounds.height - topLength - bottomLength
		let spacing = min(max(visible * 0.12, 24), 96)
		var y = rect.minY - topLength - spacing
		let maxY = max(textView.contentSize.height - textView.bounds.height + bottomLength, -topLength)
		y = min(max(y, -topLength), maxY)
		textView.setContentOffset(CGPoint(x: 0, y: y), animated: false)
		currentVerse = verse
		focusedVerse = verse
		applyHighlights()
	}

	/// The verse in focus, or 0 (Objective-C).
	public var focusedVerseNumber: Int { focusedVerse ?? 0 }

	/// Ends the focus: everything back to its own colour.
	package func clearVerseFocus() {
		guard focusedVerse != nil else { return }
		focusedVerse = nil
		applyHighlights()
	}

	/// The ranges dimmed now (tests).
	package var dimmedTextRanges: [NSRange] { dimmedRanges }

	public func scrollToVerse(_ verse: Int, animated: Bool) {
		scrollToVerse(verse, animated: animated, measuring: true)
	}

	/// `measuring` false: in the view's own layout pass (a new size), where measuring the whole text moves the lines again as the
	/// scroll lands, and the verse ends up off the top (50 pt in a test that narrows the view). The text was measured when the
	/// reader was brought there; only the screen below the verse is laid out (`makeRoom`), so the scroll is not stopped short.
	private func scrollToVerse(_ verse: Int, animated: Bool, measuring: Bool) {
		if measuring { measureWholeText() }
		guard let rect = rectOfVerse(verse) else { return }
		var y = rect.minY - topLength
		if !measuring { makeRoom(toShowFrom: y, verse: verse) }
		let maxY = max(textView.contentSize.height - textView.bounds.height + bottomLength, -topLength)
		y = min(max(y, -topLength), maxY)
		textView.setContentOffset(CGPoint(x: 0, y: y), animated: animated)
		currentVerse = verse
	}

	/// Lays out the text from a verse down by one screen, and gives the text view at least the height that shows: enough to scroll
	/// the verse to `y`, or, where the text ends within that screen, its real end. TextKit 2 estimates the height of what it has not
	/// laid out; after a resize to a narrower width that estimate was short on iOS 18, and the re-anchoring scroll stopped 50 pt above
	/// the verse (CI, iPhone 16 Pro, iOS 18.5). Nothing above the verse is laid out again, so no line moves as the scroll lands, which
	/// measuring the whole text here did (`scrollToVerse`).
	private func makeRoom(toShowFrom y: CGFloat, verse: Int) {
		guard let scripture,
		      let range = scripture.verseRange(containing: verse),
		      let layoutManager = textView.textLayoutManager,
		      let contentManager = layoutManager.textContentManager,
		      let start = contentManager.location(contentManager.documentRange.location, offsetBy: range.start)
		else { return }
		let insets = textView.textContainerInset
		// the content height at which the verse can sit at `y`, with the visible area below it
		let wanted = y + textView.bounds.height - bottomLength
		var laidOutTo: CGFloat = 0
		layoutManager.enumerateTextLayoutFragments(from: start, options: [.ensuresLayout]) { fragment in
			laidOutTo = fragment.layoutFragmentFrame.maxY
			return laidOutTo + insets.top + insets.bottom < wanted
		}
		textView.keepHeight(atLeast: (laidOutTo + insets.top + insets.bottom).rounded(.up))
	}

	/// Lays out the whole text, so `contentSize` is its real height. TextKit 2 otherwise estimates the height of what it has not
	/// laid out, and a scroll further down than the estimate stops at its end: a jump to verse 30 of a 40-verse chapter stopped
	/// about a third of the way short while reporting verse 30. Called before every scroll the host asks for; the layout is
	/// kept, so a second call costs next to nothing.
	private func measureWholeText() {
		// A layout still pending (new text, a new width) first: run after the measuring, it would put the estimate back.
		textView.layoutIfNeeded()
		guard let layoutManager = textView.textLayoutManager, let contentManager = layoutManager.textContentManager else { return }
		layoutManager.ensureLayout(for: contentManager.documentRange)
		// The text view does not always take the measured height (after new text it keeps the estimate until the reader scrolls),
		// so it is given it, and kept to it.
		let insets = textView.textContainerInset
		textView.keepHeight(atLeast: (layoutManager.usageBoundsForTextContainer.maxY + insets.top + insets.bottom).rounded(.up))
	}

	/// The verse whose text crosses the top of the visible area.
	package func verseAtTop() -> Int {
		guard let scripture, !scripture.verses.isEmpty,
		      let layoutManager = textView.textLayoutManager,
		      let contentManager = layoutManager.textContentManager
		else { return 1 }
		let topPoint = CGPoint(x: 1, y: max(textView.contentOffset.y + topLength - textView.textContainerInset.top, 0))
		guard let fragment = layoutManager.textLayoutFragment(for: topPoint) else { return scripture.verses.last!.verse }
		let offset = contentManager.offset(from: contentManager.documentRange.location,
		                                   to: fragment.rangeInElement.location)
		var verse = scripture.verses.first!.verse
		for range in scripture.verses where range.start <= offset {
			verse = range.verse
		}
		return verse
	}

	// MARK: For the SwiftUI viewer

	/// What is selected, as UTF-16 offsets and the verses it touches, or nil when nothing is.
	package func selection(for range: NSRange) -> ScriptureSelection? {
		guard let scripture, range.length > 0 else { return nil }
		let verses = scripture.copiedText(utf16Start: range.location, length: range.length).verses
		return ScriptureSelection(start: range.location, length: range.length, verses: verses)
	}

	package var selectedRange: NSRange { textView.selectedRange }

	package func clearSelection() { textView.selectedRange = NSRange(location: 0, length: 0) }

	/// The host brought its bar back by itself (0.2.12): the rule counts it as shown from where the text is.
	package func barWasShown() {
		guard barScrollRule.hidden else { return }
		barScrollRule.reset(at: Double(textView.contentOffset.y + textView.adjustedContentInset.top))
	}

	/// The host sent its bar away by itself (0.2.13): the rule counts it as hidden from where the text is.
	package func barWasHidden() {
		guard !barScrollRule.hidden else { return }
		barScrollRule.forceHidden(at: Double(textView.contentOffset.y + textView.adjustedContentInset.top))
	}

	/// Scrolls so that `offset` (as `onScroll` reports it) is at the top.
	package func scroll(toOffset offset: CGFloat, animated: Bool) {
		measureWholeText()
		let maxY = max(-topLength, textView.contentSize.height - textView.bounds.size.height + bottomLength)
		textView.setContentOffset(CGPoint(x: 0, y: min(offset - topLength, maxY)), animated: animated)
	}

	/// Keeps the character at a UTF-16 offset in view above `coveredBelow` points at the foot of the visible area, which the host is
	/// about to cover (0.3.1): scrolls only as far as that needs, with a little room, and not at all when the character already shows.
	/// The limit of the scroll counts the covered part as gone, since a host that shrinks the viewer for its pane does so just after.
	package func reveal(textOffset offset: Int, coveredBelow: CGFloat, animated: Bool) {
		guard let rect = rectOfCharacter(atUTF16Offset: offset) else { return }
		let room: CGFloat = 8
		let top = textView.contentOffset.y + topLength
		let bottom = textView.contentOffset.y + textView.bounds.height - bottomLength - max(coveredBelow, 0)
		var y = textView.contentOffset.y
		if rect.maxY + room > bottom {
			y += rect.maxY + room - bottom
		} else if rect.minY < top {
			y -= top - rect.minY + room
		} else {
			return
		}
		let maxY = max(-topLength, textView.contentSize.height - (textView.bounds.height - max(coveredBelow, 0)) + bottomLength)
		textView.setContentOffset(CGPoint(x: 0, y: min(max(y, -topLength), maxY)), animated: animated)
	}

	/// The height the text needs at `width`: for a viewer that sizes to its text (a note in a pane) instead of scrolling.
	package func fittingHeight(width: CGFloat) -> CGFloat {
		textView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
	}

	// MARK: Refresh insets

	public func setupRefreshViews(_ top: CGFloat, bottom: CGFloat) {
		topLength = top
		bottomLength = bottom
		let insets = UIEdgeInsets(top: top, left: 0, bottom: bottom, right: 0)
		textView.contentInset = insets
		textView.scrollIndicatorInsets = insets
	}

	package func removeRefreshViews() {
		topLength = 0
		bottomLength = 0
		textView.contentInset = .zero
		textView.scrollIndicatorInsets = .zero
	}

	// MARK: Side margins (plan D83)

	/// The text's margin from each side: the old web view's 10 pt on iPad, and 16 pt on iPhone, where it had none and
	/// the text ran to the screen's edge.
	package static func sideMargin(isPad: Bool) -> CGFloat { isPad ? 10 : 16 }

	/// The margin plus the side safe area, so that in landscape the text also clears the sensor housing.
	private func applySideInsets() {
		let margin = Self.sideMargin(isPad: currentTheme.isPad)
		let insets = UIEdgeInsets(top: 0, left: margin + safeAreaInsets.left, bottom: 0, right: margin + safeAreaInsets.right)
		if textView.textContainerInset != insets { textView.textContainerInset = insets }
	}

	public override func safeAreaInsetsDidChange() {
		super.safeAreaInsetsDidChange()
		applySideInsets()
	}

	// MARK: Re-anchor on bounds change (plan U2)

	public override func layoutSubviews() {
		super.layoutSubviews()
		if bounds.size != lastLayoutSize {
			let hadLaidOut = lastLayoutSize != .zero
			let sameWidth = bounds.width == lastLayoutSize.width
			lastLayoutSize = bounds.size
			// Only the height changed (a host's pane opening or closing below the text, 0.3.1): the text keeps its wrapping, so the
			// lines stay where they are; re-anchoring to the verse at the top would move them, and undo a `reveal` sent just before.
			if hadLaidOut && sameWidth && scripture != nil {
				textView.layoutIfNeeded()
				let maxY = max(-topLength, textView.contentSize.height - textView.bounds.height + bottomLength)
				if textView.contentOffset.y > maxY { textView.setContentOffset(CGPoint(x: 0, y: maxY), animated: false) }
				return
			}
			// At the very top, stay there: verse 1's first line lies below any chapter or
			// psalm heading, so re-anchoring to verse 1 would scroll the heading away.
			let atTop = textView.contentOffset.y <= -topLength + 1
			if hadLaidOut && scripture != nil && atTop {
				textView.layoutIfNeeded()
				textView.setContentOffset(CGPoint(x: 0, y: -topLength), animated: false)
			} else if hadLaidOut && scripture != nil {
				// The text view re-wraps its text (and updates contentSize) in
				// its own layout pass; without that the verse rect and the
				// scroll clamp would both come from the old geometry.
				textView.layoutIfNeeded()
				scrollToVerse(currentVerse, animated: false, measuring: false)
			}
		}
	}
}

extension ScriptureTextView: UIGestureRecognizerDelegate {
	/// Alongside the text view's own selection and scrolling gestures, never instead of them.
	public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
	                       shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

	/// Notes, as each touch starts, whether text was selected or the text was moving (a tap that stops a scroll, or
	/// one that clears a selection, is not a plain tap). A touch with text selected puts the host's selection menu away (the
	/// double-tap guard sees every touch on the text, once).
	public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
		if gestureRecognizer === doubleTapGuard, hostsSelectionMenu, textView.selectedRange.length > 0 {
			hostMenuPutAway = true
			onSelectionMenuHide?()
		}
		if readerGestures.contains(gestureRecognizer) {
			touchBeganWithSelection = textView.selectedRange.length > 0
			touchBeganWhileScrolling = textView.isDecelerating
		}
		return true
	}
}

// MARK: - Scroll reporting

extension ScriptureTextView: UITextViewDelegate {

	/// The selection menu, with the system's Share item replaced by one that shares the text as copied (the words
	/// and the reference line, plan D77), not the raw characters with their joiners and markers.
	public func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
	              suggestedActions: [UIMenuElement]) -> UIMenu? {
		guard copiedSelection() != nil else { return nil }
		if hostsSelectionMenu {
			// the host's menu in place of the system's: an empty menu is not shown
			hostMenuPutAway = false
			onSelectionMenu?(range)
			return UIMenu(children: [])
		}
		var actions = replacingShare(in: suggestedActions)
		if scriptureDelegate?.scriptureTextViewOffersBookmark(self) == true, let verses = selectedVerses() {
			actions.insert(UIAction(title: bookmarkMenuTitle, image: UIImage(systemName: "bookmark")) { [weak self] _ in
				guard let self else { return }
				self.scriptureDelegate?.scriptureTextView(self, bookmarkVersesFrom: verses.lowerBound, to: verses.upperBound)
			}, at: 0)
		}
		for item in menuItems.reversed() {
			actions.insert(UIAction(title: item.title) { [weak self] _ in
				guard let self else { return }
				self.onMenuItem?(item.id, self.textView.selectedRange)
			}, at: 0)
		}
		return UIMenu(children: actions)
	}

	public func textViewDidChangeSelection(_ textView: UITextView) {
		onSelectionChange?(textView.selectedRange)
	}

	package func replacingShare(in elements: [UIMenuElement]) -> [UIMenuElement] {
		elements.map { element in
			if let menu = element as? UIMenu {
				return menu.replacingChildren(replacingShare(in: menu.children))
			}
			if let command = element as? UICommand, NSStringFromSelector(command.action).lowercased().contains("share") {
				return UIAction(title: command.title, image: command.image) { [weak self] _ in self?.shareSelection() }
			}
			return element
		}
	}

	private func shareSelection() {
		guard let text = copiedSelection() else { return }
		if let onShare {
			onShare(text)
			return
		}
		var responder: UIResponder? = self
		while let next = responder?.next, !(next is UIViewController) { responder = next }
		guard let controller = responder?.next as? UIViewController else { return }
		let share = UIActivityViewController(activityItems: [text], applicationActivities: nil)
		if let popover = share.popoverPresentationController {
			popover.sourceView = textView
			if let range = textView.selectedTextRange {
				popover.sourceRect = textView.firstRect(for: range)
			}
		}
		controller.present(share, animated: true)
	}

	public func scrollViewDidScroll(_ scrollView: UIScrollView) {
		var newOffsetY = scrollView.contentOffset.y + topLength
		if newOffsetY < 0 { newOffsetY = 0 }
		if hidesTabBarOnScroll, scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating {
			followScrollWithBar(offset: Double(scrollView.contentOffset.y + scrollView.adjustedContentInset.top),
			                    maxOffset: Double(scrollView.contentSize.height - scrollView.bounds.height + scrollView.adjustedContentInset.bottom
			                                      + scrollView.adjustedContentInset.top),
			                    tracking: scrollView.isTracking)
		}
		reportEndIfAtBottom(userDriven: scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating)
		if abs(lastReportedOffsetY - newOffsetY) > 2 {
			lastReportedOffsetY = newOffsetY
			// Only user-driven scrolling moves the tracked verse. Geometry
			// changes (rotation, resize) also fire this callback, and reading
			// the verse mid-relayout would clobber the re-anchor target.
			if scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating {
				currentVerse = verseAtTop()
				clearVerseFocus()          // the reader moved the text: the focus has done its job
			}
			scriptureDelegate?.scriptureTextViewScrollHappened(self, newOffsetY: newOffsetY)
		}
	}

	public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
		pushToggledBar = false
		barSettlesForNewText = false
	}

	/// The bar follows the scroll (`ScriptureBarScrollRule`), and a push past the end of the text (on a short text, any push up)
	/// shows or hides it once per drag. While the text is past its end, and while it springs back from a push that moved the bar,
	/// the rule is not fed: it would read the spring back as scrolling, and on a short text as being at the top, and undo the push.
	package func followScrollWithBar(offset: Double, maxOffset: Double, tracking: Bool) {
		guard let onChromeRequest else { return }
		// A pull down past the top shows the bar (0.2.9), as a scroll up does; the spring back from it is not scrolling, and fed to
		// the rule it would read as a scroll down and hide the bar again.
		// With `barTogglesOnPullAtTop` the pull toggles the bar instead, once per drag, as a push past the end does (0.2.13).
		if offset < 0 {
			if barTogglesOnPullAtTop {
				if tracking, !pushToggledBar, -offset > ScriptureBarScrollRule.pushPastEnd {
					pushToggledBar = true
					onChromeRequest(barScrollRule.pulledPastTop(at: 0))
				}
			} else if tracking, barScrollRule.hidden, -offset > ScriptureBarScrollRule.pushPastEnd {
				barScrollRule.reset(at: 0)
				onChromeRequest(false)
			}
			return
		}
		let end = max(maxOffset, 0)
		if offset > end {
			if barFollowsPushPastEnd, tracking, !pushToggledBar, offset - end > ScriptureBarScrollRule.pushPastEnd {
				pushToggledBar = true
				onChromeRequest(barScrollRule.pushedPastEnd(at: end))
			}
			return
		}
		if pushToggledBar, !tracking { return }
		if let hide = barScrollRule.update(offset: offset, maxOffset: maxOffset) { onChromeRequest(hide) }
	}

	public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
		if pullChangesChapter, scrollView.contentOffset.y < pullThreshold {
			scriptureDelegate?.scriptureTextViewTopReloadTriggered(self)
		} else {
			let bottomMax = scrollView.contentSize.height - scrollView.frame.size.height
			if pullChangesChapter, scrollView.contentOffset.y > bottomMax - pullThreshold {
				scriptureDelegate?.scriptureTextViewBottomReloadTriggered(self)
			} else if autoFullscreenMode {
				scriptureDelegate?.switchToFullscreen()
			}
		}
		if !decelerate { offerHostMenuAfterScroll() }
	}

	public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
		offerHostMenuAfterScroll()
	}

	/// A scroll begun with text selected put the host's menu away, and iOS does not ask for its menu when the scroll ends: the host is
	/// told now, for the selection still there (0.3.3).
	private func offerHostMenuAfterScroll() {
		guard hostsSelectionMenu, hostMenuPutAway, textView.selectedRange.length > 0 else { return }
		hostMenuPutAway = false
		onSelectionMenu?(textView.selectedRange)
	}
}

/// The text view behind the reader: Copy takes the text from the model, not the characters on screen.
package final class ReaderTextView: UITextView {
	package var copyText: (() -> String?)?

	/// The height the text was laid out to, and the container width it was laid out at: the content is never made shorter than
	/// that. In its own layout pass the text view sets its content size from TextKit 2's estimate again, which can be shorter than
	/// the text measured a moment before, and the scroll view then clamps the offset to the shorter end: a scroll to a verse landed
	/// on it and then dropped back 420 pt after a bigger font (iOS 27.2, iPhone 18 Pro) and 50 pt after a resize (CI, iOS 18.5).
	/// New text or another width (a resize, other insets) forgets it, as the old measure no longer holds.
	private var measured: (height: CGFloat, width: CGFloat)?

	/// Gives the content at least `height`, the text having been laid out that far at the current width, and keeps it so.
	package func keepHeight(atLeast height: CGFloat) {
		let width = textContainer.size.width
		measured = (max(height, measured?.width == width ? measured!.height : 0), width)
		if contentSize.height < height { contentSize = CGSize(width: contentSize.width, height: height) }
	}

	package override var contentSize: CGSize {
		get { super.contentSize }
		set {
			var size = newValue
			if let measured, measured.width == textContainer.size.width, size.height < measured.height { size.height = measured.height }
			super.contentSize = size
		}
	}

	package override var attributedText: NSAttributedString! {
		didSet { measured = nil }
	}

	package override func copy(_ sender: Any?) {
		guard let text = copyText?() else { return super.copy(sender) }
		UIPasteboard.general.string = text
	}
}

#endif

// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

import Foundation
import Observation
import eBiblia

// The contract between a host app and a scripture viewer. Foundation and eBiblia's model only: the iOS viewer (UIKit, TextKit 2)
// takes these values, and the Android viewer (Compose) the same names written in Kotlin (`Android/scriptureviewer`, package
// `scripture.viewer`), so a host written for one reads the same on the other. The reader draws and scrolls text and reports; it opens
// no screen, resolves no lookup and keeps no preference.

/// How the text looks. A value, not a platform theme: each platform turns it into its own fonts and colours.
/// The page the text is on by day (0.2.8 on iOS, 0.2.10 on Android): white, sepia (a light brown) or grey. Night mode keeps its black page whatever is chosen. Each
/// page has its own text colour, and on sepia and grey the red letters, the markers and the links are a shade deeper, so that each reads
/// at least as well as it does on white. Colours are `#RRGGBB`, the same on every platform.
public enum ScriptureViewerPage: String, Sendable, CaseIterable {
    case white
    case sepia
    case grey

    public var backgroundHex: String {
        switch self {
        case .white: return "#FFFFFF"
        case .sepia: return "#F4ECD8"
        case .grey: return "#E6E6E6"
        }
    }

    public var textHex: String {
        switch self {
        case .white: return "#000000"
        case .sepia: return "#5B4636"
        case .grey: return "#1C1C1E"
        }
    }

    /// The words of Christ.
    public var redLetterHex: String { self == .white ? "#D03030" : "#B42828" }
    /// Strong's, morphology, footnote and cross-reference markers.
    public var markerHex: String { self == .white ? "#808080" : "#707070" }
    public var linkHex: String { self == .white ? "#FF00FF" : "#C000C0" }
}

public struct ScriptureViewerTheme: Equatable, Sendable {
    public var nightMode: Bool
    /// The page by day; night mode ignores it.
    public var page: ScriptureViewerPage
    public var fontName: String
    /// In CSS points, as the preference stores it.
    public var fontSize: Double
    /// The wider layout: an iPad, or a tablet.
    public var isWide: Bool
    public var rightToLeft: Bool
    /// Replaces the classic rules when set.
    public var styleSheet: EbStyleSheet?
    /// Words that carry a Strong's number or a morphology code are drawn as links, a quiet underline in the marker colour, so
    /// the reader sees they can be tapped (PocketSword plan D264, D269). The text does not change.
    public var lexicalLinks: Bool

    public init(nightMode: Bool = false, fontName: String = "Helvetica Neue", fontSize: Double = 14, isWide: Bool = false,
                rightToLeft: Bool = false, styleSheet: EbStyleSheet? = nil, page: ScriptureViewerPage = .white,
                lexicalLinks: Bool = false) {
        self.nightMode = nightMode
        self.lexicalLinks = lexicalLinks
        self.page = page
        self.fontName = fontName
        self.fontSize = fontSize
        self.isWide = isWide
        self.rightToLeft = rightToLeft
        self.styleSheet = styleSheet
    }
}

/// What is marked in the text, apart from the selection.
public struct ScriptureHighlights: Equatable, Sendable {
    public struct Verse: Equatable, Sendable {
        public var verse: Int
        public var hexColour: String
        public init(verse: Int, hexColour: String) {
            self.verse = verse
            self.hexColour = hexColour
        }
    }
    /// A range of the text on show, in UTF-16 offsets. One outside the text is not painted.
    public struct Mark: Equatable, Sendable {
        public var start: Int
        public var length: Int
        public init(start: Int, length: Int) {
            self.start = start
            self.length = length
        }
    }
    /// A bookmark's verses, each in its folder's colour.
    public var bookmarks: [Verse]
    /// What the search a result was chosen from found in this text, as the host's library gives it. The ranges are of this text as
    /// presented: a text shown another way (Strong's numbers on, say) needs its own.
    public var searchMarks: [Mark]

    public init(bookmarks: [Verse] = [], searchMarks: [Mark] = []) {
        self.bookmarks = bookmarks
        self.searchMarks = searchMarks
    }
}

/// An item the host adds to the selection menu (Add Bookmark, Copy verses…). The reader shows it and reports the choice.
public struct ScriptureMenuItem: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

/// How the reader is set up. Everything has a sensible default.
public struct ScriptureViewerConfiguration: Equatable, Sendable {
    /// Space the host's bars cover, which the text scrolls under and keeps clear of.
    public var topInset: Double
    public var bottomInset: Double
    /// Scrolls itself (a chapter), or sizes to its text (a note in a pane).
    public var scrolls: Bool
    /// A pull past the top or the end asks for the previous or the next chapter.
    public var pullChangesChapter: Bool
    /// Items added to the selection menu, in order, where the platform puts its own.
    public var menuItems: [ScriptureMenuItem]
    /// Report `dragEnded` when the reader lets go of a drag that did not pull past an end (Automatic Fullscreen goes fullscreen on it).
    public var reportsDragEnd: Bool
    /// The host shows its own menu for a selection: the platform's selection menu (and `menuItems` in it) is not shown, and
    /// `onSelectionMenu` is sent when it would have been. iOS from 0.2.7, Android from 0.2.11.
    public var hostSelectionMenu: Bool
    /// Scrolling up asks for the host's hidden bars back (`onChromeRequest`). Off (0.2.12), only a push past the end of the text or a
    /// pull at its top asks; the host brings the bars back in its own way too (a grab handle) and tells the controller (`barWasShown()`).
    public var barShowsOnScrollUp: Bool
    /// A push past the end of the text (on a text too short to scroll, any push up) shows or hides the host's bars. Off (0.2.12), it does
    /// neither; scrolling and a pull at the top go on as before.
    public var barFollowsPushPastEnd: Bool
    /// A pull down past the top of the text (on a text too short to scroll, any pull down) toggles the host's bars, as a push past the
    /// end does: shown if hidden, hidden if shown (0.2.13). Off (the default), the pull only shows them.
    public var barTogglesOnPullAtTop: Bool

    public init(topInset: Double = 0, bottomInset: Double = 0, scrolls: Bool = true, pullChangesChapter: Bool = false,
                menuItems: [ScriptureMenuItem] = [], reportsDragEnd: Bool = false, hostSelectionMenu: Bool = false,
                barShowsOnScrollUp: Bool = true, barFollowsPushPastEnd: Bool = true, barTogglesOnPullAtTop: Bool = false) {
        self.topInset = topInset
        self.bottomInset = bottomInset
        self.scrolls = scrolls
        self.pullChangesChapter = pullChangesChapter
        self.menuItems = menuItems
        self.reportsDragEnd = reportsDragEnd
        self.hostSelectionMenu = hostSelectionMenu
        self.barShowsOnScrollUp = barShowsOnScrollUp
        self.barFollowsPushPastEnd = barFollowsPushPastEnd
        self.barTogglesOnPullAtTop = barTogglesOnPullAtTop
    }
}

/// What the reader has selected: UTF-16 offsets into the text, and the verses they touch.
public struct ScriptureSelection: Equatable, Sendable {
    public var start: Int
    public var length: Int
    public var verses: ClosedRange<Int>?
    public init(start: Int, length: Int, verses: ClosedRange<Int>?) {
        self.start = start
        self.length = length
        self.verses = verses
    }
}

/// Gestures the host may give a meaning to (fullscreen, next chapter, the module list). A plain tap is one on text that is not a
/// tap target; a tap on a verse number, a word or a link is `onTap`.
public enum ScriptureViewerGesture: Sendable {
    case plainTap, twoFingerTap, swipeLeft, swipeRight, threeFingerDrag
    /// The reader let go of a drag (only reported when the configuration asks for it).
    case dragEnded
}

public enum ScriptureViewerPull: Sendable {
    case previousChapter, nextChapter
}

/// The reader's wish for the host's bars: sent as the text scrolls (the rule that down hides and up shows), when a tap on the text sends
/// them away or a tap or a touch near the bottom brings them back. The host decides whether to obey.
public enum ScriptureViewerChromeRequest: Sendable {
    case show, hide
}

/// What the reader reports. Every one is optional; all run on the main actor.
public struct ScriptureViewerEvents: Sendable {
    /// Scrolled: the offset and the verse at the top.
    public var onScroll: (@MainActor @Sendable (_ offset: Double, _ verse: Int) -> Void)?
    /// The last of the text came into view (a reading plan counts a day as read from it).
    public var onReachedEnd: (@MainActor @Sendable () -> Void)?
    /// A tap on a verse number, a word, a note letter or a link, with where it was and what the markup said about it.
    public var onTap: (@MainActor @Sendable (EbTapTarget) -> Void)?
    public var onGesture: (@MainActor @Sendable (ScriptureViewerGesture) -> Void)?
    public var onPull: (@MainActor @Sendable (ScriptureViewerPull) -> Void)?
    public var onChromeRequest: (@MainActor @Sendable (ScriptureViewerChromeRequest) -> Void)?
    /// The selection changed (nil: nothing is selected).
    public var onSelectionChange: (@MainActor @Sendable (ScriptureSelection?) -> Void)?
    /// A menu item of the configuration was chosen, with the selection it was chosen on.
    public var onMenuItem: (@MainActor @Sendable (_ id: String, _ selection: ScriptureSelection) -> Void)?
    /// The platform would show its selection menu now (the reader has finished selecting), and the configuration's `hostSelectionMenu`
    /// asks the host to show its own: the selection it is for. The controller's `frameOfSelection()` says where it is (on Android, the Compose
    /// package's extension, 0.2.11).
    public var onSelectionMenu: (@MainActor @Sendable (_ selection: ScriptureSelection) -> Void)?
    /// With `hostSelectionMenu`: the platform would put its selection menu away now, while the reader changes the selection: on iOS as a
    /// touch on the text begins with something selected (a handle taken up, a scroll), on Android as a dragged handle moves the selection.
    /// The host's menu goes until the next `onSelectionMenu`, which comes as the reader lets go (0.3.3).
    public var onSelectionMenuHide: (@MainActor @Sendable () -> Void)?

    /// Asked, not told: whether the bars may be sent away by a tap on the text (the host has bars, none is hidden for another reason such as full
    /// screen or an open pane). Without an answer the viewer never hides the bars by a tap; it still follows the scroll rule. The iOS viewer
    /// no longer asks (0.2.8): its bars follow the scroll and a push past the end, not a tap. The Android viewer no longer asks either (0.2.10).
    public var canHideChrome: (@MainActor @Sendable () -> Bool)?
    /// The selection menu's Share was chosen: the text as the reader copies it. Without this the viewer shows its platform's own share sheet.
    public var onShare: (@MainActor @Sendable (_ text: String) -> Void)?

    /// Asked, not told: the reference line put above copied text for these verses ("John 3:16–18 (KJV)"), or nil for none.
    public var referenceLine: (@MainActor @Sendable (_ verses: ClosedRange<Int>) -> String?)?

    public init() {}
}

/// The platform view implements this; the controller forwards to it.
@MainActor
public protocol ScriptureViewerDriver: AnyObject {
    func scroll(toVerse verse: Int, animated: Bool)
    func scroll(toOffset offset: Double, animated: Bool)
    /// Keeps the character at a UTF-16 offset of the text in view, above `coveredBelow` points at the foot of the view that the host is
    /// about to cover (a pane rising over or under the text): scrolls only as far as that needs, and not at all when it already shows.
    func reveal(textOffset: Int, coveredBelow: Double, animated: Bool)
    func focus(verse: Int)
    func clearFocus()
    func clearSelection()
    /// The host brought its bars back by itself: the scroll rule starts again from here, so scrolling down hides them again.
    func barWasShown()
    /// The host sent its bars away by itself: the scroll rule counts them as hidden, so a push or a pull brings them back.
    func barWasHidden()
}

extension ScriptureViewerDriver {
    /// Added in 0.3.1: a driver written for 0.3.0 (a host's test double) keeps compiling, and ignores it. The package's own views do it.
    /// Nonisolated, as it touches nothing, so it stands in for any conformance.
    public nonisolated func reveal(textOffset: Int, coveredBelow: Double, animated: Bool) {}
}

/// What the host holds on to: commands for the reader, and what the reader last said, observable by the host's views.
///
/// A view applies a new text a moment after the host sets it (SwiftUI and Compose both update state on their next turn), so commands the host
/// sends in between would act on the old text. The host says `willShowNewText()` when it changes the text or the theme; commands are then held
/// until the view says `textWasShown()`, and run in order.
@MainActor
@Observable
public final class ScriptureViewerController {
    public private(set) var currentVerse = 0
    public private(set) var scrollOffset = 0.0
    public private(set) var selection: ScriptureSelection?
    public private(set) var focusedVerse: Int?
    public private(set) var isAtEnd = false

    /// Set by the platform view when it is made.
    public weak var driver: ScriptureViewerDriver?

    private var awaitingText = false
    private var held: [(ScriptureViewerDriver) -> Void] = []

    public init() {}

    public func scroll(toVerse verse: Int, animated: Bool = false) { send { $0.scroll(toVerse: verse, animated: animated) } }
    public func scroll(toOffset offset: Double, animated: Bool = false) { send { $0.scroll(toOffset: offset, animated: animated) } }
    /// Keeps a spot of the text in view when the host is about to cover the foot of the viewer (0.3.1): the character at `textOffset` (a
    /// tap's `TapContext.offset`) stays above the `coveredBelow` points the host's pane will take. Nothing moves when it already would.
    public func reveal(textOffset: Int, coveredBelow: Double = 0, animated: Bool = true) {
        send { $0.reveal(textOffset: textOffset, coveredBelow: coveredBelow, animated: animated) }
    }
    public func focus(verse: Int) { focusedVerse = verse; send { $0.focus(verse: verse) } }
    public func clearFocus() { focusedVerse = nil; send { $0.clearFocus() } }
    public func clearSelection() { send { $0.clearSelection() } }
    /// The host brought its bars back by itself (a grab handle, 0.2.12): the viewer counts them as shown, so scrolling down sends them
    /// away again and a push past the end hides them. Sent at once, not held for a new text (a new text settles the bars anyway).
    public func barWasShown() { driver?.barWasShown() }
    /// The host sent its bars away by itself (the book navigator opened, 0.2.13): the viewer counts them as hidden, so the next push past
    /// the end or pull at the top brings them back. Sent at once, as `barWasShown()`.
    public func barWasHidden() { driver?.barWasHidden() }

    private func send(_ command: @escaping (ScriptureViewerDriver) -> Void) {
        if awaitingText {
            held.append(command)
        } else if let driver {
            command(driver)
        }
    }

    /// The host is about to change the text or the theme: hold commands until it is on show. Commands held for an earlier text are dropped.
    public func willShowNewText() {
        awaitingText = true
        held.removeAll()
        focusedVerse = nil
    }

    /// The platform view has put the text on show: run what was held.
    public func textWasShown() {
        guard awaitingText else { return }
        awaitingText = false
        let commands = held
        held.removeAll()
        guard let driver else { return }
        for command in commands { command(driver) }
    }

    // The platform view reports through these.
    public func update(scrollOffset: Double, verse: Int, atEnd: Bool) {
        self.scrollOffset = scrollOffset
        currentVerse = verse
        isAtEnd = atEnd
    }
    public func update(selection: ScriptureSelection?) { self.selection = selection }
}

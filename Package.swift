// swift-tools-version: 6.0
// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
import PackageDescription

let package = Package(
    name: "ScriptureViewer",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        // The viewer: the reading surface in UIKit (iOS) over eBiblia's text model (`EbScriptureText`), and the contract a host talks to
        // it through. `import ScriptureViewer` gives eBiblia's types too.
        .library(name: "ScriptureViewer", targets: ["ScriptureViewer"]),
    ],
    dependencies: [
        // The text model, its rules and the style sheet (0.7.0: ScriptureViewer's own model left for eBiblia's). Up to the next minor
        // version, as eBiblia's API may still change between minor versions.
        .package(url: "https://github.com/logoshub-org/eBiblia.git", .upToNextMinor(from: "0.8.0")),
    ],
    targets: [
        // The contract (Foundation) on every platform; the UIKit viewer on iOS only, its files empty on macOS (`#if canImport(UIKit)`).
        // Written in Swift 5 language mode.
        .target(
            name: "ScriptureViewer",
            dependencies: [.product(name: "eBiblia", package: "eBiblia")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // The contract's rules that need no view: the controller holding commands for a new text, and the bar's scroll rule.
        .testTarget(
            name: "ScriptureViewerContractTests",
            dependencies: ["ScriptureViewer"]
        ),
        // Keeps the package what it claims to be: a small public surface, MPL-2.0 headers, no host names.
        .testTarget(
            name: "PackageGuardTests"
        ),
        // The iOS viewer in a window: scrolling to a verse, the verse at the top, a resize, a theme change, the end, gestures, the
        // selection menu, the styler against its golden file. UIKit, so the files are empty on macOS and Linux (`#if canImport(UIKit)`);
        // they run on the iOS simulator. Its chapters are eBiblia's text JSON (Fixtures/README.md).
        .testTarget(
            name: "ScriptureViewerTests",
            dependencies: ["ScriptureViewer"],
            exclude: ["Fixtures"],   // the chapters and the styler's golden file, read by path
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)

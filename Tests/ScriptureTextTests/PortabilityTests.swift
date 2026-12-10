// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

import Foundation
import Testing

struct PortabilityTests {

    /// The portable targets must stay free of UIKit/AppKit, NSAttributedString and any third-party library
    /// (plan §4 layering rule): they import Foundation only, so they can move to any platform Swift runs on. The one UIKit target,
    /// `ScriptureViewer`, is the iOS renderer and is left out; nothing portable may depend on it.
    @Test func sourcesImportNoPlatformUIFrameworks() throws {
        let sourcesDirectory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // ScriptureTextTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
            .appendingPathComponent("Sources")
        let files = try #require(FileManager.default.enumerator(at: sourcesDirectory, includingPropertiesForKeys: nil))
        var checked = 0
        for case let url as URL in files where url.pathExtension == "swift" && !url.path.contains("/Sources/ScriptureViewer/") {
            let source = try String(contentsOf: url, encoding: .utf8)
            #expect(!source.contains("import UIKit"), "\(url.lastPathComponent)")
            #expect(!source.contains("import AppKit"), "\(url.lastPathComponent)")
            #expect(!source.contains("NSAttributedString"), "\(url.lastPathComponent)")
            #expect(!source.contains("import SwiftSoup"), "\(url.lastPathComponent)")
            checked += 1
        }
        #expect(checked >= 3)
    }

    /// No portable target depends on the UIKit one.
    @Test func noPortableTargetDependsOnTheViewer() throws {
        let manifest = try String(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Package.swift"), encoding: .utf8)
        // each `.target(` or `.testTarget(` block, up to the next one; the targets end where the manifest's Skip section starts (which
        // names the SwiftUI wrapper's target to give it SkipUI, not as a dependency)
        let targets = manifest.components(separatedBy: "// MARK: Skip")[0]
        let blocks = targets.components(separatedBy: ".target(").dropFirst().flatMap { $0.components(separatedBy: ".testTarget(") }
        var checked = 0
        // the viewer, its SwiftUI wrapper for Skip apps (ScriptureViewerSkipUI, Android only), and the viewer's own tests
        for block in blocks where !block.contains("name: \"ScriptureViewer\"") && !block.contains("name: \"ScriptureViewerSkipUI\"")
            && !block.contains("name: \"ScriptureViewerTests\"") {
            #expect(!block.contains("\"ScriptureViewer\""), "a portable target depends on the viewer")
            checked += 1
        }
        #expect(checked == 3)   // ScriptureText, its tests, the package guard
    }
}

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

/// Pictures to look at, not a check: each encoded text (`.ebtx`) in the folder `SCRIPTURE_VISUAL_DIR` names is shown in
/// the reader's view, a phone's width and the default theme, and the whole chapter is saved beside it as a PNG. Skipped
/// unless the folder is given (`TEST_RUNNER_SCRIPTURE_VISUAL_DIR=<folder> xcodebuild test …`).
@MainActor
final class VisualSheetTests: XCTestCase {

	func testDrawEachEncodedTextInTheFolder() throws {
		guard let folder = ProcessInfo.processInfo.environment["SCRIPTURE_VISUAL_DIR"], !folder.isEmpty else {
			throw XCTSkip("SCRIPTURE_VISUAL_DIR not set")
		}
		let files = try FileManager.default.contentsOfDirectory(atPath: folder).filter { $0.hasSuffix(".ebtx") }.sorted()
		XCTAssertFalse(files.isEmpty, "no .ebtx files in \(folder)")
		for file in files {
			let data = try Data(contentsOf: URL(fileURLWithPath: folder).appendingPathComponent(file))
			let text = try ScriptureText(encoded: data)
			let image = draw(text, width: 390)
			let png = try XCTUnwrap(image.pngData())
			let out = URL(fileURLWithPath: folder).appendingPathComponent((file as NSString).deletingPathExtension + ".png")
			try png.write(to: out)
		}
	}

	/// The whole text, laid out at `width`, as an image.
	private func draw(_ text: ScriptureText, width: CGFloat) -> UIImage {
		let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
		let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
		window.frame = CGRect(x: 0, y: 0, width: width, height: 844)
		let view = ScriptureTextView(frame: window.bounds)
		window.addSubview(view)
		window.isHidden = false
		view.display(text, theme: ScriptureTextTheme())
		view.layoutIfNeeded()
		// Grow the view until it holds the whole text, so every line is laid out and drawn.
		let textView = view.scrollView as! UITextView
		var height: CGFloat = 0
		for _ in 0..<8 {
			if let layout = textView.textLayoutManager { layout.ensureLayout(for: layout.documentRange) }
			let content = min(max(textView.contentSize.height, 200), 30000)
			if abs(content - height) < 1 { break }
			height = content
			window.frame.size.height = height
			view.frame = window.bounds
			view.layoutIfNeeded()
		}
		textView.setContentOffset(.zero, animated: false)
		view.layoutIfNeeded()
		RunLoop.main.run(until: Date().addingTimeInterval(0.6))   // the view's own deferred work, and a frame drawn
		let renderer = UIGraphicsImageRenderer(bounds: view.bounds)
		let image = renderer.image { context in view.layer.render(in: context.cgContext) }
		window.isHidden = true
		return image
	}
}
#endif

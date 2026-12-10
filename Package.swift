// swift-tools-version: 6.0
// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0
import PackageDescription

let package = Package(
    name: "ScriptureViewer",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        // The component: the reading surface in UIKit (iOS) with the portable core under it. `import ScriptureViewer` gives the text
        // view, the viewer and the model they show; `ScriptureText` is the model alone.
        .library(name: "ScriptureViewer", targets: ["ScriptureViewer"]),
        // Android only: the viewer as a SwiftUI view, for a Skip app whose shared screens are SwiftUI (its body is the Compose viewer).
        // The only product that needs SkipUI; empty on iOS and macOS, where `ScriptureViewer` is the SwiftUI view.
        .library(name: "ScriptureViewerSkipUI", targets: ["ScriptureViewerSkipUI"]),
        // The model: text, spans, verse ranges, word anchors, paragraph roles, style sheet, passage identity, and encoded text read into
        // it (0.4.0: the host's library parses and presents; the package shows). Foundation only.
        .library(name: "ScriptureText", targets: ["ScriptureText"]),
    ],
    // Skip (https://skip.dev) transpiles the library targets to Kotlin for Android at build time (plan D158): see the end of this file.
    dependencies: [
        .package(url: "https://github.com/skiptools/skip.git", from: "1.9.20"),
        .package(url: "https://github.com/skiptools/skip-foundation.git", from: "1.4.9"),
        .package(url: "https://github.com/skiptools/skip-model.git", from: "1.8.1"),
        .package(url: "https://github.com/skiptools/skip-ui.git", from: "1.66.0"),
    ],
    targets: [
        // UIKit, iOS only: on macOS and Linux the files are empty (`#if canImport(UIKit)`). Written in Swift 5 language mode.
        .target(
            name: "ScriptureViewer",
            dependencies: ["ScriptureText"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "ScriptureViewerSkipUI",
            dependencies: ["ScriptureViewer", "ScriptureText"]
        ),
        .target(
            name: "ScriptureText"
        ),
        .testTarget(
            name: "ScriptureTextTests",
            dependencies: ["ScriptureText"]
        ),
        // Keeps the package what it claims to be: a small public surface, Apache-2.0 headers, no engine or app names.
        .testTarget(
            name: "PackageGuardTests"
        ),
        // The iOS viewer in a window: scrolling to a verse, the verse at the top, a resize, a theme change, the end, gestures, the
        // selection menu, the styler against its golden file. UIKit, so the files are empty on macOS and Linux (`#if canImport(UIKit)`);
        // they run on the iOS simulator. Its chapters are encoded text, made by the host's library (Fixtures/README.md).
        .testTarget(
            name: "ScriptureViewerTests",
            dependencies: ["ScriptureViewer", "ScriptureText"],
            exclude: ["Fixtures"],   // the encoded chapters and the styler's golden file, read by path
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)

// MARK: Skip
//
// Every library target is a Skip module: the skipstone plugin writes its Kotlin and a Gradle project when the
// package is built (nothing of Skip runs in an iOS app: on iOS the Skip libraries are the platform's own types). Each target's `Skip/`
// folder holds its skip.yml; the viewer's also links the Android viewer's Kotlin (`../Android/scriptureviewer`), which its
// `#if SKIP` branch shows. The model needs SkipModel for the viewer controller's Observation; only the SwiftUI wrapper (ScriptureViewerSkipUI) needs SkipUI.
for target in package.targets where target.type == .regular {
    target.dependencies.append(Target.Dependency.product(name: "SkipFoundation", package: "skip-foundation"))
    if target.name == "ScriptureText" { target.dependencies.append(Target.Dependency.product(name: "SkipModel", package: "skip-model")) }
    if target.name == "ScriptureViewerSkipUI" { target.dependencies.append(Target.Dependency.product(name: "SkipUI", package: "skip-ui")) }
    var plugins: [Target.PluginUsage] = target.plugins ?? []
    plugins.append(Target.PluginUsage.plugin(name: "skipstone", package: "skip"))
    target.plugins = plugins
}

// Setting the SKIP_ZERO=1 environment strips out the Skip plugin and all Skip dependencies: a plain Swift package, for builds that
// need no Android (an iOS-only host may set it). Skip's own pattern (`skip init --zero`).
if Context.environment["SKIP_ZERO"] ?? "0" != "0" {
    package.targets.forEach { target in
        target.plugins?.removeAll(where: {
            if case .plugin(let name, _) = $0 { return name == "skipstone" } else { return false }
        })
        target.dependencies.removeAll(where: { dependency in
            if case .productItem(_, let package, _, _) = dependency {
                return package == "skip" || package?.hasPrefix("skip-") == true
            } else {
                return false
            }
        })
    }
    package.dependencies.removeAll(where: { dependency in
        if case .sourceControl(_, let url, _) = dependency.kind { return url.hasPrefix("https://github.com/skiptools/") } else { return false }
    })
}

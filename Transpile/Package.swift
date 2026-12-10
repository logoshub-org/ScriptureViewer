// swift-tools-version: 6.1
// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0
//
// The Kotlin parity tests of the package above (..), which is a Skip package: its library targets are transpiled to Kotlin (plan
// D158). This package holds only tests, so that the package above stays free of Skip's test machinery; a user of that package never
// sees it (SwiftPM resolves only the package at the repository root). `swift test` runs each test as Swift on macOS and, through Skip,
// as Kotlin on a JVM Android runtime (Gradle, a JDK and the Android SDK needed).
import PackageDescription

let skipstone: Target.PluginUsage = .plugin(name: "skipstone", package: "skip")

func core(_ name: String) -> Target.Dependency { .product(name: name, package: "ScriptureViewer") }

let package = Package(
    name: "ScriptureTranspile",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14)],
    dependencies: [
        .package(path: ".."),
        .package(url: "https://github.com/skiptools/skip.git", from: "1.9.20"),
    ],
    targets: [
        // Encoded text read into the model (0.4.0), and what a viewer asks of the model.
        .testTarget(name: "ScriptureTextTests", dependencies: [core("ScriptureText"), .product(name: "SkipTest", package: "skip")],
                    resources: [.process("Resources")], plugins: [skipstone]),
    ]
)

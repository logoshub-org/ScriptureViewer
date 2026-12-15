# Contributing to ScriptureViewer

Thank you for helping with ScriptureViewer. It is a native scripture reader view for SwiftUI apps on iOS and Compose apps on Android, over [eBiblia](https://github.com/logoshub-org/eBiblia)'s text model, maintained by Logos Hub Ltd. Bug reports, fixes and improvements are all welcome.

## Before you start

- **Bugs and ideas:** open an issue first, so we can agree on the approach before you put time into it. For a bug, say which viewer (iOS or Android), the device and system version, and the steps to reproduce it.

- **Larger changes:** discuss them in an issue before opening a pull request, especially a change to the viewer's inputs and events ([ScriptureViewerContract.md](ScriptureViewerContract.md)).

- **Where a change belongs:** the text model, its rules and the parsing of modules are eBiblia's; changes to them belong in [eBiblia](https://github.com/logoshub-org/eBiblia). ScriptureViewer draws the text and reports what the reader does with it.

## The contributor licence agreement

Before we can merge your first pull request, you need to sign the [Contributor Licence Agreement](CLA.md). A bot asks you on the pull request; signing takes one comment, and you only do it once.

You keep the copyright in your work. The agreement gives Logos Hub a licence to include it in ScriptureViewer and to keep distributing the package, and works that use it, under licence terms it may choose in future.

## Licence

ScriptureViewer is licensed under the [Mozilla Public License, version 2.0](LICENSE) (MPL-2.0). [NOTICE](NOTICE) lists the third-party material it uses and its licences.

## Building and testing

The steps are in [Instructions.md](Instructions.md#tests) and [Android/README.md](Android/README.md). Run the tests for the viewer you changed before you open a pull request:

- **Mac:** `swift test`, the quickest while working: the contract and the package's guards.

- **iOS:** `xcodebuild test -scheme ScriptureViewer -destination 'platform=iOS Simulator,name=…'`, which also runs the viewer in a window.

- **Android:** from `Android/`, after `tools/fetch-ebiblia.sh`, `./gradlew :scriptureviewer:testDebugUnitTest` for the contract on the JVM, and `./gradlew :scriptureviewer:connectedDebugAndroidTest` on a device or emulator for the viewer.

If your change affects both viewers, make it in both: they share one contract, and a change to one usually needs the same change in the other.

## Rules for changes

- **File headers.** Every source file starts with the licence identifier, a copyright line and MPL-2.0's notice. A new file you write:

  ```
  // SPDX-License-Identifier: MPL-2.0
  // Copyright (C) 2026 Your Name
  //
  // This Source Code Form is subject to the terms of the Mozilla Public
  // License, v. 2.0. If a copy of the MPL was not distributed with this
  // file, You can obtain one at https://mozilla.org/MPL/2.0/.
  ```

  (with `#` comments where the file's format needs them). When you change an existing file, keep its header; you may add your own copyright line under it for a substantial change. Files from other projects keep their own headers unchanged. The package's guard tests check the headers.

- **The viewer's boundary.** The viewer opens no screens, reads no preferences, resolves no look-ups and searches for nothing; the app that embeds it does those. Keep it that way: a change that needs one of these is a new input or event in the contract.

- **Dependencies.** Ask in an issue before adding one. eBiblia is the Swift package's one dependency, and a new one must be permissive (MIT, BSD, Apache-2.0 and the like).

- **Docs.** A change to an input or event changes [ScriptureViewerContract.md](ScriptureViewerContract.md) in the same pull request, and a change to how the package is used changes [Instructions.md](Instructions.md).

- **Module text.** Never commit text from SWORD modules or other Bibles that are not freely redistributable. The test fixtures are made from public-domain text or text written for the project.

- **One change per pull request.** Keep unrelated changes in separate pull requests, and say in the description what changed and how you tested it.

## Conduct

Be kind and patient with one another. Discussion should stay on the work; personal attacks and harassment are not accepted, and the maintainers may remove comments or contributors that break this.

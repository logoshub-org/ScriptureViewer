// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// What the parsers gave for each chapter of the local corpus and each set of options, kept as hashes (PocketSword plan D269), so
// that the parse-once path stays checked against the parsers as they were after the parse with options is gone. Local only:
// the files live beside the corpus (`PRESENT_DIGESTS`, a folder in the dumps repository), never in this repository.

import Foundation
import ScriptureText

public final class ModelDigests {
    private let url: URL
    /// Each key's digests in the order they were written: a dictionary may hold one key twice (OSHM, StrongsRealHebrew).
    private var stored: [String: [String]] = [:]
    private var taken: [String: Int] = [:]
    private var recorded: [String] = []
    public private(set) var missing = 0

    /// The digests of one module under `PRESENT_DIGESTS`, or nil when that is not set.
    public init?(suite: String, module: String) {
        guard let directory = ProcessInfo.processInfo.environment["PRESENT_DIGESTS"] else { return nil }
        url = URL(fileURLWithPath: directory).appendingPathComponent(suite + "-" + module + ".txt")
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            for line in text.split(separator: "\n") {
                let parts = line.split(separator: "\t", maxSplits: 1)
                if parts.count == 2 { stored[String(parts[0]), default: []].append(String(parts[1])) }
            }
        }
    }

    /// Whether the folder held this module's digests when it was opened.
    public var hasStored: Bool { !stored.isEmpty }

    /// FNV-1a (64 bits) of the model's JSON with sorted keys: equal models, equal digests.
    public static func digest(_ model: ScriptureText) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = (try? encoder.encode(model)) ?? Data()
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }

    /// Notes what the parser gave for `key`, to be saved.
    public func record(_ key: String, _ model: ScriptureText) {
        recorded.append(key + "\t" + Self.digest(model))
    }

    /// Whether `model` is what was saved for `key` (for a key asked again, what was saved for it next); nil when nothing was.
    public func matches(_ key: String, _ model: ScriptureText) -> Bool? {
        let index = taken[key, default: 0]
        guard let list = stored[key], index < list.count else { missing += 1; return nil }
        taken[key] = index + 1
        return list[index] == Self.digest(model)
    }

    /// Writes what was recorded, replacing the module's file.
    public func save() throws {
        guard !recorded.isEmpty else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (recorded.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}

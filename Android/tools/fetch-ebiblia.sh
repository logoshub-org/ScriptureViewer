#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Copyright (C) 2026 Logos Hub Ltd
#
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Fetches eBiblia's Android library (a release's eBiblia-android-<version>-maven.zip: org.logoshub:ebiblia and org.logoshub:ebiblia-okhttp)
# into a local Maven folder that the Gradle build reads (~/.cache/scriptureviewer/ebiblia-<version>/maven). Run it once, and again when the
# version changes: here (with the release asset's checksum) and in ../gradle.properties (ebibliaVersion), which must agree.

set -e
VERSION=0.8.2
REPOSITORY=logoshub-org/eBiblia
ASSET="eBiblia-android-$VERSION-maven.zip"
# SHA-256 of the release asset (the release publishes no checksum of it), checked on every download. Empty: the download's is printed, to be recorded here.
SHA256=67bec0142cd8d1de32b8ad10bb56f7c9ec121b844eb7ed98a00bab3419d3bcd6
PROPERTIES="$(dirname "$0")/../gradle.properties"
GRADLE_VERSION=$(sed -n 's/^ebibliaVersion=//p' "$PROPERTIES")
if [ "$GRADLE_VERSION" != "$VERSION" ]; then
	echo "gradle.properties names eBiblia $GRADLE_VERSION and this script $VERSION: make them the same" >&2; exit 1
fi
DEST="$HOME/.cache/scriptureviewer/ebiblia-$VERSION"
if [ -d "$DEST/maven/org/logoshub/ebiblia/$VERSION" ]; then echo "eBiblia $VERSION is already in $DEST"; exit 0; fi
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
curl -fL -o "$WORK/$ASSET" "https://github.com/$REPOSITORY/releases/download/$VERSION/$ASSET"
SUM=$(shasum -a 256 "$WORK/$ASSET" | cut -d' ' -f1)
if [ -z "$SHA256" ]; then
	echo "SHA-256 of $ASSET: $SUM (record it in SHA256 in this script)"
elif [ "$SUM" != "$SHA256" ]; then
	echo "checksum mismatch for the eBiblia $VERSION maven zip" >&2; exit 1
fi
mkdir -p "$DEST/maven"
unzip -q "$WORK/$ASSET" -d "$DEST/maven"
echo "eBiblia $VERSION is in $DEST"

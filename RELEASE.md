# Releasing ScriptureViewer

A release is a git tag and a GitHub release. The tag is the Swift package's version (Swift Package Manager pins it); the release carries the
Android library, `org.logoshub:scriptureviewer`, as a Maven folder zipped with its SHA-256, which the release workflow builds from the tag's
commit. The only files that repeat the version are `README.md` and `Instructions.md`, in the install line (`exact: "…"`): change both before
the release commit. eBiblia's version is named in `Package.swift` (the lowest it takes), `Android/gradle.properties` (`ebibliaVersion`, what
the Android library is built on and its POM names) and `Android/tools/fetch-ebiblia.sh` (with its checksum).

## Version

`MAJOR.MINOR.PATCH`, with no `v` in front (Swift Package Manager wants plain semver): `0.3.1`, `0.3.2`.

- Patch (`0.3.1` → `0.3.2`): fixes; no change a host sees in the API.
- Minor (`0.3.x` → `0.4.0`): new API, or a change a host has to adapt to (while the major is 0).

See the last one with `git tag --sort=-creatordate | head -1`.

## Steps

From the repository root, on `main`, after the tests pass (`swift test`, the iOS simulator's, and on Android the contract's and the
instrumented tests: [Instructions.md](Instructions.md#tests)):

```sh
export VERSION=0.8.0
grep -n 'exact: "' README.md Instructions.md     # both must say the new version
git add -A
git commit -m "ScriptureViewer $VERSION: <what it brings>"
git push origin main
gh workflow run release.yml -f version=$VERSION   # tags the commit and publishes the release, with the Android library
```

The workflow (`.github/workflows/release.yml`) refuses a version that exists or that the install lines do not name, runs the Android
contract's tests, builds the Maven folder, tags the commit and creates the release with the zip, its SHA-256 and the AAR.

Look at `git status` before `git add -A`, so nothing unintended goes in. The commit message is the release's summary, like the earlier ones
(`git log --oneline`): `ScriptureViewer 0.3.1: a tap keeps its word in view, link underlines with gaps, offsets right on Kotlin`.

Never move or delete a pushed tag: Swift Package Manager records each tag's commit in the apps' `Package.resolved`, and a moved tag breaks
their builds. Fix a mistake with the next patch version.

## Then, in the apps

Pin the new version where ScriptureViewer is used (in PocketSword: the Xcode project and `NOTICE` on iOS; on Android the fetch script,
with the zip's SHA-256 from the release, and the Gradle dependency), and build and test both apps against it.

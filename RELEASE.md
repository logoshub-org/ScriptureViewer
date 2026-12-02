# Releasing ScriptureViewer

A release is a git tag. Apps pin the package by it (Swift Package Manager in Xcode, and PocketSword's `Shared` package for Android), so
there is no version number in any file to change.

## Version

`MAJOR.MINOR.PATCH`, with no `v` in front (Swift Package Manager wants plain semver): `0.3.1`, `0.3.2`.

- Patch (`0.3.1` → `0.3.2`): fixes; no change a host sees in the API.
- Minor (`0.3.x` → `0.4.0`): new API, or a change a host has to adapt to (while the major is 0).

See the last one with `git tag --sort=-creatordate | head -1`.

## Steps

From the repository root, on `main`, after the tests pass (`swift test`, and the iOS and Android tests if the viewer changed):

```sh
export VERSION=0.3.2
git add -A
git commit -m "ScriptureViewer $VERSION: <what it brings>"
git tag $VERSION
git push origin main $VERSION
```

Look at `git status` before `git add -A`, so nothing unintended goes in. The commit message is the release's summary, like the earlier ones
(`git log --oneline`): `ScriptureViewer 0.3.1: a tap keeps its word in view, link underlines with gaps, offsets right on Kotlin`.

Never move or delete a pushed tag: Swift Package Manager records each tag's commit in the apps' `Package.resolved`, and a moved tag breaks
their builds. Fix a mistake with the next patch version.

## Then, in the apps

Pin the new version where ScriptureViewer is used (in PocketSword: the Xcode project, `Shared`, `Study` and `ScriptureTranspile`, and
`NOTICE`), and build and test both apps against it.

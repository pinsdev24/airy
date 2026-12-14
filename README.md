<p align="center"><img src="brand/airy-light.svg" width="128" alt="Airy icon"></p>
<p align="center"><img src="brand/airy-wordmark.svg" height="56" alt="airy"></p>

A free, open-source cleaner for macOS, built natively in Swift and SwiftUI.

**Website:** <https://pinsdev24.github.io/airy/>

Airy finds caches, logs, large and duplicate files, and app leftovers. It never deletes anything: every item goes to the Trash and is listed in History, where you can put it back.

> Airy is early. Smart Scan, System Junk, Large & Old Files, Duplicates, the Uninstaller, the Space Map and History are in place.

## How Airy keeps your files safe

- **Trash only.** Cleanup uses Finder's own Trash, and History can put items back.
- **Checked twice.** Each item is checked again right before it moves: same path with no symbolic links, same volume, same file. Anything that changed since the scan is left alone.
- **Nothing in use.** Airy will not touch an app's files while any part of that app runs, or any file a running program has open. If it cannot tell, it does not touch them.
- **Duplicates keep one.** The copy you keep must still be intact before any other copy moves.
- **Nothing leaves your Mac.** No accounts, no analytics. The only network request is the update check, which Airy asks about first, and every update is signed and verified before it is unpacked.

Found a security issue? See [SECURITY.md](SECURITY.md).

## Install

Download the latest `Airy-X.Y.Z.dmg` from [Releases](https://github.com/pinsdev24/airy/releases), or use Homebrew:

```sh
brew install --cask pinsdev24/tap/airy
```

Airy updates itself. Use **Airy > Check for Updates…** to check now.

## Requirements

macOS 15 Sequoia or later, on Apple silicon or Intel. Releases are Universal apps.

## Build from source

You need Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen), which generates the Xcode project.

```sh
brew install xcodegen
make test      # engine tests
make open      # generate Airy.xcodeproj and open it in Xcode
```

Builds from source are signed ad hoc, so macOS asks for Full Disk Access again after each rebuild. Signed releases keep the grant across updates.

## Layout

| Path | What it is |
| --- | --- |
| `Packages/CleanerKit` | The engine: path safety, selection rules, cleanup, history. No UI. |
| `Airy` | The SwiftUI app. |
| `project.yml` | XcodeGen spec for `Airy.xcodeproj`, which is not committed. |
| `brand` | Icon and wordmark sources. |
| `docs` | Architecture and release notes. |
| `site` | The website, published to GitHub Pages. See `site/README.md`. |

## License

MIT. See [LICENSE](LICENSE).

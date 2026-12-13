# Architecture

Airy is a SwiftUI app on top of one engine package, `CleanerKit`. The engine has no UI and is fully unit-tested; the app only shows results and sends back the IDs the user chose.

## Safety model

This carries over the rules from the earlier Electron app, tidy-grove, whose engine was audited in December 2026.

1. **Boundaries.** Every scan runs inside a `Boundary`: a folder pinned by path, device and inode. If the folder is replaced later, every check inside it fails.
2. **Verified files.** A scan result is a `VerifiedFile`: its path, its boundary, and its `FileIdentity` (device, inode, type, size, modification and change times).
3. **IDs only.** The UI never sends paths back. `Selection.resolve` maps IDs to targets and refuses repeats, unknown IDs, items nested inside other chosen items, and a duplicate group's kept file.
4. **Check right before moving.** `Cleaner` checks each item again immediately before it moves: canonical path unchanged, every step reached without a symbolic link and on the same volume, and the same identity as at scan time.
5. **Running apps and open files.** `SystemProcesses` reads every process the user can see from the kernel (libproc), not only the apps in the Dock, so helpers and command line tools count. Items owned by an app are left alone while any program inside that app's bundle runs. Any item that a running program has open, or that holds something open (including a working folder), is left alone as `inUse`. If either list cannot be read, nothing moves.
6. **Bundles last.** An app bundle moves only after its own files did, so a partial uninstall never strands leftovers without their app.
7. **Trash and History.** Items go to the Trash through `FileManager.trashItem`. `CleanupHistory` records where each one went and which item it was (device and inode). Put Back only takes that same item from a Trash folder, only into a folder reached without symbolic links, and with an exclusive rename that never overwrites. A history file that cannot be read is kept aside, never overwritten.
8. **System apps.** Apps protected by System Integrity Protection are not offered for uninstall.
9. **Release builds.** Hardened runtime with no entitlements, so other code cannot attach to Airy or load into it and borrow its Full Disk Access. The release workflow checks this before notarizing. Screenshot mode exists in debug builds only.

## Scanners

`DiskScanner` pins the home folder and walks only inside pinned boundaries, skipping symbolic links and other volumes, and counting hard links once. Sizes are allocated bytes, which is what cleaning frees.

- **Junk:** each folder in `~/Library/Caches` (tagged with its app when one is installed, so it is skipped while that app runs), logs older than 30 days, Xcode `DerivedData/*/Build`, and the npm cache.
- **Large files:** files of 100 MB or more, and installers older than 30 days, in a personal folder (never Library, Applications, hidden folders or inside packages).
- **Duplicates:** same size, then a hash of the first and last 32 KB, then a full SHA-256, each read re-checking the file's identity. The oldest copy is kept. A copy's size is its APFS private size, so clones, which free nothing, are not offered.
- **Apps:** `.app` bundles in `/Applications` and `~/Applications`, read from a size-capped Info.plist, with their files in nine Library folders. Caches named after apps that are gone are offered as leftovers, but only when every app could be read.

- **Space map:** read-only sizes of a folder's children, three levels deep, biggest first. Folders below that are mapped when opened.

## App

- `Airy/Design`: the visual language in one place. `Theme` holds colours (sky by day, deep blue by night, one tint per tool), the spacing scale, corner radii, rounded display type and the shared spring. `Components` holds the pieces every screen uses: icon tiles, pill buttons, glass, the bubble field, tool headers, intros, scan progress and banners.
- `Airy/Screens`: one file per screen. Every cleaning tool uses `ToolScreen`: an intro before the first scan, live progress while scanning, then a header with the total and grouped, searchable results with a cleanup bar.
- `Airy/Snapshots`: when `AIRY_SNAPSHOTS=<folder>` is set, Airy fills itself with sample results built in a throwaway temporary folder (`DemoData`), saves a picture of every screen there (`SnapshotDriver`) and quits. The Screenshots workflow runs this on pull requests that touch the app and uploads the pictures, so a design change can be reviewed from the pull request. It never reads or writes the real home folder.

- `Airy/Updates.swift`: Sparkle 2, pinned to an exact version. Updates and the feed are signed with an EdDSA key, and Sparkle verifies an update before unpacking it (`SUVerifyUpdateBeforeExtraction`, `SURequireSignedFeed`). Debug builds and builds without the public key never check. See `docs/RELEASING.md`.

## Coming next

- A privileged helper for system-wide cleanup (v1.x), installed with `SMAppService`, reached over XPC, checking the caller's code signature and running only a fixed list of operations.

# Architecture

Airy is a SwiftUI app on top of one engine package, `CleanerKit`. The engine has no UI and is fully unit-tested; the app only shows results and sends back the IDs the user chose.

## Safety model

This carries over the rules from the earlier Electron app, tidy-grove, whose engine was audited in December 2026.

1. **Boundaries.** Every scan runs inside a `Boundary`: a folder pinned by path, device and inode. If the folder is replaced later, every check inside it fails.
2. **Verified files.** A scan result is a `VerifiedFile`: its path, its boundary, and its `FileIdentity` (device, inode, type, size, modification and change times).
3. **IDs only.** The UI never sends paths back. `Selection.resolve` maps IDs to targets and refuses repeats, unknown IDs, items nested inside other chosen items, and a duplicate group's kept file.
4. **Check right before moving.** `Cleaner` checks each item again immediately before it moves: canonical path unchanged, every step reached without a symbolic link and on the same volume, and the same identity as at scan time.
5. **Running apps.** Items owned by an app are left alone while that app runs. If the running apps cannot be listed, those items are left alone too.
6. **Bundles last.** An app bundle moves only after its own files did, so a partial uninstall never strands leftovers without their app.
7. **Trash and History.** Items go to the Trash through `FileManager.trashItem`. `CleanupHistory` records where each one went and can put it back with an exclusive rename that never overwrites.

## Coming next

- Scanners (junk, large files, duplicates with APFS clone detection, app leftovers, space map), ported from tidy-grove onto `Boundary`.
- A privileged helper for system-wide cleanup (v1.x), installed with `SMAppService`, reached over XPC, checking the caller's code signature and running only a fixed list of operations.

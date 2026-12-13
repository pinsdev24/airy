# Releasing

Tagging `vX.Y.Z` runs `.github/workflows/release.yml`, which builds, signs with Developer ID, notarizes, staples, and attaches three files to a draft GitHub release:

- `Airy-X.Y.Z.dmg`, the app.
- `appcast.xml`, the signed Sparkle feed. Airy reads it from `releases/latest/download/appcast.xml`, so updates reach people only once the release is published and is the latest one.
- `airy.rb`, the Homebrew cask for this version. Copy it to `Casks/airy.rb` in [pinsdev24/homebrew-tap](https://github.com/pinsdev24/homebrew-tap).

A tag with a suffix, such as `v0.1.0-rc.1`, makes a pre-release of version 0.1.0. Every release starts as a draft: check it, then publish it on GitHub.

## One-time setup

Add these repository secrets (Settings > Secrets and variables > Actions):

| Secret | What it is |
| --- | --- |
| `DEVELOPER_ID_P12` | Your "Developer ID Application" certificate and private key, exported from Keychain Access as .p12, then base64-encoded (`base64 -i cert.p12 \| pbcopy`). |
| `DEVELOPER_ID_P12_PASSWORD` | The password you set when exporting the .p12. |
| `APPLE_TEAM_ID` | Your 10-character Team ID from developer.apple.com > Membership. |
| `NOTARY_KEY_P8` | An App Store Connect API key (.p8, role Developer), base64-encoded or pasted as is. |
| `NOTARY_KEY_ID` | That key's ID. |
| `NOTARY_ISSUER_ID` | The issuer ID shown above your API keys. |
| `SPARKLE_PRIVATE_KEY` | The private EdDSA key that signs updates (see below). |

### Update signing key (Sparkle)

1. Download `Sparkle-2.10.1.tar.xz` from [Sparkle's releases](https://github.com/sparkle-project/Sparkle/releases) and open it.
2. Run `./bin/generate_keys`. It stores the private key in your login keychain and prints the public key.
3. Put the public key in `project.yml` as `SPARKLE_PUBLIC_KEY`. It is public and belongs in the repository.
4. Run `./bin/generate_keys -x sparkle-private.txt`, paste the file's contents into the `SPARKLE_PRIVATE_KEY` secret, then delete the file.

Keep the keychain copy safe. Without the private key, no future update can be installed by people who already have Airy.

### Homebrew

The tap is the public repository `pinsdev24/homebrew-tap`. People install with `brew install --cask pinsdev24/tap/airy`.

## Why signing matters for Airy

macOS ties a Full Disk Access grant to the app's code signature. Releases signed with the same Developer ID keep the grant across updates. Ad hoc builds from source do not.

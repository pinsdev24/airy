# Releasing

Tagging `vX.Y.Z` runs `.github/workflows/release.yml`, which builds, signs with Developer ID, notarizes, staples, and attaches `Airy-X.Y.Z.dmg` to a GitHub release.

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

## Why signing matters for Airy

macOS ties a Full Disk Access grant to the app's code signature. Releases signed with the same Developer ID keep the grant across updates. Ad hoc builds from source do not.

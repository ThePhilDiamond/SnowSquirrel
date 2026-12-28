# How Snow Squirrel updates itself

Snow Squirrel checks for a newer release a minute after it opens and then once a day. When one exists, the panel says so, with **Install** and **What's new**. To check now, open the Settings page (the gear at the right end of the panel's toolbar), and on its General tab click **Check Now** beside the version: it says "Up to date", or downloads, verifies, and installs the update. **Check for updates automatically**, on the same page, turns the daily check off.

## What it sends

The request goes to `https://snowsquirrel.app/updates/latest`, which redirects it to GitHub's public API for the latest release of this repository. If you press Install, the app downloads that release's zip and its signature from GitHub. Nothing about you, your computer, or your programs is sent; Cloudflare and GitHub see the request come from your internet address, as for any web page.

## How it knows the update is genuine

1. The release workflow signs each release zip with the project's private Ed25519 key (`scripts/sign-update.swift`), and publishes the signature (`.zip.sig`) beside it.
2. The matching public key is built into the app (`Edition.free` in `Sources/SnowSquirrelCore/Edition.swift`).
3. Before installing, the app checks the signature against that key, and refuses the update if it doesn't match, so a changed or substituted download is never installed.
4. It also checks the download is Snow Squirrel (same bundle identifier), at the version announced, with an intact code signature.
5. It checks the update can run on this Mac: the macOS version the update needs (its `LSMinimumSystemVersion`) against this Mac's. If this Mac is older, the update isn't installed, the working copy stays, the panel says which macOS it needs, and that version isn't offered again. Versions before 0.8.0 don't make this check, so a release that needs a newer macOS than its users have must say so in its notes.
5. It moves the running copy to the Trash (so it can be put back) and puts the new one in its place, then reopens.

A release without a signature can't be installed from inside the app; the panel says so and points to the release page.

## The key

- The private key lives in two places only: the repository secret `UPDATE_SIGNING_KEY` of the private repository that builds releases, and the maintainer's password manager. It is never committed.
- Make a key pair once, with `swift scripts/update-key.swift <folder>`, where `<folder>` is the folder to write the private key to, such as `.secrets` (which git ignores, so the key is never committed); it prints the public key for `Edition.swift`.
- If the private key is ever lost or exposed, make a new pair and ship a release with the new public key. Versions with the old key can't verify updates signed with the new one, so those users download that one release by hand.

## Not covered

Snow Squirrel isn't signed with an Apple Developer ID or notarized (that needs the paid Apple Developer Program), so the first download from a browser still needs **Open Anyway** in System Settings ▸ Privacy & Security. Updates installed from inside the app don't, because macOS only asks about apps downloaded by a browser.

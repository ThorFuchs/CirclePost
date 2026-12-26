# Release the app

For the owner of the repository. The certificate stays in the keychain of their Mac, and no script here publishes anything. You need Xcode 27 and about 3 GB on an APFS volume. `PLAYGROUND_SCRATCH` moves the build to another one.

## Once

- Certificate: Xcode, *Settings*, *Accounts*, *Manage Certificates*, *+*, *Developer ID Application*.
- Access to the notary service, with an [app-specific password](https://account.apple.com/). The command asks for it and keeps it in the keychain:

  ```bash
  xcrun notarytool store-credentials circlepost --apple-id APPLE-ID --team-id TEAM-ID
  ```

  A profile that exists already works too: set `PLAYGROUND_PROFILE` to its name.

## Each version

On a clean checkout of `main` whose checks are green:

```bash
Scripts/release-app.sh check    0.1.0
Scripts/release-app.sh build    0.1.0
Scripts/release-app.sh notarize 0.1.0
Scripts/release-app.sh verify   0.1.0
```

`notarize` sends the disk image to Apple. The result is `~/CirclePost-Playground-0.1.0/CirclePost-Playground-0.1.0.dmg` with a checksum next to it.

Then create a draft on GitHub, with the commit that `verify` names:

```bash
cd ~/CirclePost-Playground-0.1.0
gh release create playground-0.1.0 --repo ThorFuchs/CirclePost --draft --prerelease \
  --target "$(cat commit.txt)" --title "CirclePost Playground 0.1.0" --notes-file NOTES.md \
  CirclePost-Playground-0.1.0.dmg CirclePost-Playground-0.1.0.dmg.sha256
```

Before you publish the draft, download the image from it with a browser, on a Mac without Xcode and Rust. Drag the app to *Applications*, start it and run one scenario. Leave Gatekeeper on.

Keep *Set as a pre-release*. After the release, link the download on the start page and in the README.

CI starts the unsigned app on macOS 15, on Apple silicon and on Intel. It cannot check the signature, so do the download above by hand.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/about-dark.webp">
  <img src="images/about-light.webp" width="284" alt="The About window: icon, version, Development preview and the commit">
</picture>

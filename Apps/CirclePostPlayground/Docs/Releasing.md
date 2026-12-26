# Make the download

Only the owner of the repository does this, on a Mac with a certificate *Developer ID Application*. The certificate and the password for Apple stay in the keychain of that Mac. GitHub gets neither.

## Once

Store the access to Apple's notary service under a name. `notarytool` asks for an app-specific password from [account.apple.com](https://account.apple.com):

```bash
xcrun notarytool store-credentials circlepost --apple-id YOU@EXAMPLE.COM --team-id TEAMID
```

## For each version

1. Set `version` in `Scripts/build-app.sh`, merge that, and wait until the workflow *Playground* is green.
2. Build, sign and notarize on the merged commit. Apple usually answers within minutes.

   ```bash
   security find-identity -v -p codesigning
   export PLAYGROUND_IDENTITY="Developer ID Application: NAME (TEAMID)"
   export PLAYGROUND_NOTARY=circlepost
   Scripts/build-app.sh --download
   ```

   The last line has to end with "signed and notarized".
3. Open the app from the ZIP on a Mac that never built it, and form a Circle.
4. Publish it as a pre-release:

   ```bash
   gh release create playground-0.1.0 build/CirclePost-Playground-0.1.0.zip* --prerelease \
     --title "CirclePost Playground 0.1.0" \
     --notes "A Mac app to try CirclePost on one computer. Development preview: nobody has reviewed the security independently."
   ```

After that, `pages/playground.html` and the README link the download.

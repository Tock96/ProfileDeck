# Publishing ProfileDeck

## Prepare a repository

Extract the source ZIP and open the directory containing `Sources` and `README.md`. Look over the code, bundle identifier and icons. Choose an identifier you control before a public release and keep it stable for future updates. The proposed MIT text in `LICENSE-MIT.txt` only becomes the project license if you choose it, fill in the copyright holder and year, and place the result in `LICENSE` at the repository root. Update the README license note to match your choice.

```sh
git init -b main
git add .github .gitignore Build.command Docs README.md README.ru.md Resources Scripts Sources Tests
# If adopted, include LICENSE in this commit.
git diff --cached --stat
git commit -m "Initial ProfileDeck release"
```

Create an empty repository in your GitHub account. Follow the commands GitHub shows for pushing an existing repository. Review the visibility setting first. CI builds both ZIPs on a macOS runner, with read-only repository permissions and no signing keys. It does not publish a release.

## Local checks

Run `bash Scripts/package.sh`. Both archives appear under `dist/`. The source archive includes an explicit list of code and documentation directories. Review the file list before uploading. Keep signing files, profiles and local settings out of Git.

On a separate test Mac or macOS test user, check each item before tagging a release.

- Start with no profiles. Verify the first-run settings, localized labels and menu bar.
- Open the primary client and a second account. Check the identity, workspace, icons and histories in both windows. Quit and reopen the extra profile. Verify the login persists.
- Test window switching, shortcut conflicts, rename, archive, restore, startup options and a custom image.
- Try a harmless Local Work task in a disposable folder for each account. Check that the other account stays open. Verify permissions individually.
- If using Finicky, confirm each rule matches the intended copy. Test an unrelated link as well.
- Update the original client. Check the managed copy refreshes without losing local data.
- Test on every macOS and client version claimed in release notes. Record the versions and any known limitations.

## Optional Developer ID release

The default build uses an ad hoc signature. For a public binary, configure your Developer ID Application certificate in Keychain and a notarytool keychain profile locally. Use your own signing identity. Never commit certificates or passwords.

```sh
SIGN_IDENTITY="Developer ID Application: YOUR NAME (TEAMID)" bash Scripts/package.sh
xcrun notarytool submit dist/ProfileDeck-1.0.0-macOS.zip --keychain-profile "NOTARY_PROFILE" --wait
# Continue only after Apple reports Accepted.
xcrun stapler staple build/ProfileDeck.app
xcrun stapler validate build/ProfileDeck.app
ditto -c -k --keepParent build/ProfileDeck.app dist/ProfileDeck-1.0.0-notarized.zip
shasum -a 256 dist/ProfileDeck-1.0.0-notarized.zip
```

Verify the extracted final archive on a clean Mac. Upload the verified release archive and checksum to the corresponding GitHub release. Keep ChatGPT itself outside the distribution.

[Apple guidance on downloaded applications](https://support.apple.com/en-us/102445) · [Apple notary service](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

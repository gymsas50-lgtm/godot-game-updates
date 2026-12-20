# Godot Game Updates

Update feed for a Godot 4.8 first-person game.

## Status

The update repository is initialized. **Automatic updates are not active yet.** The installed game must first receive an updater/launcher, and a downloadable release must be published.

`version.json` is the version manifest. `package_url` remains `null` until a validated game package is published.

## Planned workflow

1. Add a Windows launcher/updater to the existing Godot game.
2. Publish a versioned Windows export in GitHub Releases.
3. Set `package_url` and `sha256` in `version.json`.
4. Launcher checks the manifest, verifies the package checksum, and updates the game before launch.

Do not execute unverified update packages.

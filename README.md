# Nexus Defense for iPhone

This repo wraps the Nexus Defense web game (v0.2, LPN Games Studio) in a small iPhone app.
The game file in `NexusDefense/Game` is the original HTML, unchanged. `GAME-SHA256SUMS.txt`
holds its checksum, and the build checks it.

## How it works

- The app opens the bundled HTML in a full-screen web view, with no internet needed.
- Progress is kept in the web view's local storage, so it stays between launches.
- Page zoom, bounce scrolling and the long-press menu are turned off.
- The game's **Exporter** button opens the iOS share sheet so you can save the backup file,
  and **Importer** opens the Files picker.

## Builds

Every push to `main` builds an unsigned IPA on GitHub Actions and publishes it as a release
tagged `build-<number>`. Sideload it with your usual tool.

The **Simulator screenshots** workflow (run it by hand) builds a debug app, plays a few steps
of the game in the iPhone simulator and pushes the pictures to the `ci-screenshots` branch.

## Updating the game

Replace the HTML in `NexusDefense/Game`, update `GameViewController.gameFile` if the file name
changed, and update `GAME-SHA256SUMS.txt`.

The app icon is drawn from the game's own favicon by `tools/make_icon.py`.

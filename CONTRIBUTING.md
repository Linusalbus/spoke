# Contributing to Spoke

Thanks for helping. Spoke is a small project and wants to stay easy to read.

## The easiest way in: a pack
Most contributions are packs (no Swift needed). See [docs/PACKS.md](docs/PACKS.md), then add `packs/<id>/pack.json` in a pull request. Good packs are focused (one app, one workflow, one hobby) and have 4–10 buttons. Run `python3 Scripts/validate_packs.py` before you push.

Pack rules:
- No logos or images you don't have the right to share. Use `sf:`/`emoji:` fallbacks, or a fetch script like the Proton one.
- `shell`/`applescript` buttons must be short, readable and do what their name says. Reviewers will read every one. No network downloads piped to a shell, nothing that touches files the button's name doesn't mention.
- No telemetry, affiliate links or tracking URLs.

## Code
```bash
swift build               # debug build
Scripts/make_app.sh       # builds build/Spoke.app
```
Sources are in `Sources/Spoke`: `Models.swift` (pack format and loading), `Actions.swift` (what buttons do, trust), `WheelView.swift` + `Controller.swift` (the wheel), `Hotkeys.swift` (triggers), `main.swift` (menu bar). Keep dependencies at zero. Prefer small pull requests with a description of what you checked by hand.

## Bugs and ideas
Open an issue with your macOS version, the trigger you use, and what `~/Library/Logs/Spoke.log` says. Hold-key problems are almost always the Accessibility/Input Monitoring permission.

## Conduct
Be kind. See [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

## Releasing (maintainers)
1. Bump `VERSION`, commit.
2. `Scripts/make_app.sh`, then remove `packs/proton/icons/*.png` from the built app (Proton's logos must not be redistributed) and re-sign: `codesign --force --sign - build/Spoke.app`.
3. Zip it as **`Spoke-macos.zip`** (a fixed name, so `releases/latest/download/Spoke-macos.zip` always works) and publish a GitHub release tagged `vX.Y.Z`. The in-app updater reads the latest release and its first `.zip` asset.

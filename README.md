# Spoke

**An open-source radial launcher for macOS.** Hold a key, a wheel of your buttons appears under the cursor, point, let go. Think Stream Deck, but free, on your screen, and every button is a line of JSON that anyone can write and share.

Spoke is community driven: the wheels you see are **packs** (plain folders), and the repo's `packs/` folder is where they live. Add yours with a pull request.

```
hold §  →  wheel appears  →  point at Mail  →  release  →  Proton Mail opens
```

## What a button can do

| Action | Example |
|---|---|
| Open an app, or a website if the app is not installed | `"app": ["Proton Mail"], "open": "https://mail.proton.me"` |
| Open a URL or file | `"open": "https://github.com"` |
| Press a keyboard shortcut in the front app | `"keys": "cmd+shift+5"` |
| Open a submenu (a wheel inside a wheel) | `"items": [ … ]` |
| Run a shell command or AppleScript (asks first for packs you installed) | `"shell": "caffeinate -t 3600 &"` |

Wheels hold 2–12 buttons. A pack can bring several wheels, and a wheel can have its own shortcut.

## Install

Needs macOS 13+ and the Xcode command line tools (`xcode-select --install`).

```bash
git clone https://github.com/Linusalbus/spoke && cd spoke
Scripts/fetch-proton-icons.sh     # optional: the Proton pack's logos (not stored in the repo)
Scripts/make_app.sh --install     # builds and copies Spoke.app to ~/Applications
open ~/Applications/Spoke.app
```

The app is not signed with a paid Apple Developer ID, so a downloaded build needs **right-click → Open** the first time.

**Permissions.** Holding a key needs *Accessibility* and *Input Monitoring* (System Settings → Privacy & Security). That is only used to see the one trigger key; a quick tap still types the key as normal. Until you allow it, **⌥ Space** opens the wheel. Buttons that press shortcuts use the same Accessibility permission.

## Updates

Spoke checks GitHub for a newer release about once a day. When there is one, the menu bar icon gets a small ↑ and the menu shows **Update to Spoke x.y.z…**. One click downloads the release, swaps the app and restarts it. Switch it off with **Check for updates automatically** in the menu, or check by hand with **Check for updates…**.

That check is the only network request Spoke makes: one anonymous request to `api.github.com` for the latest release of this repository. Nothing about you or your packs is sent. Because Spoke is not signed with a paid Apple Developer ID, macOS may ask you to allow Accessibility and Input Monitoring again after an update.

## Using it

- **Hold the trigger** (default `§` on ISO keyboards, right `⌥` otherwise), point, release.
- A quick tap leaves the wheel open: click a button, press **1–9**, **Esc** or right-click to close.
- A middle or side mouse button works too.
- Menu bar icon → choose the **Wheel**, the **Trigger**, **install or reload packs**, launch at login.

## Make your own pack

A pack is a folder with a `pack.json`. The smallest useful one:

```json
{
  "id": "my-pack",
  "name": "My pack",
  "wheels": [{
    "id": "main",
    "name": "Mine",
    "items": [
      { "name": "Notes",  "icon": ["sf:note.text"], "color": "#F0642F", "app": ["Notes"] },
      { "name": "GitHub", "icon": ["sf:chevron.left.slash.chevron.right"], "color": "#6D4AFF", "open": "https://github.com" }
    ]
  }]
}
```

Drop the folder into `~/Library/Application Support/Spoke/Packs/` (menu bar → Packs → Open packs folder), then **Reload packs**. Check it with `python3 Scripts/validate_packs.py path/to/pack`. The full format is in [docs/PACKS.md](docs/PACKS.md).

## Safety

Packs are code you run on your own machine. A pack that only opens apps, URLs and shortcuts is harmless. A pack with `shell` or `applescript` buttons makes Spoke ask the first time and shows you the exact command, and it asks again if the pack changes. Packs in this repo are reviewed in pull requests; read a pack's `pack.json` before installing one from anywhere else. See [SECURITY.md](SECURITY.md).

## Contributing

Packs, bug fixes, translations and ideas are all welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md). Ideas on the wish list: a pack browser, icon sets, per-app wheels, Windows/Linux ports, a visual pack editor.

## Not affiliated

The Proton pack is an unofficial community pack. Proton and its logos belong to Proton AG; the logos are downloaded onto your machine by a script and are not part of this repository.

## License

MIT, see [LICENSE](LICENSE).

## Support

Spoke is free. If it saves you time, you can [buy me a coffee](https://buymeacoffee.com/linux3d).

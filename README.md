# Spoke

**An open-source radial launcher for macOS.** Hold a key, a wheel of your buttons appears under the cursor, point, let go. Think Stream Deck, but free, on your screen, and every button is a line of JSON that anyone can write and share.

Spoke is community driven: the wheels you see are **packs** (plain folders), and the repo's `packs/` folder is where they live. Add yours with a pull request.

```
hold §  →  wheel appears  →  point at Screenshot  →  release  →  screenshot tool opens
```

## What is included

Spoke comes with a few wheels so there is something to use on day one, and they are all just packs you can change:

- **Mac essentials**: screenshot, lock screen, emoji picker, Spotlight, Settings, Activity Monitor, Notes, Terminal.
- **Fusion 360**: modelling shortcuts that appear only while Fusion is in front (a per-app wheel).
- **Developer**: code, terminal, GitHub and a docs submenu.
- **Proton** (unofficial community pack): the Proton apps.

## What a button can do

| Action | Example |
|---|---|
| Open an app, or a website if the app is not installed | `"app": ["Spotify"], "open": "https://open.spotify.com"` |
| Open a URL or file | `"open": "https://github.com"` |
| Press a keyboard shortcut in the front app | `"keys": "cmd+shift+5"` |
| Open a submenu (a wheel inside a wheel) | `"items": [ … ]` |
| Run a shell command or AppleScript (asks first for packs you installed) | `"shell": "caffeinate -t 3600 &"` |

Wheels hold 2–12 buttons. A pack can bring several wheels, and a wheel can have its own shortcut.

## Install

**Download.** Get `Spoke-macos.zip` from the [latest release](https://github.com/Linusalbus/spoke/releases/latest), unzip it and drag **Spoke** to Applications. Needs macOS 13 or newer.

**Or build it** (needs the Xcode command line tools, `xcode-select --install`):

```bash
git clone https://github.com/Linusalbus/spoke && cd spoke
Scripts/fetch-proton-icons.sh     # optional: the Proton pack's logos (not stored in the repo)
Scripts/make_app.sh --install     # builds and copies Spoke.app to ~/Applications
open ~/Applications/Spoke.app
```

The app is not signed with a paid Apple Developer ID, so a downloaded build needs **right-click → Open** the first time.

**Permissions.** Holding a key needs *Accessibility* and *Input Monitoring* (System Settings → Privacy & Security). That is only used to see the one trigger key; a quick tap still types the key as normal. Until you allow it, **⌥ Space** opens the wheel. Buttons that press shortcuts use the same Accessibility permission.

## Updating

Spoke updates itself from GitHub. You do not need to download anything by hand after the first install.

1. **It tells you.** About once a day Spoke checks for a newer release. When there is one, the menu bar icon gets a small ↑ and the menu shows **Update to Spoke x.y.z…**.
2. **You click.** Choose it (or **Update now** in the dialog). Spoke downloads the release, checks that it is Spoke with an intact signature, replaces itself and restarts.
3. **You can check yourself** any time: **Spoke → Check for Updates…**, the menu bar icon's menu, or **Settings → Updates**. Turn the daily check off with **Check automatically** in Settings.

Good to know:

- Spoke has to sit somewhere it may write, such as Applications. Otherwise it shows a link to the release page instead.
- Spoke is not signed with a paid Apple Developer ID, so after an update macOS may ask you to allow **Accessibility** and **Input Monitoring** again. Remove Spoke from the list with **−** and add it again. Spoke names only the permission that is missing.
- Versions before 0.1.1 cannot update themselves. Download the latest release once.
- Your wheels and settings live in `~/Library/Application Support/Spoke/` and are not touched by updates.

The update check is one anonymous request to `api.github.com` for the latest release of this repository. Spoke also fetches the Proton logos for the Proton pack once, straight from Proton's own sites, into ~/Library/Application Support/Spoke/Downloads (they are Proton's trademarks, so they are not part of the app or the repository). Nothing about you or your packs is sent.

## Using it

- **Hold the trigger** (default `§` on ISO keyboards, right `⌥` otherwise), point, release. In **Settings** you can instead have the wheel appear *after* you let go.
- A quick tap leaves the wheel open: click a button, press **1–9**, **Esc** or right-click to close.
- A middle or side mouse button works too.
- Open the **Spoke window** to edit everything visually (below).

## The editor

- **Click a slice** to change its name, icon, colour and what it does. **Drag a slice onto another** to swap them. **Drop an image** on a slice to use it as the icon.
- **Library** lists every shortcut, app and website by category, including all apps on your Mac sorted by their category. Click one to put it on a slot.
- **Slots**: 2–12 per wheel. **Duplicate** a wheel to make a variation.
- **Built-in wheels** can be edited too: Spoke saves your own copy, and **Reset to original** brings the original back.
- **Per-app wheels**: under *Only in certain apps*, tie a wheel to an app. While that app is in front, the trigger opens that wheel instead.
- **Look**: light or dark app, light/dark/matching wheel, an accent colour, and a custom Dock icon.
- **Share**: **Share** saves a wheel as a `.spoke` file. Drag it into the Spoke window (or double-click it) to add it.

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

Packs, bug fixes, translations and ideas are all welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md). Ideas on the wish list: a pack browser inside the app, icon sets, Windows/Linux ports.

## Not affiliated

The Proton pack is an unofficial community pack. Proton and its logos belong to Proton AG; the logos are downloaded onto your machine by a script and are not part of this repository.

## License

MIT, see [LICENSE](LICENSE).

## Support

Spoke is free. If it saves you time, you can [buy me a coffee](https://buymeacoffee.com/linux3d).

# Pack format

A **pack** is a folder containing `pack.json` (and optionally icons). A pack holds **wheels**; a wheel holds **buttons** (2–12).

```
my-pack/
  pack.json
  icons/mail.png
```

## pack.json

| Field | Required | Meaning |
|---|---|---|
| `id` | yes | Lowercase letters, digits and dashes. Unique; a user pack replaces a bundled one with the same id. |
| `name` | yes | Shown in the menu bar. |
| `author`, `version`, `description`, `homepage` | no | Shown when asking for trust; good manners. |
| `wheels` | yes | List of wheels. |

### Wheel

| Field | Required | Meaning |
|---|---|---|
| `id` | yes | Unique inside the pack. |
| `name` | yes | Shown in the middle of the wheel and in the menu. |
| `hotkey` | no | Own shortcut, e.g. `"opt+space"`, `"cmd+shift+p"`, `"ctrl+f5"`. Modifiers: `cmd shift opt ctrl`. Keys: `a–z 0–9 f1–f12 space return tab esc left right up down - = [ ] , . / ; \`` |
| `items` | yes | 2–12 buttons, clockwise from the top. |

### Button

| Field | Meaning |
|---|---|
| `name` | **Required.** The label. |
| `subtitle` | Small text in the centre while hovering (default: what the button does). |
| `icon` | A string or list, tried in order: `"img:icons/mail.png"` (inside the pack folder), `"sf:envelope.fill"` ([SF Symbols](https://developer.apple.com/sf-symbols/)), `"emoji:📧"`, `"app:Notes"` (that app's own icon). Put a fallback last. |
| `color` | `#RRGGBB`, the highlight colour. |
| `tile` | `light` (icon on a light rounded tile, default for `img:`), `full` (icon fills the tile, default for `app:`) or `none` (bare icon, default for `sf:`/`emoji:`). |

**Exactly one action:**

| Field | Meaning |
|---|---|
| `app` (+ optional `open`) | Opens the first installed app in the list: an absolute path, a name in `/Applications`, or a bundle id. If none is installed and `open` is set, opens that instead. |
| `open` | A URL (`https://…`, `mailto:…`) or a file/folder path (`~/Documents`). |
| `keys` | Presses a shortcut in the front app, e.g. `"cmd+shift+5"`. |
| `items` | A submenu: another list of buttons. Click the centre to go back. |
| `shell` | Runs `zsh -lc "<command>"` with the pack folder as working directory. **Asks for trust.** |
| `applescript` | Runs AppleScript source. **Asks for trust.** |

## Trust

Packs bundled in `packs/` are reviewed in pull requests and trusted. A pack the user installs that contains `shell` or `applescript` makes Spoke show the command and ask once; the answer is tied to a hash of `pack.json`, so changing the file asks again. Keep commands short, obvious and free of surprises, and never download-and-run.

## Icons and trademarks

Don't commit logos you don't have the rights to. Ship a fallback (`sf:`/`emoji:`) and, if you want official logos, provide a script that fetches them onto the user's machine (see `Scripts/fetch-proton-icons.sh`).

## Testing your pack

```bash
python3 Scripts/validate_packs.py packs/my-pack
```

Then drop the folder in `~/Library/Application Support/Spoke/Packs/`, choose **Packs → Reload packs**, and pick the wheel under **Wheel**. Errors are listed under **Packs** and in `~/Library/Logs/Spoke.log`.

## Submitting it

Open a pull request that adds `packs/<id>/pack.json` (and icons you may redistribute). CI runs the validator. Say in the PR what the pack is for; a short screenshot helps.

## Wheels for a certain app

Add `"apps": ["com.apple.Safari"]` to a wheel and the trigger opens that wheel while Safari is in front, instead of your usual one. List several bundle ids to share a wheel between apps. You can set this in the editor under **Only in certain apps**.

Add `"accent": "#E0568A"` to a wheel to give it its own accent colour: the hovered slice and the centre ring use it instead of the colour chosen in Settings. You can set it in the editor under **This wheel**.

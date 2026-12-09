# Security

## What Spoke can do
Spoke can open apps and URLs, press keys, and (only in packs that say so) run shell commands and AppleScript. Keyboard access needs the Accessibility and Input Monitoring permissions. It only looks at the one trigger key, collects nothing, and its only network requests are the optional update check (an anonymous request to GitHub for this repository's latest release; switch it off in the menu) and, once, the Proton logos for the Proton pack, fetched from Proton's own sites. When you accept an update it downloads the release zip from GitHub, checks that it is Spoke and that its signature is intact, and then replaces the app.

## Packs are code
Treat a pack like a script you downloaded. Read `pack.json` before installing it. Spoke asks before a non-bundled pack runs `shell` or `applescript` and shows the command; the approval is tied to the file's hash.

## Reporting a vulnerability
Please don't open a public issue for security problems. Use GitHub's "Report a vulnerability" (private security advisory) on the repository, or contact the maintainers privately. We'll respond as soon as we can and credit you if you like.

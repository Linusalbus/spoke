#!/bin/bash
# Downloads Proton's own product icons for the Proton pack. They are Proton's trademarks, so they are
# not stored in this repository: you fetch them from Proton's sites onto your own machine.
set -e
cd "$(dirname "$0")/../packs/proton/icons"
for s in mail calendar pass drive docs wallet account; do
  curl -fsSL -o "$s.png" "https://$s.proton.me/assets/apple-touch-icon-180x180.png" && echo "got $s"
done
curl -fsSL -o vpn.png "https://protonvpn.com/favicons/apple-touch-icon.png" && echo "got vpn"

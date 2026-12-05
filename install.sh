#!/bin/sh
# Maker Forge Widgets: install the desktop widget on KDE Plasma 6 (Artix / Arch).
set -e
cd "$(dirname "$(readlink -f "$0")")"
missing=""
for p in python3 kpackagetool6; do command -v "$p" >/dev/null || missing="$missing $p"; done
if [ -n "$missing" ]; then echo "needed first:$missing (KDE Plasma 6 and Python 3)"; exit 1; fi
command -v nmap >/dev/null || [ -x "${XDG_DATA_HOME:-$HOME/.local/share}/maker-forge-console/nmap/usr/bin/nmap" ] || echo "note: the Home network tile needs nmap: sudo pacman -S nmap"
command -v notify-send >/dev/null || echo "note: new-device notices need notify-send: sudo pacman -S libnotify"
python3 backend/mfw_install.py install

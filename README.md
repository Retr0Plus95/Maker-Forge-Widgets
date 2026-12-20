# Maker Forge Widgets

One editable desktop widget for **KDE Plasma 6** (made on Artix, works on any Arch-like system): sensors, fans
turning at their real speed, two retro televisions, Spotify with lyrics, a cat room, and your **home network** as a
circuit-board map. Arrange it as a grid, or drag any tile out to be a widget of its own.

It started as the widgets of [AiKonsole](https://github.com/Retr0Plus95/Maker-Forge-Console) and now runs without
it. When AiKonsole is installed, its tiles join in on their own (local models, Claude usage, mode, Stop, reminders,
to-do); without it they stay out of the way.

![The widget](docs/screenshot.png)

## Install

```sh
git clone https://github.com/Retr0Plus95/Maker-Forge-Widgets.git
cd Maker-Forge-Widgets
./install.sh
```

Then right-click the desktop → **Add Widgets** → **Maker Forge Widgets**. After an update, restart Plasma
(`plasmashell --replace &`) to see it. Remove it with `python3 backend/mfw_install.py remove`.

Needs Python 3 and Plasma 6. Optional: `nmap` (home network tile), `libnotify` (new-device notices),
`playerctl`-style MPRIS players (Spotify, browsers) for the televisions and the radio.

## The tiles

Clock, CPU, cores, GPU, memory, fans, network speed, drives, heat, system, projects, monitors, cat room, two to four
televisions, Spotify radio, lyrics, **home network**, and free slots for any sensor. Right-click → *Configure* for
columns, cats, fan motion and which single tile to show; the arrange button on the widget moves, resizes, hides
and adds tiles.

## Home network tile

`mfw_net.py` scans only a small private network, and only the one you said is yours (it remembers the router's MAC).
No root needed.

- the router in the middle, a trace to each device; red: something to look at
- **name** a device, **I know it** for a new one, **forget** one that's gone
- an icon for what each device probably is (phone, computer, TV, printer, camera, console, speaker, smart plug…)
- first seen, last seen, ping time, and a **24-hour strip** of when it was here
- **Wake** (wake-on-LAN) for a device that's off; **Open** its web page; **Scan** just that one
- **hide away** shows only who is here now; the **log** shows what happened lately
- a desktop notice when a new device joins or a new port opens
- open ports, with a warning for risky ones (Telnet, ADB, Docker, Redis…), and whether this PC's firewall runs

**With Kira installed** (AiKonsole v2) the tile is the quick view of Kira's *Network watch*: she does the watching all the
time (internet health and outages, changed SSH keys, router impersonation, Wi-Fi look-alikes, uptime checks, lockdown,
weakness checks with nmap, Nuclei and Metasploit…) and the tile shows her map, the internet's health and the worst
findings; the 🖧 button opens her page. Without Kira (or with `MFW_STANDALONE=1`) the tile does its own looking as before.

## Forge TV: your music as a channel

While Spotify has a song, every television has one more channel. Turn **CHANNEL** until you see *FORGE TV*; the set remembers it.

- It shows the corner of Spotify's window where music videos and moving covers play (*Now playing view*, on the right in
  Spotify). Keep that panel open; Spotify may lie behind other windows.
- Not framed right? **Wheel** over the picture: closer or further. **Drag**: move. **Double click**: back to that corner.
- Paused, or with a window filling a screen: the cover instead.
- Artist, song and album stand in the corner at the song's start and end, and while the mouse is over the picture.

## Light on the PC

One small helper reads every sensor every 2 s into one file in memory and ends by itself when no widget is
looking; it rests while the screen is locked. The network tile looks every 30 s only while it is seen. The fans
and cats move for 30 s after the mouse last moved over the widget, then hold still; everything stops when the screen
is locked or the tile is hidden.

For who changes the QML: never give Plasma's `executable` data source a new name for each call (`cmd #1`, `cmd #2` …).
It keeps every name and answer until Plasma ends, and each call gets slower: after 90 minutes one reading froze the
desktop for over half a second. A few names take turns instead.

## Spotify

Playing, seeking and the lyrics work with Spotify alone. The queue, playlists, search and the heart need a login, once:
click **not connected** in the box beside the lyrics and press *Agree* in the browser. The first time, a terminal asks for the
client ID of your own free app (it tells how to make one; needs Premium). The login is kept in the desktop's wallet, so
after making a **new wallet** you log in once more.

## Files

- `widget/` the Plasma package (QML)
- `backend/mfw_bar.py` sensors and buttons · `mfw_net.py` home network · `mfw_spotify.py` Spotify ·
  `mfw_lyrics.py` lyrics (lrclib.net) · `mfw_heat.py` heat guard · `mfw_critters.py` the cats ·
  `mfw_base.py` shared settings and the AiKonsole link · `mfw_install.py` the installer
- settings: `~/.config/maker-forge-widgets/settings.json` · state: `~/.local/state/maker-forge-widgets/`

## License

MIT

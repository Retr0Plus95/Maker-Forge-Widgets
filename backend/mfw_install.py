#!/usr/bin/env python3
"""Maker Forge Widgets: install or update the desktop widget (KDE Plasma 6).

The package is built from widget/: the paths to our backends filled in, the cats drawn (mfw_critters), the to-do
tile linked to AiKonsole when it is installed, then handed to kpackagetool6 (install the first time, upgrade after).

    mfw_install.py install      install or update now
    mfw_install.py remove       take the widget off this PC (your settings stay)
    mfw_install.py status
"""
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.realpath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
ID = "se.retr0plus.makerforge.widgets"


def fill():
    import mfw_base
    aik = mfw_base.aikonsole_dir()
    todo = os.path.join(aik, "forge_todo.py") if aik and os.path.isfile(os.path.join(aik, "forge_todo.py")) else ""
    return {"@MFW_BAR@": os.path.join(HERE, "mfw_bar.py"), "@MFW_NET@": os.path.join(HERE, "mfw_net.py"), "@MFW_TODO@": todo}


def build(dest):
    import mfw_critters
    shutil.copytree(os.path.join(ROOT, "widget"), dest, dirs_exist_ok=True)
    ui, marks = os.path.join(dest, "contents", "ui"), fill()
    for name in os.listdir(ui):
        p = os.path.join(ui, name)
        with open(p) as f:
            text = f.read()
        for mark, value in marks.items():
            text = text.replace(mark, value)
        with open(p, "w") as f:
            f.write(text)
    mfw_critters.write_svgs(os.path.join(dest, "contents", "images", "critters"))
    return dest


def installed():
    try:
        return subprocess.run(["kpackagetool6", "-t", "Plasma/Applet", "-s", ID], capture_output=True, timeout=30).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def install():
    if not shutil.which("kpackagetool6"):
        return "no kpackagetool6: the widget needs KDE Plasma 6"
    with tempfile.TemporaryDirectory() as d:
        how = "-u" if installed() else "-i"
        r = subprocess.run(["kpackagetool6", "-t", "Plasma/Applet", how, build(os.path.join(d, "pkg"))],
                           capture_output=True, text=True, timeout=120)
    if r.returncode:
        why = (r.stderr or r.stdout or "").strip().splitlines()
        return "the widget didn't install" + (": " + why[-1] if why else "")
    return ("updated" if how == "-u" else "installed") + \
        ": right-click the desktop → Add Widgets → Maker Forge Widgets (after an update: plasmashell --replace &)"


def main(argv):
    cmd = argv[0] if argv else "status"
    if cmd == "install":
        print(install())
    elif cmd == "remove":
        r = subprocess.run(["kpackagetool6", "-t", "Plasma/Applet", "-r", ID], capture_output=True, text=True)
        print("removed" if r.returncode == 0 else (r.stderr or r.stdout).strip())
    elif cmd == "status":
        print("installed" if installed() else "not installed")
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

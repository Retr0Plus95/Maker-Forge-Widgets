"""Maker Forge Widgets: what every backend shares.

The widgets work on their own. When AiKonsole (Maker-Forge-Console or its v2) is installed, its folder is
added to the import path so the AI tiles (local models, mode, Stop, reminders, to-do) can use it; without
it those tiles stay hidden and these helpers answer "nothing loaded".

    settings: ~/.config/maker-forge-widgets/settings.json   ("thermal": {...} overrides THERMAL_DEFAULTS)
    state:    ~/.local/state/maker-forge-widgets/
"""
import json
import os
import shutil
import sys
import urllib.request

HOME = os.path.expanduser("~")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.join(HOME, ".local/state"), "maker-forge-widgets")
CONF = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"),
                    "maker-forge-widgets", "settings.json")
CPU_SENSORS = ("coretemp", "k10temp", "zenpower", "cpu_thermal")
THERMAL_DEFAULTS = {
    "cpu_warn": 85, "cpu_crit": 95,          # °C
    "gpu_warn": 83, "gpu_pause": 86, "gpu_resume": 78, "gpu_crit": 89,
    "cpu_pause": 88, "cpu_resume": 76,
    "drive_warn": 50, "drive_crit": 60,
    "auto_stop": False,                      # standalone: only warn. True stops AiKonsole's local work when hot
}
OLLAMA = os.environ.get("OLLAMA_HOST", "http://127.0.0.1:11434")
if not OLLAMA.startswith("http"):
    OLLAMA = "http://" + OLLAMA
_OLD_STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.join(HOME, ".local/state"), "maker-forge-console")


def aikonsole_dir():
    """AiKonsole's folder, or None. MFW_AIKONSOLE wins; then the usual places. MFW_STANDALONE=1: never."""
    if os.environ.get("MFW_STANDALONE") == "1":
        return None
    for d in (os.environ.get("MFW_AIKONSOLE"), os.path.join(HOME, "Projects/Maker-Forge-Console"),
              os.path.join(HOME, "Projects/AiKonsole-v2")):
        if d and os.path.isfile(os.path.join(d, "forge_local.py")):
            return d
    return None


def kira_dir():
    """Kira's folder when her network watchdog is there (forgecore/tools/net), or None. MFW_KIRA wins; MFW_STANDALONE=1: never."""
    if os.environ.get("MFW_STANDALONE") == "1":
        return None
    for d in (os.environ.get("MFW_KIRA"), os.path.join(HOME, "Projects/AiKonsole-v2"), os.path.join(HOME, "Projects/Maker-Forge-Console")):
        if d and os.path.isfile(os.path.join(d, "forgecore", "tools", "net", "__init__.py")):
            return d
    return None


def link():
    """Put AiKonsole on the import path (after our own folder, so our copies win). True when it is there."""
    d = aikonsole_dir()
    if d and d not in sys.path:
        sys.path.append(d)
    return d is not None


def settings():
    try:
        with open(CONF) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def thermal_settings():
    t = dict(THERMAL_DEFAULTS)
    t.update({k: v for k, v in (settings().get("thermal") or {}).items() if k in THERMAL_DEFAULTS})
    return t


def loaded_models():
    """Ollama models in memory (works without AiKonsole: asks Ollama itself). [] when Ollama isn't running."""
    try:
        with urllib.request.urlopen(OLLAMA + "/api/ps", timeout=1.5) as r:
            data = json.load(r)
    except Exception:  # noqa: BLE001
        return []
    out = []
    for m in data.get("models", []):
        size, vram = m.get("size", 0), m.get("size_vram", 0)
        out.append({"name": m.get("name", "?"), "size": size, "vram": vram, "ram": max(0, size - vram),
                    "ctx": m.get("context_length")})
    return out


def unload_model(name):
    req = urllib.request.Request(OLLAMA + "/api/generate", data=json.dumps({"model": name, "keep_alive": 0}).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30):
        pass


def _first_run():
    """Own state folder; keep the Spotify login and lyrics AiKonsole already has, so nothing must be redone."""
    os.makedirs(STATE, exist_ok=True)
    for name in ("spotify.json", "net.json"):
        old, new = os.path.join(_OLD_STATE, name), os.path.join(STATE, name)
        if os.path.isfile(old) and not os.path.exists(new):
            try:
                shutil.copy2(old, new)
                os.chmod(new, 0o600)
            except OSError:
                pass


_first_run()
link()

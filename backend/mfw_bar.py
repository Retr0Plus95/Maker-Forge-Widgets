#!/usr/bin/env python3
"""Maker Forge Bar — every sensor of this PC for the AiKonsole bar (desktop widget), and what its buttons do.

One small helper reads everything every 2 s and writes it to one file in memory; it ends by itself when no bar has
looked for a while, and rests while the screen is locked. No root: what needs a driver that isn't loaded is named.

    mfw_bar.py now                  one reading, as JSON (forge bar)
    mfw_bar.py serve                the helper (the widget starts it)
    mfw_bar.py top [cpu|mem]        the programs using most
    mfw_bar.py quit PID START       asks one of your own programs to close (the widget asks twice)
    mfw_bar.py media play|next|previous|shuffle|repeat|seek 0-100|volume 0-100|open      Spotify
    mfw_bar.py media skip|list|track|queue URI, heart URI on|off, find BASE64, login, unlock      mfw_spotify.py
    mfw_bar.py tv PLAYER play|next|previous|back|forward|seek 0-100|raise      a browser's video or a media player
    mfw_bar.py volume 0-100|mute · brightness 0-100 · free · stop · go · mode · lock · open WHAT
"""
import ctypes
import fcntl
import glob
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import threading
import time

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
DIR = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or os.path.expanduser("~/.cache"), "mfw-bar")
NOW, BEAT, LOCK = (os.path.join(DIR, n) for n in ("now.json", "beat", "lock"))
EVERY, SLOW, GONE = 2.0, 10.0, 20.0          # seconds: readings, the costlier ones, no bar has looked
PLAIN = re.compile(r"(loop|ram|zram|dm-|sr|md)\d*")
# never offered for closing: the desktop, sound, sign-in, AiKonsole and the chats in it
KEEP = {"plasmashell", "kwin_wayland", "kwin_wayland_wr", "kwin_x11", "Xwayland", "sddm", "ksmserver", "startplasma-way",
        "startplasma-wayland", "plasma_session", "dbus-daemon", "dbus-broker", "pipewire", "pipewire-pulse", "wireplumber",
        "kded6", "kglobalacceld", "ksystemstats", "kwalletd6", "org_kde_powerde", "polkit-kde-auth", "elogind", "init",
        "openrc", "ollama", "llama-server", "claude", "forge_console.py", "mfw_bar.py", "forge_local.py", "login", "bash", "zsh", "fish",
        "ssh-agent", "gpg-agent", "at-spi-bus-laun", "xdg-desktop-por", "bwrap"}
OPEN = {"monitor": ["plasma-systemmonitor"], "network": ["systemsettings", "kcm_networkmanagement"],
        "sound": ["systemsettings", "kcm_pulseaudio"], "display": ["systemsettings", "kcm_kscreen"],
        "files": ["xdg-open", os.path.expanduser("~")], "console": ["aikonsole"], "drives": ["aikonsole", "show", "drives"]}


def read(path, default=None):
    try:
        with open(path) as f:
            return f.read().strip()
    except (OSError, UnicodeDecodeError):
        return default


def num(path, scale=1.0):
    try:
        return float(read(path)) / scale
    except (TypeError, ValueError):
        return None


def run(args, timeout=4):
    try:
        r = subprocess.run(args, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)
        return r.stdout if r.returncode == 0 else ""
    except (OSError, subprocess.SubprocessError):
        return ""


# --------------------------------------------------------------------------
# the board's own sensors: everything the kernel's drivers show
# --------------------------------------------------------------------------
KINDS = {"temp": ("temps", 1000), "fan": ("fans", 1), "in": ("volts", 1000), "power": ("watts", 1e6)}
CHIPS = {"coretemp": "CPU", "k10temp": "CPU", "zenpower": "CPU", "acpitz": "Board", "drivetemp": "Drive", "nvme": "SSD"}


def hwmon(root="/sys/class/hwmon"):
    """{temps, fans, volts, watts}: lists of {name, value, high, chip}. Only readings that mean something."""
    out = {k: [] for k, _ in KINDS.values()}
    for d in sorted(glob.glob(os.path.join(root, "hwmon*")), key=lambda p: int(re.sub(r"\D", "", os.path.basename(p)) or 0)):
        chip = read(os.path.join(d, "name"), "?")
        if chip.startswith("ucsi_"):                 # a USB-C socket's negotiation, not a sensor
            continue
        for path in sorted(glob.glob(os.path.join(d, "*_input")),
                           key=lambda p: [int(x) if x.isdigit() else x for x in re.split(r"(\d+)", os.path.basename(p))]):
            m = re.fullmatch(r"(temp|fan|in|power)(\d+)_input", os.path.basename(path))
            v = num(path, KINDS[m[1]][1]) if m else None
            if v is None or (m[1] == "temp" and not 0 < v < 125):      # unplugged probes read -60, 0 or 127
                continue
            base = path[:-len("_input")]
            label = read(base + "_label")
            who = read(os.path.join(d, "device", "model"), "") or CHIPS.get(chip, chip)
            name = f"{who} {label}" if label else f"{who} {m[1]} {m[2]}" if chip not in ("drivetemp", "nvme") else who
            if chip == "coretemp":
                name = "CPU" if (label or "").startswith("Package") else label or name
            high = num(base + "_crit", KINDS[m[1]][1]) or num(base + "_max", KINDS[m[1]][1])
            out[KINDS[m[1]][0]].append({"name": name.strip(), "value": round(v, 3 if m[1] == "in" else 1), "chip": chip,
                                        "high": high if high and 0 < high < 200 else None})
    return out


def missing(sensors, modules=None):
    """What this PC could still show, and the command that would let it (you run it: it needs root)."""
    modules = read("/proc/modules", "") if modules is None else modules
    loaded = {line.split()[0] for line in modules.splitlines() if line}
    want = []
    if not sensors["fans"] and not loaded & {"nct6775", "it87"}:
        maker = (read("/sys/class/dmi/id/board_vendor", "") or "").lower()
        want.append(("CPU and case fans, voltages, board temperatures", "it87" if "gigabyte" in maker else "nct6775"))
    if "drivetemp" not in loaded and glob.glob("/sys/block/sd*"):
        want.append(("drive temperatures", "drivetemp"))
    return {"what": [w for w, _ in want], "command": "sudo modprobe -a " + " ".join(m for _, m in want)} if want else None


# --------------------------------------------------------------------------
# NVIDIA, straight from its library: cheaper than nvidia-smi, and it knows each fan's real speed
# --------------------------------------------------------------------------
class _Mem(ctypes.Structure):
    _fields_ = [("total", ctypes.c_ulonglong), ("free", ctypes.c_ulonglong), ("used", ctypes.c_ulonglong)]


class _Util(ctypes.Structure):
    _fields_ = [("gpu", ctypes.c_uint), ("memory", ctypes.c_uint)]


class _Fan(ctypes.Structure):
    _fields_ = [("version", ctypes.c_uint), ("fan", ctypes.c_uint), ("speed", ctypes.c_uint)]


SLOWED = {0x4: "power limit", 0x8: "slowed by hardware", 0x20: "thermal limit", 0x40: "thermal limit", 0x80: "power brake"}


class Nvidia:
    def __init__(self):
        self.n, self.h, self.name = None, ctypes.c_void_p(), ""
        try:
            n = ctypes.CDLL("libnvidia-ml.so.1")
            if n.nvmlInit_v2() or n.nvmlDeviceGetHandleByIndex_v2(0, ctypes.byref(self.h)):
                return
            buf = ctypes.create_string_buffer(96)
            n.nvmlDeviceGetName(self.h, buf, 96)
            self.n, self.name = n, buf.value.decode("utf-8", "replace").replace("NVIDIA ", "").replace("GeForce ", "")
        except (OSError, AttributeError):
            pass

    def uint(self, fn, *args):
        v = ctypes.c_uint()
        try:
            return None if getattr(self.n, fn)(self.h, *args, ctypes.byref(v)) else v.value
        except AttributeError:                       # an older driver
            return None

    def rpm(self, i):
        f = _Fan(ctypes.sizeof(_Fan) | (1 << 24), i, 0)
        try:
            return None if self.n.nvmlDeviceGetFanSpeedRPM(self.h, ctypes.byref(f)) else f.speed
        except AttributeError:
            return None

    def read(self):
        if not self.n:
            return None
        mem, util = _Mem(), _Util()
        if self.n.nvmlDeviceGetMemoryInfo(self.h, ctypes.byref(mem)) or \
                self.n.nvmlDeviceGetUtilizationRates(self.h, ctypes.byref(util)):
            return None
        why = ctypes.c_ulonglong()
        try:
            self.n.nvmlDeviceGetCurrentClocksThrottleReasons(self.h, ctypes.byref(why))
        except AttributeError:
            pass
        mw, limit = self.uint("nvmlDeviceGetPowerUsage"), self.uint("nvmlDeviceGetEnforcedPowerLimit")
        pcie = [self.uint("nvmlDeviceGetPcieThroughput", k) for k in (1, 0)]       # KB/s to the card, from it
        return {"name": self.name, "util": util.gpu, "mem_busy": util.memory, "vram_used": mem.used, "vram_total": mem.total,
                "temp": self.uint("nvmlDeviceGetTemperature", 0), "temp_slow": self.uint("nvmlDeviceGetTemperatureThreshold", 1),
                "watts": mw and mw / 1000, "watts_max": limit and limit / 1000,
                "pstate": self.uint("nvmlDeviceGetPerformanceState"), "mhz_max": self.uint("nvmlDeviceGetMaxClockInfo", 0),
                "link": [self.uint("nvmlDeviceGetCurrPcieLinkGeneration"), self.uint("nvmlDeviceGetCurrPcieLinkWidth")],
                "mhz": self.uint("nvmlDeviceGetClockInfo", 0), "mem_mhz": self.uint("nvmlDeviceGetClockInfo", 2),
                "pcie": [k * 1024 if k is not None else None for k in pcie],
                "slowed": ", ".join(sorted({t for bit, t in SLOWED.items() if why.value & bit})),
                "fans": [{"name": f"GPU fan {i + 1}", "rpm": self.rpm(i), "pct": self.uint("nvmlDeviceGetFanSpeed_v2", i)}
                         for i in range(self.uint("nvmlDeviceGetNumFans") or 0)]}


# --------------------------------------------------------------------------
# processor, memory, drives, network
# --------------------------------------------------------------------------
def cpu_times(text):
    """{'cpu': (idle, total), 'cpu0': …} from /proc/stat."""
    out = {}
    for line in text.splitlines():
        if line.startswith("cpu"):
            f = line.split()
            v = [int(x) for x in f[1:9]]
            out[f[0]] = (v[3] + v[4], sum(v))
    return out


def busy(prev, cur):
    total = cur[1] - prev[1]
    return round(max(0.0, min(100.0, 100 * (1 - (cur[0] - prev[0]) / total))), 1) if total > 0 else 0.0


def meminfo(text):
    i = {k: int(v.split()[0]) * 1024 for k, v in (line.split(":", 1) for line in text.splitlines() if ":" in line)}
    return {"total": i.get("MemTotal", 0), "used": i.get("MemTotal", 0) - i.get("MemAvailable", 0),
            "cache": i.get("Cached", 0) + i.get("Buffers", 0) + i.get("SReclaimable", 0),
            "swap_total": i.get("SwapTotal", 0), "swap_used": i.get("SwapTotal", 0) - i.get("SwapFree", 0)}


def net_bytes(text):
    """(received, sent) over the real network cards."""
    rx = tx = 0
    for line in text.splitlines()[2:]:
        name, _, rest = line.partition(":")
        f = rest.split()
        if len(f) >= 9 and os.path.exists(f"/sys/class/net/{name.strip()}/device"):
            rx, tx = rx + int(f[0]), tx + int(f[8])
    return rx, tx


def disk_sectors():
    """{drive: (read bytes, written bytes, ms busy)}, whole drives only."""
    out = {}
    for d in os.listdir("/sys/block") if os.path.isdir("/sys/block") else []:
        s = (read(f"/sys/block/{d}/stat", "") or "").split()
        if not PLAIN.match(d) and len(s) >= 10 and (num(f"/sys/block/{d}/size") or 0) > 0:
            out[d] = (int(s[2]) * 512, int(s[6]) * 512, int(s[9]))
    return out


def places():
    """Mounted drives: {name, used, total}; each file system once."""
    out, seen = [], set()
    for line in (read("/proc/self/mounts", "") or "").splitlines():
        src, mnt = line.split()[:2]
        if not src.startswith("/dev/") or src in seen or mnt.startswith(("/boot", "/efi", "/var/lib/flatpak")):
            continue
        seen.add(src)
        try:
            s = os.statvfs(mnt.replace("\\040", " "))
        except OSError:
            continue
        if s.f_blocks:
            out.append({"name": "System" if mnt == "/" else os.path.basename(mnt).replace("\\040", " "),
                        "used": (s.f_blocks - s.f_bfree) * s.f_frsize, "free": s.f_bavail * s.f_frsize,
                        "total": s.f_blocks * s.f_frsize})
    return out


CPU = "/sys/devices/system/cpu"


def cores(times, prev, temps, root=CPU):
    """One entry per processor thread: {thread, core, util, mhz, temp, slowed}; temp is its physical core's."""
    heat = {m[1]: t["value"] for t in temps if (m := re.fullmatch(r"Core (\d+)", t["name"]))}
    out = []
    for k in sorted((k for k in times if k != "cpu"), key=lambda k: int(k[3:])):
        d = os.path.join(root, k)
        core = read(d + "/topology/core_id", k[3:])
        mhz = num(d + "/cpufreq/scaling_cur_freq", 1000)
        out.append({"thread": int(k[3:]), "core": int(core), "util": busy(prev[k], times[k]) if k in prev else 0.0,
                    "mhz": round(mhz) if mhz else None, "temp": heat.get(core),
                    "slowed": int(num(d + "/thermal_throttle/core_throttle_count") or 0)})
    return out


def boost(model, threads, root=CPU):
    """{base, max, on, now, governor}: is the processor above its base clock? None where the kernel doesn't say."""
    base = num(root + "/cpu0/cpufreq/base_frequency", 1000)
    if not base and (m := re.search(r"@ ([\d.]+)GHz", model)):
        base = float(m[1]) * 1000
    off, amd = read(root + "/intel_pstate/no_turbo"), read(root + "/cpufreq/boost")
    fastest = max((c["mhz"] or 0 for c in threads), default=0)
    return {"base": base, "max": num(root + "/cpu0/cpufreq/cpuinfo_max_freq", 1000), "now": fastest or None,
            "on": off == "0" if off is not None else amd == "1" if amd is not None else None,
            "boosting": bool(base and fastest > base * 1.005), "governor": read(root + "/cpu0/cpufreq/scaling_governor")}


def voltage(volts):
    """The processor's own voltage among the board's, or None (needs the board's driver)."""
    return next((v["value"] for v in volts if re.search(r"vcore|cpu core", v["name"], re.I)), None)


def gpu_heat(gpu):
    return [{"name": "GPU", "value": gpu["temp"], "high": gpu["temp_slow"], "chip": "nvidia"}] if gpu and gpu["temp"] else []


def working():
    """Is a local model in memory? Then the graphics card is awake anyway."""
    import mfw_base as fl
    return bool(fl.loaded_models())


class Reader:
    def __init__(self):
        self.gpu, self.prev, self.t = Nvidia(), {}, None
        self.model = next((line.split(":", 1)[1].strip() for line in (read("/proc/cpuinfo", "") or "").splitlines()
                           if line.startswith("model name")), "")
        self.energy = glob.glob("/sys/class/powercap/intel-rapl:0/energy_uj")

    def fast(self):
        now = time.monotonic()
        dt = now - self.t if self.t else 0
        self.t = now
        cpu, net, disk = cpu_times(read("/proc/stat", "") or ""), net_bytes(read("/proc/net/dev", "") or ""), disk_sectors()
        joules = num(self.energy[0], 1e6) if self.energy else None
        p, self.prev = self.prev, {"cpu": cpu, "net": net, "disk": disk, "joules": joules}

        def rate(new, old):
            return max(0, (new - old) / dt) if dt > 0 else 0
        have = bool(p and dt > 0)
        drives = [{"name": d, "model": (read(f"/sys/block/{d}/device/model") or d).strip(),
                   "read": rate(v[0], p["disk"][d][0]), "write": rate(v[1], p["disk"][d][1]),
                   "busy": min(100, rate(v[2], p["disk"][d][2]) / 10)}
                  for d, v in sorted(disk.items()) if have and d in p["disk"]]
        hw = hwmon()
        threads = cores(cpu, p["cpu"] if have else {}, hw["temps"])
        mhz = [c["mhz"] for c in threads if c["mhz"]]
        watts = None
        if joules is not None and have and p.get("joules") is not None and joules >= p["joules"]:
            watts = round((joules - p["joules"]) / dt, 1)
        gpu = self.gpu.read()
        fans = [{"name": f["name"], "rpm": f["value"], "pct": None} for f in hw["fans"] if f["value"] > 0] + \
            (gpu["fans"] if gpu else [])
        d = {"cpu": {"name": self.model, "util": busy(p["cpu"]["cpu"], cpu["cpu"]) if have else 0,
                        "cores": threads, "boost": boost(self.model, threads), "volt": voltage(hw["volts"]),
                        "slowed": max((c["slowed"] for c in threads), default=0),
                        "mhz": round(sum(mhz) / len(mhz)) if mhz else None, "watts": watts,
                        "load": (read("/proc/loadavg", "") or "0 0 0").split()[:3],
                        "temp": next((t["value"] for t in hw["temps"] if t["name"] == "CPU"),
                                     max((t["value"] for t in hw["temps"] if t["chip"] in ("coretemp", "k10temp")), default=None)),
                        "temp_high": next((t["high"] for t in hw["temps"] if t["name"] == "CPU"), None)},
                "mem": meminfo(read("/proc/meminfo", "") or ""), "gpu": gpu, "fans": fans,
                "temps": hw["temps"] + gpu_heat(gpu),
                "volts": hw["volts"], "watts": hw["watts"],
                "net": {"down": rate(net[0], p["net"][0]) if have else 0, "up": rate(net[1], p["net"][1]) if have else 0,
                        "down_all": net[0], "up_all": net[1]},
                "disk": {"drives": drives, "read": sum(d["read"] for d in drives), "write": sum(d["write"] for d in drives)},
                "pressure": pressure(), "uptime": num_first("/proc/uptime"), "missing": missing(hw)}
        d["all"] = sensors(d)
        return d


def sensors(d):
    """[{id, name, value, unit, high}] of every single reading; the ids stay the same, so a slot can be given one."""
    out = []

    def add(id_, name, value, unit, high=None):
        if value is not None:
            out.append({"id": id_, "name": name, "value": value, "unit": unit, "high": high})
    c, g, m = d["cpu"], d["gpu"], d["mem"]
    add("cpu", "CPU", c["util"], "%", 100)
    add("cpu.temp", "CPU temperature", c["temp"], "°", c["temp_high"])
    add("cpu.mhz", "CPU clock", c["mhz"], "MHz", c["boost"]["max"])
    add("cpu.volt", "CPU voltage", c["volt"], "V")
    add("cpu.watts", "CPU power", c["watts"], "W")
    add("cpu.load", "Load", float(c["load"][0]), "", len(c["cores"]) or None)
    for t in c["cores"]:
        add(f"thread{t['thread']}", f"Thread {t['thread'] + 1}", t["util"], "%", 100)
        add(f"thread{t['thread']}.mhz", f"Thread {t['thread'] + 1} clock", t["mhz"], "MHz", c["boost"]["max"])
    for kind, unit in (("temps", "°"), ("volts", "V"), ("watts", "W")):
        seen = {}
        for t in d[kind]:
            key = f"{kind}.{t['chip']}.{t['name']}"
            seen[key] = seen.get(key, 0) + 1
            add(key + (f".{seen[key]}" if seen[key] > 1 else ""), t["name"] + (" heat" if kind == "temps" else ""), t["value"], unit, t["high"])
    for i, f in enumerate(d["fans"]):
        add(f"fan{i}", f["name"], f["rpm"] if f["rpm"] is not None else f["pct"], "rpm" if f["rpm"] is not None else "%")
    if g:
        add("gpu", "GPU", g["util"], "%", 100)
        add("gpu.mem", "Graphics memory", g["vram_used"], "B", g["vram_total"])
        add("gpu.watts", "GPU power", g["watts"], "W", g["watts_max"])
        add("gpu.mhz", "GPU clock", g["mhz"], "MHz", g["mhz_max"])
        add("gpu.memmhz", "GPU memory clock", g["mem_mhz"], "MHz")
        add("gpu.membusy", "GPU memory busy", g["mem_busy"], "%", 100)
        add("gpu.in", "PCIe to the card", g["pcie"][0], "B/s")
        add("gpu.out", "PCIe from the card", g["pcie"][1], "B/s")
    add("mem", "Memory", m["used"], "B", m["total"])
    add("mem.cache", "Memory cache", m["cache"], "B", m["total"])
    add("mem.swap", "Swap", m["swap_used"], "B", m["swap_total"] or None)
    add("net.down", "Download", d["net"]["down"], "B/s")
    add("net.up", "Upload", d["net"]["up"], "B/s")
    for k in d["disk"]["drives"]:
        add(f"disk.{k['name']}.read", f"{k['model']} read", k["read"], "B/s")
        add(f"disk.{k['name']}.write", f"{k['model']} write", k["write"], "B/s")
        add(f"disk.{k['name']}.busy", f"{k['model']} busy", k["busy"], "%", 100)
    for k, v in d["pressure"].items():
        add(f"wait.{k}", f"Waiting for {({'io': 'drives', 'cpu': 'the processor'}).get(k, k)}", v, "%", 100)
    return out


def num_first(path):
    try:
        return float(read(path).split()[0])
    except (AttributeError, ValueError, IndexError):
        return None


def pressure():
    """How much of the last 10 s something waited for the processor, memory or a drive, in %."""
    out = {}
    for k in ("cpu", "memory", "io"):
        m = re.search(r"some avg10=([\d.]+)", read(f"/proc/pressure/{k}", "") or "")
        if m:
            out[k] = float(m[1])
    return out


# --------------------------------------------------------------------------
# the slow part: sound, brightness, the AI side
# --------------------------------------------------------------------------
BRIGHT = "org.kde.ScreenBrightness"


def prop(obj, iface, name):
    got = run(["gdbus", "call", "--session", "--timeout", "2", "-d", BRIGHT, "-o", obj, "-m",
               "org.freedesktop.DBus.Properties.Get", iface, name])
    return got


def displays():
    names = re.findall(r"display\d+", prop("/org/kde/ScreenBrightness", BRIGHT, "DisplaysDBusNames"))
    out = []
    for n in names:
        label = re.search(r"<'([^']*)'>", prop(f"/org/kde/ScreenBrightness/{n}", BRIGHT + ".Display", "Label"))
        vals = [re.search(r"<(?:\w+ )?(-?\d+)>", prop(f"/org/kde/ScreenBrightness/{n}", BRIGHT + ".Display", k))
                for k in ("Brightness", "MaxBrightness")]
        if all(vals) and int(vals[1][1]) > 0:
            out.append({"id": n, "label": plain(label[1] if label else n, 60), "value": int(vals[0][1]), "max": int(vals[1][1])})
    return out


def volume():
    m = re.search(r"Volume: ([\d.]+)(.*)", run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]))
    return {"pct": round(float(m[1]) * 100), "muted": "MUTED" in m[2]} if m else None


OBS_LOGS = [os.path.expanduser(p) for p in ("~/.var/app/com.obsproject.Studio/config/obs-studio/logs", "~/.config/obs-studio/logs")]
ON_AIR = {"log": "", "at": 0, "live": False}     # the log looked at, how far, and what its last start or stop said


def obs_runs():
    return bool(run(["pgrep", "-x", "-u", str(os.getuid()), "obs"]).strip())


def on_air(dirs=None, runs=obs_runs):
    """OBS is streaming: its own log says so (each look reads only what is new). A recording is not a stream."""
    logs = [p for d in dirs or OBS_LOGS for p in glob.glob(os.path.join(d, "*.txt"))]
    try:
        log = max(logs, key=os.path.getmtime)
        if log != ON_AIR["log"] or os.path.getsize(log) < ON_AIR["at"]:
            ON_AIR.update(log=log, at=0, live=False)
        with open(log, "rb") as f:
            f.seek(ON_AIR["at"])
            new = f.read()
    except (OSError, ValueError):                  # no OBS here, or its log just went away
        return False
    new = new[:new.rfind(b"\n") + 1]                # a half-written line waits for the next look
    ON_AIR["at"] += len(new)
    said = re.findall(rb"==== Streaming (Start|Stop) ====", new)
    if said:
        ON_AIR["live"] = said[-1] == b"Start"
    return ON_AIR["live"] and runs()               # an OBS that crashed never wrote its stop


def slow():
    out = {"volume": volume(), "places": places(), "onair": on_air()}
    ds = displays()
    out["screens"] = [{"id": d["id"], "label": d["label"], "pct": round(100 * d["value"] / d["max"])} for d in ds]
    out["brightness"] = round(100 * max(d["value"] / d["max"] for d in ds)) if ds else None
    import mfw_base as fl
    out["models"] = [{"name": m["name"], "vram": m["vram"], "ram": m["ram"]} for m in fl.loaded_models()]
    out["aikonsole"] = fl.aikonsole_dir() is not None
    if not out["aikonsole"]:                       # standalone: the AI tile shows only what Ollama has loaded
        return out
    try:
        import forge_mode
        import forge_swap
        import forge_attention
        out["needs"] = [plain(x, 80) for x in forge_attention.lines()][:4]
        out["mode"], out["mode_name"] = forge_mode.get(), forge_mode.MODES[forge_mode.get()]
        out["paused"] = forge_swap.paused() or ""
        u = json.loads(read(os.path.join(fl._OLD_STATE, "usage.json"), "{}"))
        out["claude"] = {k: {"used": u[k]["used"], "resets": u[k].get("resets", "")} for k in ("session", "week") if u.get(k)} \
            if time.time() - u.get("t", 0) < 3600 else {}
    except Exception as e:  # noqa: BLE001 — the meters must work even if the AI side doesn't
        out["ai_error"] = str(e)[:120]
    return out


# --------------------------------------------------------------------------
# Spotify, over the desktop's media interface (MPRIS): no account, no web requests of ours
# --------------------------------------------------------------------------
MPRIS, PLAYER = "org.mpris.MediaPlayer2", "org.mpris.MediaPlayer2.Player"
LIVE = 10**12                # microseconds; a live stream says it is longer than that
ART = re.compile(r"https://i\.scdn\.co/image/[a-f0-9]{20,64}")      # Spotify's own cover server, nothing else is loaded


class Spotify:
    dest = MPRIS + ".spotify"

    def __init__(self):
        self.bus = None

    def call(self, path, iface, method, args=None, dest=None, ms=800):
        try:
            if not self.bus:
                import gi
                gi.require_version("Gio", "2.0")
                from gi.repository import Gio
                self.bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
            return self.bus.call_sync(dest or self.dest, path, iface, method, args, None, 2, ms, None).unpack()   # 2: don't start it
        except Exception:  # noqa: BLE001 — not running, or no PyGObject: there is just no row
            return None

    def there(self):
        got = self.call("/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner", variant("(s)", (self.dest,)),
                        "org.freedesktop.DBus")
        return bool(got and got[0])

    def read(self):
        """What plays, as plain short text and numbers; {"running": False} without Spotify."""
        got = self.there() and self.call("/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties", "GetAll", variant("(s)", (PLAYER,)))
        if not got:
            return {"running": False}
        at = re.fullmatch(r"/com/spotify/track/([A-Za-z0-9]{10,40})", str((got[0].get("Metadata") or {}).get("mpris:trackid") or ""))
        return {**song(got[0]), "uri": "spotify:track:" + at[1] if at else ""}

    def do(self, what, arg=None, on=None):
        path, props = "/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties"
        if what == "open":
            return self.open()
        if what in ("find", "queue", "heart"):
            import mfw_spotify
            return mfw_spotify.ask(what, arg, on)
        if what == "login":
            import mfw_spotify
            return mfw_spotify.start_login()
        if what == "unlock":
            import mfw_spotify
            return "the wallet is open" if mfw_spotify.load(120) else "the wallet stayed closed"
        if not self.there():
            raise ValueError("that player isn't running")
        now = self.read()
        if what in ("play", "next", "previous"):
            self.call(path, PLAYER, {"play": "PlayPause", "next": "Next", "previous": "Previous"}[what])
        elif what == "skip":
            return self.skip(arg)
        elif what in ("list", "track"):
            import mfw_spotify
            if not str(arg).startswith("spotify:playlist:" if what == "list" else "spotify:track:") or not mfw_spotify.URI.fullmatch(str(arg)):
                raise ValueError("that is no playlist" if what == "list" else "that is no song")
            self.call(path, PLAYER, "OpenUri", variant("(s)", (arg,)), ms=3000)
        elif what == "shuffle":
            self.put("Shuffle", "b", not now.get("shuffle"))
        elif what == "repeat":
            order = ["None", "Playlist", "Track"]
            self.put("LoopStatus", "s", order[(order.index(now.get("repeat", "None")) + 1) % 3])
        elif what == "raise":
            self.call(path, MPRIS, "Raise")
        elif what in ("back", "forward"):
            self.call(path, PLAYER, "Seek", variant("(x)", (10_000_000 * (1 if what == "forward" else -1),)))
        elif what == "volume":
            self.put("Volume", "d", percent(arg) / 100)
        elif what == "seek":
            meta = (self.call(path, props, "Get", variant("(ss)", (PLAYER, "Metadata"))) or [{}])[0]
            track, length = meta.get("mpris:trackid"), meta.get("mpris:length") or 0
            if not track or not 0 < length < LIVE:
                raise ValueError("nothing to seek in")
            self.call(path, PLAYER, "SetPosition", variant("(ox)", (track, int(length * percent(arg) / 100))))
        else:
            raise ValueError(f"media {what}?")
        return ""

    def put(self, name, kind, value):
        self.call("/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties", "Set",
                  variant("(ssv)", (PLAYER, name, variant(kind, value))))

    def skip(self, uri):
        """To a song in the queue: there is no way to jump, so Next as often as it takes. Only while the queue still fits."""
        try:
            with open(os.path.join(DIR, "now.json")) as f:
                q = json.load(f).get("spot") or {}
        except (OSError, ValueError):
            q = {}
        m = self.read()
        at = next((i for i, t in enumerate(q.get("queue") or []) if t["uri"] == uri), -1)
        if at < 0 or q.get("song") != f"{m.get('artist')}\n{m.get('title')}":
            raise ValueError("the queue has moved on, look again in a moment")
        for i in range(at + 1):
            if i:
                time.sleep(0.25)
            self.call("/org/mpris/MediaPlayer2", PLAYER, "Next")
        return ""

    def open(self):
        """Its window to the front, or start it."""
        if self.there():
            self.call("/org/mpris/MediaPlayer2", MPRIS, "Raise")
            return ""
        args = ["flatpak", "run", "com.spotify.Client"] if not shutil.which("spotify") else ["spotify"]
        if args[0] == "flatpak" and not run(["flatpak", "info", "com.spotify.Client"]):
            raise ValueError("Spotify isn't installed")
        subprocess.Popen(args, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return "starting Spotify"


def mtv(m):
    """Spotify as a television channel of its own: [it] while it has a song, else []. A set shows it only when turned to it."""
    if not m.get("running") or not m.get("title"):
        return []
    return [{**m, "dest": "mtv", "app": "Spotify", "entry": "com.spotify.Client", "next": True, "previous": True,
             "seek": m.get("length", 0) > 0, "extra": True}]


class Tv(Spotify):
    """The other players: browsers (the tab that plays), VLC, mpv, Haruna … Each answers for itself."""
    NAME = re.compile(r"org\.mpris\.MediaPlayer2\.[\w.-]{1,120}")

    def names(self):
        got = self.call("/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames", None, "org.freedesktop.DBus")
        return sorted(n for n in (got[0] if got else []) if self.NAME.fullmatch(n)
                      and not n.startswith((MPRIS + ".spotify", MPRIS + ".playerctld", MPRIS + ".kdeconnect")))

    def read(self):
        """[{dest, app, can_next …}] of every player, what plays first."""
        out = []
        for n in self.names()[:8]:
            args = variant("(s)", (PLAYER,))
            got = self.call("/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties", "GetAll", args, n)
            who = self.call("/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties", "Get", variant("(ss)", (MPRIS, "Identity")), n)
            entry = self.call("/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties", "Get", variant("(ss)", (MPRIS, "DesktopEntry")), n)
            if got:
                p = got[0]
                out.append({**song(p), "dest": n, "app": plain(who[0] if who else n.rsplit(".", 1)[-1], 40),
                            "entry": plain(entry[0] if entry else "", 60) or n.split(".")[3], "next": bool(p.get("CanGoNext")),
                            "previous": bool(p.get("CanGoPrevious")), "seek": bool(p.get("CanSeek"))})
        for p in out:                                  # Stremio plays before it knows what: its name will do
            if not p["title"] and p["playing"]:
                p["title"] = p["app"]
        return sorted((p for p in out if p["title"]), key=lambda p: not p["playing"])

    def do(self, dest, what="", arg=None):
        if dest == "mtv":
            return Spotify().do(what, arg)
        if dest == "printer":
            if what != "raise":
                raise ValueError("the printer isn't run from here")
            subprocess.Popen(["xdg-open", SITE + "/print/"], start_new_session=True, stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return ""
        if dest not in self.names() or what == "open":
            raise ValueError("that player isn't running")
        self.dest = dest
        return super().do(what, arg)

    def there(self):
        return self.dest in self.names()


SITE = os.environ.get("FORGE_PRINT_SITE", "https://retr0plus.se")
BUSY = ("printing", "preparing", "paused")


def minutes(m):
    return f"{int(m) // 60} h {int(m) % 60:02d} min" if m >= 60 else f"{int(m)} min"


class Printer:
    """The 3D printer as a television channel, from the website's own pictures: the same JPEG its visitors get, asked for
    with its ETag (nothing new costs a 304). Far less than keeping OBS running. Pictures only while the channel is on."""
    STATUS, FRAME, WATCHED = 60.0, 5.0, 8.0

    def __init__(self):
        self.status, self.t, self.frame_t, self.etag, self.n, self.art, self.wait = {}, 0.0, 0.0, "", 0, "", 0.0

    def get(self, path, headers=None, most=3_000_000):
        import urllib.request
        import urllib.error

        class Stay(urllib.request.HTTPRedirectHandler):
            def redirect_request(self, *_a):
                return None                          # only this site answers
        req = urllib.request.Request(SITE + path, headers={"User-Agent": "maker-forge-widgets", **(headers or {})})
        try:
            with urllib.request.build_opener(Stay).open(req, timeout=6) as r:
                return r.status, r.headers, r.read(most)
        except urllib.error.HTTPError as e:
            return e.code, e.headers, b""
        except (OSError, ValueError):
            return 0, {}, b""

    def step(self, watched, now=None):
        """One round: asks only what is due. Runs in its own thread, so a slow site never holds up the readings."""
        now = time.time() if now is None else now
        if now < self.wait:
            return
        if now - self.t > (20 if self.busy() and watched else self.STATUS):
            self.t = now
            code, _, body = self.get("/api/print", most=100_000)
            try:
                d = json.loads(body) if code == 200 else None
            except ValueError:
                d = None
            if isinstance(d, dict):
                self.status = d
        key = str(self.status.get("jobKey") or "")
        if not (watched and self.busy() and re.fullmatch("[a-f0-9]{16}", key)):
            if not self.busy():
                self.art, self.etag = "", ""
            return
        if now - self.frame_t < self.FRAME:
            return
        self.frame_t = now
        code, head, body = self.get(f"/api/print-media?kind=camera&job={key}", {"If-None-Match": self.etag} if self.etag else {})
        if code == 200 and body[:3] == b"\xff\xd8\xff":
            self.etag, self.n = head.get("etag") or "", self.n + 1
            path = os.path.join(DIR, f"printer-{self.n % 2}.jpg")      # two names: the bar never reads a half-written one
            with open(path + ".new", "wb") as f:
                f.write(body)
            os.replace(path + ".new", path)
            self.art = f"file://{path}#{self.n}"
        elif code in (429, 503):
            try:
                self.wait = now + min(120, max(10, int(head.get("retry-after") or 20)))
            except ValueError:
                self.wait = now + 20

    def busy(self):
        return self.status.get("state") in BUSY

    def channel(self):
        """What the bar shows: the same fields as a player's; all text is plain and short."""
        s = self.status
        if not s:
            return None

        def n(k):
            v = s.get(k)
            return v if isinstance(v, (int, float)) and not isinstance(v, bool) and v >= 0 else None
        temps = s.get("temps") if isinstance(s.get("temps"), dict) else {}
        bed = temps.get("bed") if isinstance(temps.get("bed"), dict) else {}
        cur = bed.get("cur", bed.get("current"))
        bits = [f"{n('progress'):.0f} %" if n("progress") is not None else "", minutes(n("remainingMin")) + " left" if n("remainingMin") else "",
                f"layer {n('layer'):.0f}/{n('totalLayers'):.0f}" if n("layer") and n("totalLayers") else "",
                f"bed {cur:.0f}°" if isinstance(cur, (int, float)) else ""]
        state = plain(s.get("state"), 20) or "unknown"
        return {"running": True, "dest": "printer", "entry": "", "app": "3D printer", "playing": state == "printing",
                "title": (plain(s.get("job"), 80) or plain(s.get("printer"), 40)) if self.busy() else f"{plain(s.get('printer'), 40)}: {state}",
                "artist": "  ".join(b for b in bits if b) if self.busy() else "", "album": "", "art": self.art, "length": 0, "pos": 0,
                "progress": n("progress") if self.busy() else None, "volume": None, "next": False, "previous": False, "seek": False}


def picture(url):
    """A cover we show: Spotify's own server, or a picture a player keeps in your home. Nothing else is loaded."""
    if ART.fullmatch(url):
        return url
    if url.startswith("file://"):
        from urllib.parse import unquote
        path = os.path.realpath(unquote(url[7:]))
        home = os.path.realpath(os.path.expanduser("~"))
        if path.startswith((home + "/.var/app/", home + "/.cache/", home + "/.config/", home + "/.librewolf/")) and \
                path.lower().endswith((".png", ".jpg", ".jpeg")) and os.path.isfile(path):
            return "file://" + path
    return ""


def variant(kind, value):
    from gi.repository import GLib
    return GLib.Variant(kind, value)


def plain(v, n=200):
    return "".join(c for c in str(v or "") if c.isprintable()).strip()[:n]


def song(p):
    """The player's properties → {running, playing, title, artist, album, art, length, pos, volume, shuffle, repeat, station}."""
    m = p.get("Metadata") or {}
    artists = m.get("xesam:artist") or []
    title, artist = plain(m.get("xesam:title")), plain(", ".join(artists) if isinstance(artists, list) else artists)
    length, vol = m.get("mpris:length") or 0, p.get("Volume")
    return {"running": True, "playing": p.get("PlaybackStatus") == "Playing", "title": title, "artist": artist,
            "album": plain(m.get("xesam:album")), "site": site(m.get("xesam:url")), "art": picture(str(m.get("mpris:artUrl") or "")),
            "length": length / 1e6 if 0 < length < LIVE else 0, "pos": (p.get("Position") or 0) / 1e6,
            "volume": round(vol * 100) if isinstance(vol, (int, float)) else None, "shuffle": bool(p.get("Shuffle")),
            "repeat": p.get("LoopStatus") if p.get("LoopStatus") in ("Playlist", "Track") else "None", "station": station(title + artist)}


def site(url):
    """'https://www.twitch.tv/x' → 'twitch'; only the name, the address itself is not kept."""
    m = re.match(r"https?://(?:[\w-]+\.)*?([\w-]+)\.(?:co\.)?[a-z]{2,6}(?:[:/]|$)", str(url or "")[:300])
    return m[1].lower() if m else ""


def station(text):
    """Every song its own place on the dial, 88 to 108 MHz: the same sum as the website's radio."""
    h = 2166136261
    for c in text.encode("utf-16-le", "surrogatepass")[::2]:
        h = ((h ^ c) * 16777619) & 0xFFFFFFFF
    return round(88 + (h % 200) / 10, 1)


def alive(service, root="/run/openrc/daemons", procs="/proc"):
    """True when a program of this service runs. Without root, rc-status can't read every pid file (chrony's folder is
    closed to others) and calls such a service crashed while it works."""
    want = set()
    try:
        for name in os.listdir(os.path.join(root, os.path.basename(service))):
            with open(os.path.join(root, os.path.basename(service), name)) as f:
                want |= {os.path.basename(x[5:].strip()) for x in f if x.startswith("exec=") and x[5:].strip()}
    except OSError:
        return False
    for pid in filter(str.isdigit, os.listdir(procs)) if want else ():
        try:
            with open(os.path.join(procs, pid, "cmdline"), "rb") as f:
                if os.path.basename(f.read(4096).split(b"\0")[0].decode("utf-8", "replace")) in want:
                    return True
        except OSError:
            continue
    return False


def health():
    """{updates, restart, crashed}: what this system wants from you. Looks only: no network, no root."""
    out = {"updates": None, "restart": "", "crashed": []}
    if shutil.which("pacman"):                       # against the lists of your last refresh
        out["updates"] = len([x for x in run(["pacman", "-Qu"], 20).splitlines() if x and "[ignored]" not in x])
    kernel = os.uname().release
    if os.path.isdir("/usr/lib/modules") and not os.path.isdir(f"/usr/lib/modules/{kernel}/kernel"):
        out["restart"] = "the running kernel was replaced"
    if shutil.which("rc-status"):
        out["crashed"] = [plain(x, 40) for x in run(["rc-status", "--nocolor", "--crashed"], 10).split() if x and not alive(x)][:6]
    return out


def projects(root=os.path.expanduser("~/Projects")):
    """[{name, changed, ahead, behind}] of the repositories with something left to do, most first."""
    out = []
    for d in sorted(glob.glob(os.path.join(root, "*", ".git"))):
        repo = os.path.dirname(d)
        text = run(["git", "--no-optional-locks", "-C", repo, "status", "--porcelain=v2", "--branch"], 10)
        ab = re.search(r"^# branch\.ab \+(\d+) -(\d+)", text, re.M)
        one = {"name": os.path.basename(repo), "changed": len(re.findall(r"^[12u?] ", text, re.M)),
               "ahead": int(ab[1]) if ab else 0, "behind": int(ab[2]) if ab else 0, "saved": 0}
        if one["changed"] or one["ahead"] or one["behind"]:
            saved = run(["git", "--no-optional-locks", "-C", repo, "log", "-1", "--format=%ct"], 10).strip()
            one["saved"] = int(saved) if saved.isdigit() else 0
            out.append(one)
    return sorted(out, key=lambda p: -(p["changed"] + p["ahead"]))[:12]


def sing(words, hears, wanted):
    """The lyrics of what Spotify plays, while a lyrics tile is shown; asked once per song."""
    m = hears.get("now") or {}
    if not wanted or not m.get("running") or not m.get("title"):
        return
    key = f"{m['artist']}\n{m['title']}"
    if words.get("key") == key and not (words.get("offline") and time.time() - words["at"] > 60):
        return
    import mfw_lyrics
    got = mfw_lyrics.get(m["artist"], m["title"], m["length"])
    words.clear()
    words.update(got, key=key, at=time.time())


CATS = [("ember", "Ember"), ("fox", "Kit"), ("gem", "Gemmy"), ("llama", "Lulu"), ("owl", "Hoot"),
        ("whale", "Bubbles"), ("blob", "Blip")]


def steady():
    """What is looked at once a minute."""
    out = {"health": health(), "projects": projects(), "cats": []}
    try:                                             # what is left of today
        import forge_todo
        left = [t for t in forge_todo.load().get("tasks", []) if not t.get("done")]
        left.sort(key=lambda t: not t.get("star"))
        out["today"] = {"left": len(left), "next": plain(left[0]["text"], 80) if left else ""}
    except Exception:  # noqa: BLE001
        out["today"] = None
    try:                                             # the cats your to-do level has brought
        import forge_rewards
        import forge_todo
        out["cats"] = forge_rewards.cats_at(forge_rewards.level(forge_rewards.load(forge_todo.rewards_path()).get("xp", 0))[0])
    except Exception:  # noqa: BLE001 — standalone: the whole family lives in the cat room
        out["cats"] = [{"kind": k, "name": n} for k, n in CATS]
    try:
        import forge_remind
        out["reminders"] = [{"text": plain(r["text"], 80), "at": r["at"]} for r in forge_remind.load()[:3]]
    except Exception:  # noqa: BLE001
        out["reminders"] = []
    return out


def screen_locked():
    return "true" in run(["gdbus", "call", "--session", "--timeout", "2", "-d", "org.freedesktop.ScreenSaver", "-o",
                          "/ScreenSaver", "-m", "org.freedesktop.ScreenSaver.GetActive"])


# --------------------------------------------------------------------------
# the helper
# --------------------------------------------------------------------------
def write(data):
    os.makedirs(DIR, mode=0o700, exist_ok=True)
    tmp = f"{NOW}.{os.getpid()}"
    with open(tmp, "w") as f:
        json.dump(data, f, separators=(",", ":"))
    os.replace(tmp, NOW)


def age(path):
    try:
        return time.time() - os.stat(path).st_mtime
    except OSError:
        return 1e9


def wake():
    """A button changed something: the helper shows it with its next reading."""
    try:
        with open(os.path.join(DIR, "wake"), "w"):
            pass
    except OSError:
        pass


def serve():
    os.makedirs(DIR, mode=0o700, exist_ok=True)
    lock = open(LOCK, "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return 0                                     # one is running
    with open(BEAT, "a"):
        os.utime(BEAT)
    printer, rest, calm, words, hears = Printer(), {"on": False}, {}, {}, {}
    import mfw_spotify
    spot = mfw_spotify.Reader()

    def look():                                      # the website and the once-a-minute things, in their own time
        last = 0.0
        while True:
            if not rest["on"] and time.time() - last > 60:
                try:
                    calm.update(steady())
                except Exception:  # noqa: BLE001
                    pass
                last = time.time()
            if not rest["on"]:
                try:
                    printer.step(age(os.path.join(DIR, "watch-printer")) < Printer.WATCHED)
                except Exception:  # noqa: BLE001 — a strange answer must not end the channel
                    pass
                try:
                    sing(words, hears, age(os.path.join(DIR, "watch-lyrics")) < Printer.WATCHED)
                except Exception:  # noqa: BLE001 — no lyrics is no reason to stop
                    pass
            time.sleep(1)
    threading.Thread(target=look, daemon=True).start()

    def listen():                                    # Spotify's server, in its own time
        n = 0
        while True:
            try:
                wish = None if rest["on"] else mfw_spotify.asked()
                if wish:
                    spot.do(wish)
                    wake()
                if n % 4 == 0 and not rest["on"]:
                    m = hears.get("now") or {}
                    spot.step(bool(m.get("running")) and age(os.path.join(DIR, "watch-queue")) < Printer.WATCHED,
                              f"{m.get('artist')}\n{m.get('title')}" if m.get("running") else None, m.get("uri") or "")
            except Exception:  # noqa: BLE001 — no queue is no reason to stop
                pass
            n += 1
            time.sleep(0.25)
    threading.Thread(target=listen, daemon=True).start()
    started, r, extra, extra_t, locked, music, tv = time.time(), Reader(), {}, 0.0, False, Spotify(), Tv()
    import mfw_heat
    guard = mfw_heat.Guard(held=mfw_heat.stopped())

    def heat(temps, gpu):
        try:
            return guard.step(temps, gpu)
        except Exception:  # noqa: BLE001 — a strange sensor must not end the bar
            return {"level": "ok", "items": [], "held": False, "said": "the heat guard failed"}
    r.fast()
    time.sleep(0.4)
    code = os.stat(__file__).st_mtime
    while age(BEAT) < GONE or time.time() - started < GONE:
        try:
            if os.stat(__file__).st_mtime != code:   # AiKonsole was updated: the bar starts the new one
                break
        except OSError:
            break
        flag = os.path.join(DIR, "wake")
        woken = os.path.exists(flag)
        if woken:
            os.remove(flag)
        if woken or time.time() - extra_t > SLOW:
            locked, extra_t = screen_locked(), time.time()
            if not locked:
                extra = slow()
        rest["on"] = locked
        if locked:                                   # nobody looks: the graphics card may sleep
            gpu = r.gpu.read() if guard.held or working() else None     # local work at night is watched too
            heat(hwmon()["temps"] + gpu_heat(gpu), gpu)
            write({"t": time.time(), "locked": True})
            time.sleep(SLOW / 2)
            continue
        hears.update(now=music.read())
        d = r.fast()
        write({"t": time.time(), "locked": False, **d, "heat": heat(d["temps"], d["gpu"]), "media": hears["now"], "lyrics": dict(words), "spot": dict(spot.out), "tv": tv.read() + [c for c in [printer.channel()] if c], "mtv": mtv(hears["now"]), **dict(calm), **extra})
        for _ in range(int(EVERY / 0.2)):
            if os.path.exists(flag):
                break
            time.sleep(0.2)
    return 0


# --------------------------------------------------------------------------
# programs: the biggest, and asking one to close
# --------------------------------------------------------------------------
def proc(pid):
    """{name, ticks, start, mem, uid, parent} of one process, or None."""
    stat = read(f"/proc/{pid}/stat")
    statm = (read(f"/proc/{pid}/statm") or "").split()
    if not stat or len(statm) < 3:
        return None
    try:
        rest = stat.rsplit(")", 1)[1].split()
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            argv = f.read().decode("utf-8", "replace").split("\0")
        uid = os.stat(f"/proc/{pid}").st_uid
        return {"name": program(stat.split("(", 1)[1].rsplit(")", 1)[0], argv), "ticks": int(rest[11]) + int(rest[12]),
                "parent": int(rest[1]), "start": int(rest[19]), "uid": uid,
                "mem": max(0, int(statm[1]) - int(statm[2])) * os.sysconf("SC_PAGE_SIZE")}     # its own, not the shared part
    except (OSError, ValueError, IndexError):
        return None


def program(comm, argv):
    """What people call it: for python or node the script, else the program."""
    first = os.path.basename(argv[0]) if argv and argv[0] else comm
    if re.match(r"(python[\d.]*|node|perl|ruby|java)$", first):
        script = next((a for a in argv[1:] if a and not a.startswith("-")), "")
        return os.path.basename(script) or first
    first = first.split(" ")[0]
    return first if first and (first.startswith(comm[:8]) or len(comm) >= 15) else comm


def procs():
    return {int(p): d for p in os.listdir("/proc") if p.isdigit() and (d := proc(p))}


def kept(name, pid, d):
    return d["uid"] != os.getuid() or pid <= 2 or name in KEEP or name.startswith(("forge", "claude", "kwin"))


def grouped(before, after, dt):
    """One line per program, biggest first: {name, n, cpu, mem, pid, start, keep}. pid is the oldest of them."""
    tick, cores, groups = os.sysconf("SC_CLK_TCK"), os.cpu_count() or 1, {}
    for pid, d in after.items():
        g = groups.setdefault(d["name"], {"name": d["name"], "n": 0, "cpu": 0.0, "mem": 0, "pid": pid, "start": d["start"],
                                          "keep": False})
        b = before.get(pid)
        g["n"] += 1
        g["mem"] += d["mem"]
        if b and b["start"] == d["start"] and dt > 0:
            g["cpu"] += 100 * (d["ticks"] - b["ticks"]) / tick / dt / cores
        if (d["start"], pid) < (g["start"], g["pid"]):
            g["pid"], g["start"] = pid, d["start"]
        g["keep"] = g["keep"] or kept(d["name"], pid, d)
    return list(groups.values())


def top(by="cpu", n=8):
    a, t = procs(), time.monotonic()
    time.sleep(0.5)
    rows = grouped(a, procs(), time.monotonic() - t)
    rows.sort(key=lambda g: -g["mem" if by == "mem" else "cpu"])
    return [{**g, "cpu": round(g["cpu"], 1)} for g in rows[:n]]


def quit_program(pid, start):
    """SIGTERM to exactly that process (pid and start time), if it is yours and not part of the desktop."""
    pid, d = int(pid), proc(pid)
    if not d or d["start"] != int(start):
        raise ValueError("it has already closed")
    if kept(d["name"], pid, d):
        raise ValueError(f"{d['name']} is not closed from here")
    os.kill(pid, signal.SIGTERM)
    return f"asked {d['name']} to close"


# --------------------------------------------------------------------------
# what the buttons do
# --------------------------------------------------------------------------
def percent(text):
    v = int(float(text))
    if not 0 <= v <= 100:
        raise ValueError("0 to 100")
    return v


def set_volume(arg):
    if arg == "mute":
        args = ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]
    else:
        args = ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{percent(arg)}%"]
    run(args)
    v = volume()
    return "muted" if v and v["muted"] else f"volume {v['pct']} %" if v else "no sound output"


def set_brightness(arg, only=None):
    want = max(5, percent(arg))                      # never a black screen
    ds = displays()
    ds = [d for d in ds if d["id"] == only] if only else [d for d in ds if d["value"] > 0] or ds    # one you dimmed to 0 stays dark
    for d in ds:
        run(["gdbus", "call", "--session", "--timeout", "3", "-d", BRIGHT, "-o", f"/org/kde/ScreenBrightness/{d['id']}", "-m",
             BRIGHT + ".Display.SetBrightness", str(round(d["max"] * want / 100)), "1"])
    return f"brightness {want} %"


def free():
    import mfw_base as fl
    names = [m["name"] for m in fl.loaded_models()]
    for n in names:
        fl.unload_model(n)
    return "freed the graphics memory of " + ", ".join(names) if names else "no local model is loaded"


def next_mode():
    try:
        import forge_mode
    except ImportError:
        return "needs AiKonsole"
    order = list(forge_mode.MODES)
    forge_mode.put(order[(order.index(forge_mode.get()) + 1) % len(order)])
    return "Claude: " + forge_mode.MODES[forge_mode.get()]


def open_(what):
    args = OPEN.get(what)
    if not args or not shutil.which(args[0]):
        raise ValueError(f"can't open {what}")
    subprocess.Popen(args, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL)
    return f"opened {what}"


def project(name):
    """Its folder in the file manager; only a repository that is there."""
    path = os.path.join(os.path.expanduser("~/Projects"), name)
    if not re.fullmatch(r"[\w-][\w.-]*", name) or not os.path.isdir(os.path.join(path, ".git")):
        raise ValueError("no such project")
    subprocess.Popen(["xdg-open", path], start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return f"opened {name}"


def lock_screen():
    run(["gdbus", "call", "--session", "-d", "org.freedesktop.ScreenSaver", "-o", "/ScreenSaver", "-m",
         "org.freedesktop.ScreenSaver.Lock"])
    return "locked"


def act(cmd, args):
    if cmd in ("stop", "go"):
        try:
            import forge_stop
        except ImportError:
            return "needs AiKonsole"
        return forge_stop.stop() if cmd == "stop" else forge_stop.go()
    return {"volume": set_volume, "brightness": set_brightness, "free": free, "mode": next_mode, "lock": lock_screen, "media": Spotify().do, "tv": Tv().do,
            "open": open_, "quit": quit_program, "pop": pop, "project": project}[cmd](*args)


TILES = ("ai", "cats", "lan", "cores", "cpu", "disk", "fans", "gpu", "lyrics", "mem", "net", "now", "projects", "radio", "screens", "system", "temps", "todo", "tv", "tv2", "tv3", "tv4")


def pop_script(desktop, key, x, y, w, h):
    """Plasma's own script that puts one tile on a desktop as a widget of its own. Only known names and numbers get in."""
    if key not in TILES:
        raise ValueError(f"no tile called {plain(key, 20)}")
    desktop, x, y, w, h = (int(float(v)) for v in (desktop, x, y, w, h))
    w, h = max(120, min(4000, w)), max(80, min(4000, h))
    return (f'var d = desktopById({desktop}); var w = d.addWidget("se.retr0plus.makerforge.widgets", {max(0, x)}, {max(0, y)}, {w}, {h}); '
            f'w.currentConfigGroup = ["General"]; w.writeConfig("only", "{key}"); w.reloadConfig(); w.geometry = new QRectF({max(0, x)}, {max(0, y)}, {w}, {h}); print("made " + w.id);')


def pop(desktop, key, x, y, w, h):
    out = subprocess.run(["gdbus", "call", "--session", "-d", "org.kde.plasmashell", "-o", "/PlasmaShell", "-m",
                          "org.kde.PlasmaShell.evaluateScript", pop_script(desktop, key, x, y, w, h)],
                         capture_output=True, text=True, timeout=10)
    if out.returncode or "made " not in out.stdout:
        return f"Plasma didn't make the widget: {plain(out.stderr or out.stdout, 80)}. Its tile is under the wrench, + "
    return f"{key} is a widget of its own now"


def main(argv):
    cmd, args = (argv[0] if argv else "now"), argv[1:]
    if cmd == "serve":
        return serve()
    if cmd == "now":
        r = Reader()
        r.fast()
        time.sleep(1)
        print(json.dumps({"t": time.time(), **r.fast(), "media": Spotify().read(), "tv": Tv().read(), **steady(), **slow()}, indent=1, ensure_ascii=False))
    elif cmd == "top":
        print(json.dumps(top(*args[:1]), ensure_ascii=False))
    elif cmd in ("volume", "brightness", "free", "mode", "lock", "open", "quit", "stop", "go", "media", "tv", "pop", "project"):
        try:
            print(json.dumps({"said": act(cmd, args)}, ensure_ascii=False))
        except (ValueError, TypeError, OSError) as e:
            print(json.dumps({"error": str(e)}, ensure_ascii=False))
            return 1
        wake()
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

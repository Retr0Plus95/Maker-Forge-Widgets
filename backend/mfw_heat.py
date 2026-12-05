#!/usr/bin/env python3
"""Maker Forge Heat — warns when something in the PC is too hot, and takes the load off before it gets worse.

Three steps, each only after it has lasted (a spike is no reason):
    warm      the bar says so
    hot       local work nobody waits for holds (forge_local.thermal_wait, the CPU and the graphics card)
    critical  local work stops and the local models leave the graphics card; both may start again once it is cool
It never closes a program, changes a fan or the power, and never switches the PC off: the chips do that themselves.
Limits: settings.json, "thermal" (auto_stop: false only warns). The bar's helper (mfw_bar.py) looks every 2 s.

    mfw_heat.py            what it thinks now, with the limits
"""
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
import mfw_base as fl  # noqa: E402

LEVELS = ("ok", "warm", "hot", "critical")
LASTS = {"warm": 15, "hot": 10, "critical": 6}     # seconds above a limit before it counts
COOLER = 4                                         # °C below a limit before that step is over
CALM = 60                                          # seconds without anything hot before stopped work may go on
REASON = "stopped by heat"
AGAIN = 600                                        # seconds between two notifications about the same thing


def limits(t, s=None):
    """(warm, hot, critical) for a reading {name, value, high, chip}, or None when it has no sensible limit."""
    s = s or fl.thermal_settings()
    chip, high = t.get("chip") or "", t.get("high")
    if chip in fl.CPU_SENSORS:
        return s["cpu_warn"], s["cpu_pause"], s["cpu_crit"]
    if chip == "nvidia":
        return s["gpu_warn"], s["gpu_pause"], s["gpu_crit"]
    if chip == "drivetemp":                        # a hard disk
        return s["drive_warn"], s["drive_warn"] + 5, s["drive_crit"]
    if chip == "nvme":
        top = high or 85
        return top - 15, top - 8, top - 3
    if high and high >= 60:
        return high * 0.85, high * 0.92, high * 0.97
    return None


def fan_stopped(gpu):
    """The card is warm and not one of its fans turns. Cards that stop their fans do that far below 70°."""
    fans = [f["rpm"] if f.get("rpm") is not None else f.get("pct") for f in (gpu or {}).get("fans") or []]
    fans = [f for f in fans if f is not None]
    return bool(fans) and max(fans) == 0 and ((gpu or {}).get("temp") or 0) >= 70


class Guard:
    """Give it every reading; it remembers how long each has been too hot, and acts once."""

    def __init__(self, stop=None, go=None, tell=None, clock=time.time, held=False):
        self.stop, self.go, self.tell, self.clock = stop or halt, go or release, tell or notify, clock
        self.since, self.level, self.told = {}, {}, {}
        self.held = held                           # we stopped local work, and only then do we let it go on
        self.last_hot = self.clock()
        self.said = ""

    def rate(self, name, value, lim, now):
        """The step this reading is on: up after it lasted, down only when clearly cooler."""
        cur, was = 0, self.level.get(name, 0)
        for i, at in enumerate(lim, 1):
            key = (name, i)
            if value >= at:
                if now - self.since.setdefault(key, now) >= LASTS[LEVELS[i]] or was >= i:
                    cur = i
            else:
                self.since.pop(key, None)
                if was >= i and value > at - COOLER:
                    cur = i
        self.level[name] = cur
        return cur

    def step(self, temps, gpu=None):
        """→ {level, items: [{name, value, level, limit}], held, said} for the bar."""
        now, items, s = self.clock(), [], fl.thermal_settings()
        seen, whole = set(), any(t["name"] == "CPU" for t in temps)     # the package is its hottest core
        for t in temps:
            lim = limits(t, s)
            if not lim or t["name"] in seen or whole and re.fullmatch(r"Core \d+", t["name"]):
                continue
            seen.add(t["name"])
            n = self.rate(t["name"], t["value"], lim, now)
            if n:
                items.append({"name": t["name"], "value": round(t["value"]), "level": LEVELS[n], "limit": round(lim[n - 1]),
                              "chip": t.get("chip") or ""})
        if fan_stopped(gpu):
            if now - self.since.setdefault("fan", now) >= LASTS["hot"]:
                items.append({"name": "GPU fans stand still", "value": gpu["temp"], "level": "hot", "limit": 70, "chip": "fan"})
        else:
            self.since.pop("fan", None)
        for name in set(self.level) - seen:        # a sensor that is gone is not hot for ever
            del self.level[name]
        for key in [k for k in self.since if isinstance(k, tuple) and k[0] not in seen]:
            del self.since[key]
        items.sort(key=lambda i: -LEVELS.index(i["level"]))
        level = items[0]["level"] if items else "ok"
        # what local work can heat: the processor and the card. A hot disk gets a word, not a stop
        ours = [i for i in items if i["chip"] in fl.CPU_SENSORS or i["chip"] == "nvidia"]
        if ours:
            self.last_hot = now
        if not self.held and s["auto_stop"] and any(i["level"] == "critical" for i in ours):
            self.held = True
            self.said = self.stop()
        elif self.held and now - self.last_hot > CALM:
            self.held = False
            self.said = self.go()
        for i in items:
            if i["level"] == "critical" or i["chip"] in ("fan", "drivetemp", "nvme") and i["level"] == "hot":
                if now - self.told.get(i["name"], -AGAIN) >= AGAIN:    # the console itself tells about a hot CPU or GPU
                    self.told[i["name"]] = now
                    did = " " + self.said if i in ours and self.held else ""
                    self.tell(f"{i['name']}: {i['value']}°", f"Limit {i['limit']}°.{did}", i["level"])
        return {"level": level, "items": items[:4], "held": self.held, "said": self.said if self.held else ""}


def halt():
    """Stop local work and take the models off the graphics card. Nothing is lost: waiting jobs wait."""
    import threading

    try:
        import forge_stop
        import forge_swap
    except ImportError:                            # standalone: no queue to stop, just free the graphics card
        threading.Thread(target=unload, daemon=True).start()
        return "Too hot: the local models leave the graphics card."
    if forge_swap.paused():                        # you, or a game, already stopped it: not ours to start again
        threading.Thread(target=unload, daemon=True).start()
        return "Local work was already stopped; the models leave the graphics card."

    def work():
        forge_stop.stop()
        forge_swap.pause(REASON)                   # so that only this is undone once it is cool
        unload()
    threading.Thread(target=work, daemon=True).start()
    return "Local work stopped, the models leave the graphics card. It goes on when it has cooled."


def stopped():
    """Did heat stop local work (the helper may have restarted since)?"""
    try:
        import forge_swap
    except ImportError:
        return False
    return forge_swap.paused() == REASON


def unload():
    for m in fl.loaded_models():
        try:
            fl.unload_model(m["name"])
        except (OSError, ValueError):
            pass


def release():
    try:
        import forge_stop
        import forge_swap
    except ImportError:
        return ""
    if forge_swap.paused() != REASON:              # you stopped it meanwhile, or already let it go on
        return ""
    return forge_stop.go()


def notify(title, body, level):
    import shutil
    import subprocess
    if shutil.which("notify-send"):
        subprocess.Popen(["notify-send", "-a", "AiKonsole", "-i", "maker-forge-console", "-u", "critical" if level == "critical" else "normal",
                          "--", "🌡 " + title, body], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main(a):
    import mfw_bar
    gpu, temps = mfw_bar.Nvidia().read(), mfw_bar.hwmon()["temps"]
    if gpu and gpu["temp"]:
        temps.append({"name": "GPU", "value": gpu["temp"], "high": gpu["temp_slow"], "chip": "nvidia"})
    for t in temps:
        lim = limits(t)
        if lim:
            n = sum(t["value"] >= x for x in lim)
            print(f"{t['name']:24} {t['value']:5.0f}°  {LEVELS[n]:9} warm {lim[0]:.0f}  hot {lim[1]:.0f}  critical {lim[2]:.0f}")
    if fan_stopped(gpu):
        print("The graphics card is warm and its fans stand still")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

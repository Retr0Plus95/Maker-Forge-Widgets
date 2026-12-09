#!/usr/bin/env python3
"""Maker Forge Net — the home network: who is on it, what is new, which doors are open (nmap, no root).

Scans only a private IPv4 network this PC is in, and only at home: `home` remembers the router's MAC address,
and on any other network nothing is scanned. Names and banners from devices are data: cleaned, never run.

    forge net                     the devices, and what the security check says
    forge net home                this network is mine: the router's MAC is remembered, then it is scanned
    forge net sweep               who is here now (seconds)
    forge net scan [IP] [--full]  open ports and versions (common, risky and known ports; --full: all 65535)
    forge net ok IP|all · forge net name IP NAME · forge net forget IP
    forge net page                writes the radar page and prints where it is
    forge net look                JSON for the widget; starts a sweep in the background when the last one is old
    forge net wake MAC            wake-on-LAN: the magic packet to a device that is off
    forge net name64 MAC BASE64   name a device (the widget sends the name base64, so no text reaches a shell)
    forge net scan MAC            the widget's "scan this device"
"""
import base64
import fcntl
import ipaddress
import socket
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
import mfw_base  # noqa: E402
OWN = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "maker-forge-console", "nmap")
WEB = {"80": "http", "8080": "http", "443": "https", "8443": "https"}
# what a device probably is, from its maker, name and open ports: the first rule that fits
KINDS = (("printer", r"printer|epson|canon|brother|hp ?inc|hewlett|lexmark|kyocera", ("631", "9100", "515")),
         ("camera", r"camera|hikvision|dahua|reolink|axis|wyze|ezviz|amcrest", ("554",)),
         ("tv", r"tv|bravia|roku|chromecast|fire ?tv|webos|tizen|samsung electronics|lg electronics|vizio|nvidia shield", ("8008", "8009", "7000")),
         ("console", r"playstation|sony interactive|xbox|nintendo|steam ?deck|valve", ()),
         ("phone", r"iphone|ipad|android|pixel|galaxy|oneplus|xiaomi|huawei|oppo|motorola|apple", ("62078",)),
         ("speaker", r"sonos|echo|amazon|google home|nest|homepod|bose", ()),
         ("iot", r"espressif|esp32|esp8266|tuya|shelly|tasmota|raspberry|arduino|sonoff|philips hue|signify", ("1883", "8883")),
         ("computer", r"desktop|laptop|pc|intel|dell|lenovo|asus|micro-star|msi|gigabyte|asrock|framework|thinkpad", ("22", "3389", "445", "5900")))
SWEEP_EVERY, SCAN_EVERY, MAX_HOSTS, EVENTS = 120, 24 * 3600, 1024, 60
# port: (how bad 1-3, what it means)
RISKS = {21: (2, "FTP: passwords travel unencrypted"), 23: (3, "Telnet: passwords travel unencrypted, a favourite of botnets"),
         139: (1, "old Windows file sharing"), 445: (1, "file sharing (SMB): check that guests can't get in"),
         554: (2, "camera stream (RTSP): check that it asks for a password"), 1883: (2, "MQTT without encryption"),
         2375: (3, "Docker without a password: full control of that machine"), 3389: (2, "remote desktop"),
         5555: (3, "Android debugging (ADB): full control of that device"), 5900: (2, "VNC remote screen"),
         6379: (3, "Redis, often without a password"), 7547: (2, "router remote management (TR-069)"),
         9100: (1, "raw printing: anyone on the network can print"), 11434: (2, "Ollama: anyone on the network can use it"),
         11470: (1, "Stremio's server: no login")}


def state_dir():
    os.makedirs(mfw_base.STATE, exist_ok=True)
    return mfw_base.STATE


def path(name="net.json"):
    return os.path.join(state_dir(), name)


def load():
    try:
        with open(path()) as f:
            d = json.load(f)
    except (OSError, ValueError):
        d = {}
    d = d if isinstance(d, dict) else {}
    for k, v in (("home", ""), ("devices", {}), ("events", []), ("swept", 0), ("scanned", 0)):
        d.setdefault(k, v)
    return d


def write(name, text):
    fd, tmp = tempfile.mkstemp(dir=state_dir())          # mkstemp: only you can read it
    with os.fdopen(fd, "w") as f:
        f.write(text)
    os.replace(tmp, path(name))


class Lock:
    """One scan or change at a time; with wait=False a second one gives up (BlockingIOError)."""
    def __init__(self, name, wait=True):
        self.name, self.wait = name, wait

    def __enter__(self):
        self.f = open(path(self.name), "w")
        try:
            fcntl.flock(self.f, fcntl.LOCK_EX | (0 if self.wait else fcntl.LOCK_NB))
        except OSError:
            self.f.close()
            raise

    def __exit__(self, *a):
        self.f.close()


def change(fn):
    with Lock("net.lock"):
        d = load()
        got = fn(d)
        d["events"] = d["events"][-EVENTS:]
        write("net.json", json.dumps(d))
    return got


def clean(s, n=80):
    return re.sub(r"\s+", " ", "".join(c if c.isprintable() else " " for c in str(s or ""))).strip()[:n]


def run(*cmd, timeout=20):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, errors="replace", timeout=timeout).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def jrun(*cmd):
    try:
        return json.loads(run(*cmd) or "[]")
    except ValueError:
        return []


def nmap():
    """(program, environment), the system's nmap first, then AiKonsole's own copy."""
    exe = shutil.which("nmap")
    if exe:
        return exe, dict(os.environ)
    exe = os.path.join(OWN, "usr/bin/nmap")
    if not os.path.exists(exe):
        raise ValueError("nmap isn't installed: sudo pacman -S nmap")
    return exe, dict(os.environ, NMAPDIR=os.path.join(OWN, "usr/share/nmap"))


def vendors():
    for p in ("/usr/share/nmap/nmap-mac-prefixes", os.path.join(OWN, "usr/share/nmap/nmap-mac-prefixes")):
        try:
            with open(p, errors="replace") as f:
                return dict(x.rstrip("\n").split(" ", 1) for x in f if " " in x and not x.startswith("#"))
        except OSError:
            continue
    return {}


def is_random(mac):
    """A made-up (locally administered) address, as phones use."""
    try:
        return bool(int(mac[:2], 16) & 2)
    except ValueError:
        return False


def here():
    """{net, dev, ip, mac, gw, gwmac} of the network this PC is in; ValueError when it isn't one to scan."""
    r = next((x for x in jrun("ip", "-j", "-4", "route", "show", "default") if x.get("gateway")), None)
    if not r:
        raise ValueError("no network")
    a = next((x for x in jrun("ip", "-j", "addr", "show", "dev", r["dev"])), {})
    v4 = next((x for x in a.get("addr_info", []) if x.get("family") == "inet"), None)
    if not v4:
        raise ValueError("no IPv4 address")
    net = ipaddress.ip_network(f"{v4['local']}/{v4['prefixlen']}", strict=False)
    if not net.is_private or net.num_addresses > MAX_HOSTS:
        raise ValueError(f"{net} is not a small private network: not scanned")
    near = neighbours()
    if r["gateway"] not in near:
        run("ping", "-c1", "-W1", r["gateway"], timeout=4)
        near = neighbours()
    return {"net": str(net), "dev": r["dev"], "ip": v4["local"], "mac": a.get("address", ""), "gw": r["gateway"],
            "gwmac": near.get(r["gateway"], ("", ""))[0]}


def neighbours():
    """{ip: (mac, state)} from the kernel's ARP table."""
    return {x["dst"]: (x["lladdr"], (x.get("state") or [""])[0]) for x in jrun("ip", "-j", "-4", "neigh") if x.get("lladdr")}


def at_home(d, h):
    if not d["home"]:
        raise ValueError("say first that this network is yours: forge net home")
    if h["gwmac"] != d["home"]:
        raise ValueError("this is not your home network: not scanned")


def parse(xml):
    """{ip: {"up", "ms", "host", "ports": {"80": text}, "done"}} from nmap's XML; done: its ports were really looked at."""
    out = {}
    for h in ET.fromstring(xml).iter("host"):
        ip = next((a.get("addr") for a in h.iter("address") if a.get("addrtype") == "ipv4"), None)
        st = h.find("status")
        if not ip or st is None:
            continue
        t, name, ports = h.find("times"), h.find("hostnames/hostname"), {}
        for p in h.iter("port"):
            s, v = p.find("state"), p.find("service")
            if s is not None and s.get("state") == "open":
                got = {} if v is None else v.attrib
                ports[p.get("portid")] = clean(" ".join(x for x in (got.get("name"), got.get("product"), got.get("version")) if x))
        out[ip] = {"up": st.get("state") == "up", "ms": round(int(t.get("srtt", 0)) / 1000, 1) if t is not None else 0,
                   "host": clean(name.get("name")) if name is not None else "", "ports": ports,
                   "done": h.find("ports") is not None and h.get("timedout") != "true"}
    return out


def run_nmap(args, timeout):
    exe, env = nmap()
    r = subprocess.run([exe, *args, "-oX", "-"], capture_output=True, text=True, errors="replace", timeout=timeout, env=env)
    try:
        return parse(r.stdout)
    except ET.ParseError:
        raise ValueError("nmap: " + (clean(r.stderr, 200) or "no answer"))


def event(d, kind, key, text, now):
    d["events"].append({"t": int(now), "kind": kind, "key": key, "text": text})


def kind(v):
    if v.get("role") in ("router", "me"):
        return v["role"]
    text, ports = " ".join(str(v.get(k) or "") for k in ("name", "host", "vendor")).lower(), set(v.get("ports") or {})
    for name, words, telltale in KINDS:
        if re.search(words, text) or ports & set(telltale):
            return name
    return "phone" if is_random(v.get("mac", "")) else "unknown"


def day(v, now=None):
    """24 booleans, oldest hour first: was it seen in that hour?"""
    hour, seen = int((now or time.time()) // 3600), set(v.get("hours", []))
    return [hour - 23 + i in seen for i in range(24)]


def web(v):
    p = next((p for p in ("443", "8443", "80", "8080") if p in (v.get("ports") or {})), None)
    return f"{WEB[p]}://{v['ip']}" + ("" if p in ("80", "443") else f":{p}") if p and v.get("ip") else ""


def wake(mac):
    """The magic packet: six 0xff, then the MAC sixteen times, as broadcast to port 9. No root needed."""
    if not re.fullmatch(r"[0-9a-f]{2}(:[0-9a-f]{2}){5}", mac):
        raise ValueError("not a MAC address")
    packet = b"\xff" * 6 + bytes.fromhex(mac.replace(":", "")) * 16
    targets = {"255.255.255.255"}
    try:
        targets.add(str(ipaddress.ip_network(here()["net"]).broadcast_address))
    except (ValueError, OSError):
        pass
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        for t in targets:
            s.sendto(packet, (t, 9))
    return "wake-up sent"


def notify(d):
    """A desktop notice for each new device or newly open port since the last one (notify-send, if there)."""
    fresh = [e for e in d["events"] if e["t"] > d.get("notified", 0) and e["kind"] in ("new", "port")]
    if fresh and shutil.which("notify-send"):
        body = "\n".join(e["text"] for e in fresh[-4:]) + (f"\n…and {len(fresh) - 4} more" if len(fresh) > 4 else "")
        run("notify-send", "-a", "Maker Forge Widgets", "-i", "network-wired", "Home network", body, timeout=5)
    if d["events"]:
        d["notified"] = max(e["t"] for e in d["events"])


def label(v):
    return v.get("name") or v.get("host") or v.get("vendor") or ("private address (phone?)" if is_random(v.get("mac", "")) else "unknown")


def merge_sweep(d, h, seen, near, makers, now):
    """Who is here goes into d. Returns the keys of devices never seen before. The first sweep is the starting point."""
    first, new = not d["devices"], []
    found = {h["ip"]: (h["mac"], seen.get(h["ip"], {}))}
    net = ipaddress.ip_network(h["net"])
    for ip in set(seen) | set(near):
        mac, st = near.get(ip, ("", ""))
        if mac and ipaddress.ip_address(ip) in net and (seen.get(ip, {}).get("up") or st in ("REACHABLE", "DELAY")):
            found[ip] = (mac, seen.get(ip, {}))
    for v in d["devices"].values():
        v["here"] = False
    for ip, (mac, s) in found.items():
        v = d["devices"].get(mac)
        if v is None:
            v = d["devices"][mac] = {"mac": mac, "first": int(now), "ports": {}, "ok": first,
                                     "vendor": clean(makers.get(mac.replace(":", "").upper()[:6], ""), 40)}
            if not first:
                new.append(mac)
                event(d, "new", mac, f"new device {ip} · {label(v)}", now)
        hour = int(now // 3600)
        v["hours"] = [x for x in v.get("hours", []) if x > hour - 24 and x != hour] + [hour]
        v.update(ip=ip, last=int(now), here=True, ms=s.get("ms") or v.get("ms", 0), host=s.get("host") or v.get("host", ""),
                 role="me" if ip == h["ip"] else "router" if ip == h["gw"] else "")
    d["swept"] = int(now)
    return new


def merge_scan(d, got, now):
    """Open ports go into d; one that wasn't open at the last scan is an event."""
    for v in d["devices"].values():
        g = got.get(v.get("ip"))
        if not g or not g["done"] or not v.get("here"):
            continue
        old, ports = v.get("ports") or {}, dict(g["ports"])
        if v.get("scanned"):
            for p in sorted(set(ports) - set(old), key=int):
                event(d, "port", v["mac"], f"{v['ip']} new open port seen: {p} {ports[p]}".strip(), now)
        v["ports"], v["scanned"] = ports, int(now)
    d["scanned"] = int(now)


def sweep(wait=True):
    with Lock("net-scan.lock", wait):
        d, h = load(), here()
        at_home(d, h)
        seen = run_nmap(["-sn", "-T4", h["net"]], 120)
        near, makers = neighbours(), vendors()
        return change(lambda d: merge_sweep(d, h, seen, near, makers, time.time()))


def ports_to_try(d):
    """The 200 most common ports (nmap's own list), the risky ones and all that were ever open here: a known one that closes shows."""
    top = []
    for p in ("/usr/share/nmap/nmap-services", os.path.join(OWN, "usr/share/nmap/nmap-services")):
        try:
            with open(p, errors="replace") as f:
                rows = [x.split() for x in f if "/tcp" in x and not x.startswith("#")]
            top = [r[1].split("/")[0] for r in sorted(rows, key=lambda r: -float(r[2]))[:200]]
            break
        except (OSError, ValueError, IndexError):
            continue
    known = [p for v in d["devices"].values() for p in v.get("ports") or {}]
    return ",".join(str(p) for p in sorted({int(p) for p in [*top, *RISKS, 1716, 8883, *known]}))


def scan(ips=(), full=False):
    with Lock("net-scan.lock"):
        d, h = load(), here()
        at_home(d, h)
        net = ipaddress.ip_network(h["net"])
        ips = list(ips) or [v["ip"] for v in d["devices"].values() if v.get("here")]
        for ip in ips:
            if ipaddress.ip_address(ip) not in net:
                raise ValueError(f"{ip} is not in your network {net}")
        if not ips:
            return
        how = ["-p-", "--min-rate", "800", "--host-timeout", "15m"] if full else ["-p", ports_to_try(d), "--host-timeout", "3m"]
        got = run_nmap(["-sT", "-Pn", "-T4", "--max-retries", "2", "-sV", "--version-light", *how, *ips], 3600 if full else 900)
        change(lambda d: merge_scan(d, got, time.time()))


def firewall_off():
    """True when no firewall service runs (OpenRC; the live rules need root), None when that can't be told."""
    text = run("rc-status", "-a")
    return not re.search(r"^\s*(nftables|iptables|ip6tables|ufw|firewalld)\s+\[\s*started", text, re.M) if text else None


def findings(d, fw=None):
    """[{level 1-3, key, text}], worst first."""
    out = []
    for mac, v in d["devices"].items():
        if not v.get("ok"):
            out.append({"level": 3, "key": mac, "text": f"{v.get('ip')} · {label(v)}: new here, not confirmed by you"})
        for p in sorted(v.get("ports") or {}, key=int):
            if int(p) in RISKS:
                n, why = RISKS[int(p)]
                out.append({"level": n, "key": mac, "text": f"{v.get('ip')} port {p}: {why}"})
    if fw:
        me = next((m for m, v in d["devices"].items() if v.get("role") == "me"), "")
        out.append({"level": 2, "key": me, "text": "this PC: no firewall service is running"})
    return sorted(out, key=lambda f: -f["level"])


def view(d, why=""):
    f = findings(d, firewall_off())
    devs = [dict(v, key=k, label=label(v), random=is_random(k), kind=kind(v), day=day(v), web=web(v),
                 level=max([x["level"] for x in f if x["key"] == k], default=0))
            for k, v in d["devices"].items()]
    for v in devs:
        v.pop("hours", None)
    devs.sort(key=lambda v: (not v.get("here"), v.get("role") != "router", v.get("role") != "me", ipaddress.ip_address(v["ip"])))
    return {"t": int(time.time()), "home": bool(d["home"]), "why": why, "swept": d["swept"], "scanned": d["scanned"],
            "devices": devs, "findings": f, "events": d["events"][::-1][:20]}


def look():
    """What the widget shows. Off home nothing is started."""
    d, why = load(), ""
    try:
        at_home(d, here())
        if time.time() - d["swept"] > SWEEP_EVERY:
            subprocess.Popen([sys.executable, os.path.realpath(__file__), "tick"], stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    except (ValueError, OSError) as e:
        why = str(e)
    return view(d, why)


def tick():
    """A sweep; new devices are scanned at once, everything once a day."""
    try:
        new = sweep(wait=False)
    except BlockingIOError:
        return
    d = load()
    if time.time() - d["scanned"] > SCAN_EVERY:
        scan()
    elif new:
        scan([d["devices"][m]["ip"] for m in new])
    change(notify)


def find(d, ip):
    for k, v in d["devices"].items():
        if ip in (v.get("ip"), k):
            return k
    raise ValueError(f"no device {ip}")


def page():
    with open(os.path.join(HERE, "assets", "net", "radar.html")) as f:
        html = f.read()
    data = json.dumps(view(load())).replace("<", "\\u003c").replace("&", "\\u0026")
    write("radar.html", html.replace("/*DATA*/null", data))
    return path("radar.html")


def ago(t):
    s = int(time.time() - t)
    return "never" if not t else f"{s} s ago" if s < 90 else f"{s // 60} min ago" if s < 5400 else f"{s // 3600} h ago"


def show():
    v = view(load())
    for x in v["devices"]:
        print(f"{'●' if x.get('here') else '○'} {x['ip']:<15} {x['key']}  {x['label'][:32]:<32} {x.get('role', ''):<6} "
              f"{'' if x.get('ok') else 'NEW  '}{' '.join(sorted(x['ports'], key=int))}")
    print(f"\nlooked {ago(v['swept'])}, ports {ago(v['scanned'])}")
    for f in v["findings"]:
        print(f"{'!' * f['level']:<3} {f['text']}")
    for e in v["events"][:5]:
        print(f"    {time.strftime('%d %b %H:%M', time.localtime(e['t']))}  {e['text']}")


def kira(a):
    """With Kira installed her watchdog does the looking (forgecore/tools/net) and this tile is its quick view: the same
    buttons, sent to her as base64 JSON. Returns an exit code, or None when this command stays here."""
    root = mfw_base.kira_dir()
    if not root or not a:
        return None
    cmd, rest = a[0], a[1:]
    macs = [x for x in rest if re.fullmatch(r"[0-9a-f]{2}(:[0-9a-f]{2}){5}", x)]
    body = {"home": {"do": "home"}, "ok": {"do": "ok"}, "wake": {"do": "wake"}, "forget": {"do": "forget"},
            "scan": {"do": "scan", "profile": "normal"}}.get(cmd)
    if cmd == "name64" and len(rest) == 2:
        body = {"do": "name", "name": base64.b64decode(rest[1], validate=True).decode("utf-8", "replace")}
    if cmd == "look":
        args = ["look"]
    elif body is not None:
        if macs:
            body["key"] = macs[0]
        args = ["act", base64.b64encode(json.dumps(body).encode()).decode()]
    else:
        return None
    r = subprocess.run([sys.executable, "-m", "forgecore.tools.net", *args], cwd=root, capture_output=True, text=True,
                       errors="replace", timeout=60, stdin=subprocess.DEVNULL)
    if r.returncode:
        print((r.stderr or "Kira's watchdog didn't answer").strip()[-200:], file=sys.stderr)
        return r.returncode
    if cmd == "look":
        print(r.stdout.strip())
    else:
        try:
            got = json.loads(r.stdout)
            print("started in Kira" if got.get("job") else got.get("said") or "done")
        except ValueError:
            print("done")
    return 0


def main(a):
    handed = kira(a)
    if handed is not None:
        return handed
    cmd, rest = (a[0] if a else "list"), a[1:]
    ips = [x for x in rest if not x.startswith("-")]
    if cmd == "list":
        show()
    elif cmd == "home":
        mac = here()["gwmac"]
        if not mac:
            raise ValueError("the router's MAC address can't be read")
        change(lambda d: d.update(home=mac))
        sweep()
        scan()
        show()
    elif cmd == "sweep":
        sweep()
        show()
    elif cmd == "scan":
        sweep()
        d = load()
        scan([d["devices"][find(d, x)]["ip"] for x in ips], "--full" in rest)
        show()
    elif cmd == "ok" and ips:
        change(lambda d: [d["devices"][k].update(ok=True) for k in (list(d["devices"]) if ips[0] == "all" else [find(d, ips[0])])])
    elif cmd == "name" and len(rest) > 1:
        change(lambda d: d["devices"][find(d, rest[0])].update(name=clean(" ".join(rest[1:]), 40), ok=True))
    elif cmd == "name64" and len(rest) == 2:
        name = clean(base64.b64decode(rest[1], validate=True).decode("utf-8", "replace"), 40)
        change(lambda d: d["devices"][find(d, rest[0])].update(name=name, ok=True) if name
               else d["devices"][find(d, rest[0])].pop("name", None))
    elif cmd == "wake" and ips:
        print(wake(ips[0].lower()))
    elif cmd == "forget" and ips:
        change(lambda d: d["devices"].pop(find(d, ips[0])))
    elif cmd == "page":
        print(page())
    elif cmd == "look":
        print(json.dumps(look()))
    elif cmd == "tick":
        tick()
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except (ValueError, OSError, subprocess.SubprocessError) as e:
        sys.exit(f"net: {e}")

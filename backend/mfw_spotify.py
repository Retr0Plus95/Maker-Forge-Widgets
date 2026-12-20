#!/usr/bin/env python3
"""Maker Forge Spotify — the queue and your playlists, for the boxes beside the bar's lyrics (Spotify's web API).

    mfw_spotify.py login [CLIENT_ID]   connect once: your own free app at developer.spotify.com (needs Premium)
    mfw_spotify.py unlock              open the desktop's wallet, so the bar can read the login
    mfw_spotify.py status
    mfw_spotify.py logout              forget the login here

The login may read what plays, the queue, your playlists and saved songs, and may save a song and add to the queue, only when
you press those. Playing goes over the desktop's media interface.
The refresh token is kept in the desktop's wallet (Secret Service), never in a file. The bar's helper never asks for
the wallet's password by itself. Names that come back are data: plain text, cut short."""
import base64
import hashlib
import http.server
import json
import os
import re
import secrets
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ACCOUNTS, API = "https://accounts.spotify.com/", "https://api.spotify.com/v1/"
PORT = 8912
REDIRECT = f"http://127.0.0.1:{PORT}/callback"
SCOPES = ("user-read-playback-state user-read-currently-playing playlist-read-private "
          "user-library-read user-library-modify user-modify-playback-state")
ID = re.compile(r"[0-9a-f]{32}")
URI = re.compile(r"spotify:(?:track|episode|playlist):[A-Za-z0-9]{10,40}")
ART = re.compile(r"https://i\.scdn\.co/image/[a-f0-9]{20,64}")
KEEP = ["application", "aikonsole", "service", "spotify"]
QUEUE, LISTS = 30, 600     # seconds between two looks
MOST = 4_000_000


def path():
    import mfw_base as fl
    return os.path.join(fl.STATE, "spotify.json")


def client():
    """The app's client ID (no secret: it is in every login address), or ""."""
    try:
        with open(path()) as f:
            got = str(json.load(f).get("client") or "")
    except (OSError, ValueError, AttributeError):
        return ""
    return got if ID.fullmatch(got) else ""


def stamp():
    try:
        return os.stat(path()).st_mtime_ns
    except OSError:
        return 0


def keep_client(cid):
    os.makedirs(os.path.dirname(path()), exist_ok=True)
    tmp = f"{path()}.{os.getpid()}"
    with open(tmp, "w") as f:
        json.dump({"client": cid}, f)
    os.replace(tmp, path())


# --------------------------------------------------------------------------
# the wallet
# --------------------------------------------------------------------------
def locked():
    """True unless the wallet is surely open: asking a closed one would put up its password window."""
    try:
        r = subprocess.run(["gdbus", "call", "--session", "--timeout", "2", "-d", "org.freedesktop.secrets", "-o",
                            "/org/freedesktop/secrets/aliases/default", "-m", "org.freedesktop.DBus.Properties.Get",
                            "org.freedesktop.Secret.Collection", "Locked"], capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return True
    return r.returncode != 0 or "false" not in r.stdout


def load(wait=10):
    try:
        r = subprocess.run(["secret-tool", "lookup", *KEEP], capture_output=True, text=True, timeout=wait)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return r.stdout.strip() if r.returncode == 0 else ""


def store(token, wait=10):
    try:
        return subprocess.run(["secret-tool", "store", "--label=AiKonsole: Spotify login", *KEEP], input=token, text=True,
                              capture_output=True, timeout=wait).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


# --------------------------------------------------------------------------
# asking
# --------------------------------------------------------------------------
class Stay(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k):              # the token goes to Spotify's own address and nowhere else
        return None


OPEN = urllib.request.build_opener(Stay)


def fetch(url, token="", form=None, method=None, data=None):
    head = {"User-Agent": "bar-widget/1.0"}
    if token:
        head["Authorization"] = "Bearer " + token
    body = urllib.parse.urlencode(form).encode() if form else None
    if data is not None:
        head["Content-Type"], body = "application/json", json.dumps(data).encode()
    with OPEN.open(urllib.request.Request(url, body, head, method=method), timeout=8) as r:
        text = r.read(MOST)
    try:
        got = json.loads(text) if text else {}
    except ValueError:
        if method in ("PUT", "POST", "DELETE"):       # done; what it says doesn't matter
            return {}
        raise
    return got if isinstance(got, (dict, list)) else {}


def clean(v, n=120):
    return "".join(c for c in str(v or "") if c.isprintable()).strip()[:n]


def cover(images):
    """The smallest picture from Spotify's cover server; playlists' pictures elsewhere are left out."""
    ok = [i for i in images or [] if isinstance(i, dict) and ART.fullmatch(str(i.get("url") or ""))]
    return min(ok, key=lambda i: i.get("width") or 9999)["url"] if ok else ""


def track(t):
    """One song or episode → {uri, title, sub, art}, or None."""
    if not isinstance(t, dict) or not URI.fullmatch(str(t.get("uri") or "")):
        return None
    show, album = t.get("show") or {}, t.get("album") or {}
    sub = ", ".join(clean(a.get("name"), 60) for a in t.get("artists") or [] if isinstance(a, dict)) or clean(show.get("name"))
    return {"uri": t["uri"], "title": clean(t.get("name")), "sub": sub[:120], "art": cover(album.get("images") or t.get("images"))}


def queue_of(d):
    now = track(d.get("currently_playing"))
    return {"now": now["uri"] if now else "", "nowtitle": now["title"] if now else "", "queue": [x for x in map(track, (d.get("queue") or [])[:20]) if x]}


def behind(out, title):
    """The server still tells of the song before: drop what is played already. True if it was late."""
    if not title or out.get("nowtitle") == title:
        return False
    at = next((i for i, t in enumerate(out["queue"]) if t["title"] == title), -1)
    if at >= 0:
        out["queue"] = out["queue"][at + 1:]
    return True


def lists_of(d):
    out = []
    for p in d.get("items") or []:
        if isinstance(p, dict) and URI.fullmatch(str(p.get("uri") or "")):
            # called tracks until February 2026, items since
            n = (p.get("items") if isinstance(p.get("items"), dict) else p.get("tracks") or {}).get("total")
            out.append({"uri": p["uri"], "title": clean(p.get("name")) or "(no name)",
                        "sub": f"{n} songs" if isinstance(n, int) else "", "art": cover(p.get("images"))})
    return out[:100]


def asks_path():
    import mfw_bar
    return os.path.join(mfw_bar.DIR, "spot-ask.json")


def ask(what, arg, on=None):
    """A button's wish, left for the helper: only it holds the login."""
    if what == "find":
        arg = clean(urllib.parse.unquote(base64.b64decode(str(arg), validate=True).decode()), 100)
        if not arg:
            raise ValueError("search for what?")
    elif not re.fullmatch(r"spotify:track:[A-Za-z0-9]{10,40}", str(arg)):
        raise ValueError("that is no song")
    tmp = f"{asks_path()}.{os.getpid()}"
    with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        json.dump({"what": what, "arg": arg, "on": on == "on", "t": time.time()}, f)
    os.replace(tmp, asks_path())
    return {"find": "searching…", "queue": "adding it to the queue…", "heart": "saving…" if on == "on" else "taking it out…"}[what]


def asked():
    """The wish that waits, once; an old one is dropped."""
    try:
        with open(asks_path()) as f:
            got = json.load(f)
        os.remove(asks_path())
        return got if time.time() - got["t"] < 15 else None
    except (OSError, ValueError, KeyError, TypeError):
        return None


class Reader:
    """Held by the bar's helper, the only one that renews the login (a renewal may replace the refresh token)."""

    def __init__(self, fetch=fetch, locked=locked, load=load, store=store, client=client, clock=time.time, stamp=stamp):
        self.fetch, self.locked, self.load, self.store, self.client, self.clock, self.stamp = fetch, locked, load, store, client, clock, stamp
        self.token, self.until, self.wait, self.seen = "", 0.0, 0.0, None
        self.asked, self.again = {"queue": 0.0, "lists": 0.0}, 0
        self.uri, self.hearted, self.noted = "", None, 0.0
        self.song, self.out = None, {"state": "", "now": "", "song": "", "queue": [], "lists": [], "found": [], "foundfor": "", "heart": None, "note": "", "may": True}

    def renew(self):
        """→ "" with a good access token, else what is wrong."""
        if self.token and self.clock() < self.until:
            return ""
        cid = self.client()
        if not cid:
            return "login"
        if self.locked():
            return "locked"
        old = self.load()
        if not old:
            return "login"
        try:
            got = self.fetch(ACCOUNTS + "api/token", form={"grant_type": "refresh_token", "refresh_token": old, "client_id": cid})
        except urllib.error.HTTPError as e:
            if e.code in (400, 401):                  # taken back, or used up: only a new login helps
                return "login"
            raise
        scope = got.get("scope")                      # an older login may not do all of it
        self.out["may"] = not isinstance(scope, str) or all(x in scope.split() for x in SCOPES.split())
        new = got.get("refresh_token")
        if new and new != old and not self.store(new):
            return "locked"
        self.token, self.until = str(got.get("access_token") or ""), self.clock() + float(got.get("expires_in") or 3600) - 60
        return "" if self.token else "login"

    def say(self, text):
        self.out["note"], self.noted = text, self.clock()

    def do(self, wish):
        """One wish of yours: find, queue or heart."""
        what, arg = wish.get("what"), str(wish.get("arg") or "")
        try:
            bad = self.renew()
            if bad:
                self.out["state"] = bad
                return self.say("the wallet is locked" if bad == "locked" else "not connected: click the box to log in")
            if what == "find":
                got = self.fetch(API + "search?" + urllib.parse.urlencode({"q": arg, "type": "track", "limit": 10}), self.token)
                self.out.update(found=[x for x in map(track, (got.get("tracks") or {}).get("items") or []) if x], foundfor=arg)
                return None
            if not self.out["may"]:
                return self.say("log in once more: mfw_spotify.py login")
            if what == "queue":
                self.fetch(API + "me/player/queue?" + urllib.parse.urlencode({"uri": arg}), self.token, method="POST")
                self.asked["queue"] = self.clock() - QUEUE + 2
                self.say("added to the queue")
            elif what == "heart":
                how = "PUT" if wish.get("on") else "DELETE"
                try:
                    self.fetch(API + "me/library?" + urllib.parse.urlencode({"uris": arg}), self.token, method=how)
                except urllib.error.HTTPError as e:
                    if e.code not in (400, 411):      # Spotify's two pages differ: in the address, or as JSON
                        raise
                    self.fetch(API + "me/library", self.token, method=how, data={"uris": [arg]})
                self.hearted = arg
                if arg == self.uri:
                    self.out["heart"] = {"uri": arg, "on": bool(wish.get("on"))}
                self.say("saved to your songs" if wish.get("on") else "taken out of your songs")
        except urllib.error.HTTPError as e:
            if e.code == 401:
                self.token = ""
            self.say({403: "Spotify refused it", 404: "nothing plays: start Spotify first", 429: "Spotify says: later"}.get(e.code, f"Spotify: error {e.code}"))
        except (OSError, ValueError):
            self.say("Spotify can't be reached")
        return None

    def step(self, wanted, song, uri=""):
        """song: what the desktop says plays (any text); a new one asks for the queue again."""
        now = self.clock()
        if self.stamp() != self.seen:                 # a new login, or logged out
            self.seen, self.token, self.wait, self.asked = self.stamp(), "", 0.0, {"queue": 0.0, "lists": 0.0}
            self.hearted = None
            self.out.update(now="", queue=[], lists=[], found=[], foundfor="", heart=None)
        if self.out["note"] and now - self.noted > 6:
            self.out["note"] = ""
        if uri != self.uri:
            self.uri, self.out["heart"] = uri, None
        if song != self.song:                         # Spotify's server needs a moment to know
            self.song, self.again, self.asked["queue"] = song, 3, min(self.asked["queue"], now - QUEUE + 2)
        if not wanted or now < self.wait:
            return
        try:
            bad = self.renew()
            if bad:
                self.out.update(state=bad, queue=[], now="", lists=[])
                # each look starts programs and may ask Spotify. A new login changes the stamp, and that ends the wait
                self.wait = now + (60 if bad == "login" else 3)
                return
            if now - self.asked["queue"] >= QUEUE:
                self.asked["queue"] = now
                got = queue_of(self.fetch(API + "me/player/queue", self.token))
                if behind(got, (song or "").partition("\n")[2]) and self.again > 0:
                    self.again, self.asked["queue"] = self.again - 1, now - QUEUE + 4
                got.pop("nowtitle")
                self.out.update(got, song=song or "")
            if now - self.asked["lists"] >= LISTS:
                self.asked["lists"] = now
                self.out["lists"] = lists_of(self.fetch(API + "me/playlists?limit=50", self.token))
            self.out["state"] = "ok"
            if self.out["may"] and uri and (self.hearted != uri or self.out["heart"] is None):
                got = self.fetch(API + "me/library/contains?" + urllib.parse.urlencode({"uris": uri}), self.token)
                self.hearted = uri
                self.out["heart"] = {"uri": uri, "on": bool(got[0])} if isinstance(got, list) and got else {"uri": uri, "on": False}
        except urllib.error.HTTPError as e:
            if e.code == 401:
                self.token = ""
            after = str(e.headers.get("Retry-After") or "") if e.headers else ""
            self.wait = now + (min(3600, int(after)) if after.isdigit() else 60)
            self.out["state"] = "refused" if e.code == 403 else "busy" if e.code == 429 else "offline"
        except (OSError, ValueError):
            self.wait, self.out["state"] = now + 30, "offline"


# --------------------------------------------------------------------------
# connecting, once
# --------------------------------------------------------------------------
def challenge(verifier):
    return base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()


def login_url(cid, verifier, state):
    return ACCOUNTS + "authorize?" + urllib.parse.urlencode({
        "client_id": cid, "response_type": "code", "redirect_uri": REDIRECT, "scope": SCOPES, "state": state,
        "code_challenge_method": "S256", "code_challenge": challenge(verifier)})


def answer_of(target, state):
    """The browser's way back → the code, None for anything else. ValueError when you said no."""
    u = urllib.parse.urlsplit(target)
    q = dict(urllib.parse.parse_qsl(u.query))
    if u.path != "/callback" or not secrets.compare_digest(q.get("state", "").encode(), state.encode()):
        return None
    if not q.get("code"):
        raise ValueError("Spotify said: " + clean(q.get("error") or "no code", 60))
    return q["code"]


def wait_for_code(state, seconds=300):
    got = {}

    class Back(http.server.BaseHTTPRequestHandler):
        timeout = 10

        def do_GET(self):
            try:
                got["code"] = answer_of(self.path, state) or got.get("code")
            except ValueError as e:
                got["error"] = str(e)
            done = got.get("code") or got.get("error")
            self.send_response(200 if done else 404)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.end_headers()
            self.wfile.write(b"Done. You can close this tab." if done else b"?")

        def log_message(self, *a):                    # the code is not for the terminal
            pass

    with http.server.HTTPServer(("127.0.0.1", PORT), Back) as srv:
        srv.timeout, end = 1, time.time() + seconds
        while not got.get("code") and not got.get("error") and time.time() < end:
            srv.handle_request()
    if not got.get("code"):
        raise ValueError(got.get("error") or "no answer from the browser")
    return got["code"]


def login(cid=""):
    cid = cid or client()                             # connected before: the same app
    if not cid:
        print(f"1. https://developer.spotify.com/dashboard → Create app (free; your account needs Premium)\n"
              f"2. Redirect URI, exactly: {REDIRECT}\n   Tick \"Web API\", save\n3. Settings → copy the Client ID (not the secret)\n")
        cid = input("Client ID: ")
    cid = cid.strip()
    if not ID.fullmatch(cid):
        raise ValueError("that is no client ID: 32 characters, 0-9 and a-f")
    verifier, state = secrets.token_urlsafe(64), secrets.token_urlsafe(24)
    url = login_url(cid, verifier, state)
    print("Your browser opens. If it doesn't, open this yourself:\n" + url)
    try:
        subprocess.Popen(["xdg-open", url], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        pass
    code = wait_for_code(state)
    try:
        got = fetch(ACCOUNTS + "api/token", form={"grant_type": "authorization_code", "code": code, "redirect_uri": REDIRECT,
                                                 "client_id": cid, "code_verifier": verifier})
    except urllib.error.HTTPError as e:
        raise ValueError(f"Spotify refused the login ({e.code})") from None
    if not got.get("refresh_token"):
        raise ValueError("Spotify sent no login")
    if not store(got["refresh_token"], 180):          # may ask for the wallet's password: you are here
        raise ValueError("the wallet didn't take the login (locked?)")
    keep_client(cid)
    return "connected: the bar shows the queue and your playlists in a few seconds"


def start_login():
    """The widget's button. The browser asks you; without an app ID a terminal asks for that first."""
    with socket.socket() as s:
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        try:
            s.bind(("127.0.0.1", PORT))
        except OSError:
            return "the login waits in your browser already: press Agree there"
    cmd = [sys.executable, os.path.realpath(__file__), "login"]
    if not client():
        cmd = ["konsole", "--hold", "-e", *cmd]
    subprocess.Popen(cmd, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return "your browser opens: press Agree there" if client() else "a terminal asks for your Spotify app ID"


def status():
    """The app ID alone is no login: a new wallet starts empty."""
    if not client():
        return "not connected: mfw_spotify.py login"
    if locked():
        return "the wallet is locked"
    return "connected" if load() else "the wallet has no login (a new wallet?): mfw_spotify.py login"


def main(argv):
    cmd = argv[0] if argv else "status"
    try:
        if cmd == "login":
            print(login(*argv[1:2]))
        elif cmd == "unlock":
            print("open" if load(180) else "still locked, or not connected (mfw_spotify.py login)")
        elif cmd == "status":
            print(status())
        elif cmd == "logout":
            subprocess.run(["secret-tool", "clear", *KEEP], timeout=180)
            if os.path.exists(path()):
                os.remove(path())
            print("forgotten here. Spotify's side: spotify.com/account/apps")
        else:
            print(__doc__, file=sys.stderr)
            return 2
    except (ValueError, OSError, KeyboardInterrupt, EOFError, subprocess.TimeoutExpired) as e:
        print(f"spotify: {e or 'stopped'}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

#!/usr/bin/env python3
"""Lyrics for the song that plays, from lrclib.net (free, no account), kept on this PC.

    mfw_lyrics.py ARTIST TITLE [SECONDS]

Asked only while a lyrics tile is shown. What leaves the PC: artist, title and length of the song, nothing else.
The answer is data: plain text, cut short, never run."""
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

URL = "https://lrclib.net/api/"
MISS = 3 * 86400           # no lyrics found: ask again after three days
MOST = 4_000_000


def folder():
    import mfw_base as fl
    return os.path.join(fl.STATE, "lyrics")


def clean(text):
    return re.sub(r"[\x00-\x1f\x7f​-‏‪-‮⁦-⁩]", "", str(text or ""))[:200].strip()


def simple(title):
    """'Song (feat. X) - 2011 Remaster' → 'Song'."""
    t = re.sub(r"\s*[(\[](?:feat|ft|with|from|remaster|deluxe|live)[^)\]]*[)\]]", "", title, flags=re.I)
    return re.sub(r"\s+-\s+.*(?:remaster|version|edit|mix|live|mono|stereo).*$", "", t, flags=re.I).strip() or title


def parse(text):
    """LRC text → [{t, text}] by time. Lines without a time are left out."""
    out = []
    for line in str(text or "").splitlines()[:600]:
        marks = re.match(r"((?:\[\d{1,3}:\d{2}(?:[.:]\d{1,3})?\])+)(.*)", line.strip())
        if not marks:
            continue
        for m, s in re.findall(r"\[(\d{1,3}):(\d{2}(?:[.:]\d{1,3})?)\]", marks[1]):
            out.append({"t": round(int(m) * 60 + float(s.replace(":", ".")), 2), "text": clean(marks[2])})
    return sorted(out, key=lambda x: x["t"])


def shape(d):
    """lrclib's answer → {synced, lines}."""
    d = d if isinstance(d, dict) else {}
    lines = parse(d.get("syncedLyrics"))
    if lines:
        return {"synced": True, "lines": lines}
    plain = [{"t": 0, "text": clean(x)} for x in str(d.get("plainLyrics") or "").splitlines()[:300]]
    return {"synced": False, "lines": plain, "instrumental": bool(d.get("instrumental"))}


def ask(path, args):
    req = urllib.request.Request(URL + path + "?" + urllib.parse.urlencode(args), headers={"User-Agent": "lyrics-tile/1.0"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.loads(r.read(MOST))


def pick(found, seconds):
    """From a search: the one with times, and nearly the same length."""
    ok = [f for f in found if isinstance(f, dict) and (not seconds or abs((f.get("duration") or 0) - seconds) <= 6)]
    ok.sort(key=lambda f: (not f.get("syncedLyrics"), abs((f.get("duration") or 0) - (seconds or 0))))
    return ok[0] if ok else {}


def get(artist, title, seconds=0, fetch=ask, where=None):
    """{synced, lines, missing}; from the disk if it was asked before. A network fault is not remembered."""
    artist, title = clean(artist), clean(title)
    if not artist or not title:
        return {"synced": False, "lines": [], "missing": True}
    where = where or folder()
    path = os.path.join(where, hashlib.sha1(f"{artist}\n{title}\n{round(seconds)}".lower().encode()).hexdigest()[:20] + ".json")
    try:
        with open(path) as f:
            got = json.load(f)
        if not got.get("missing") or time.time() - os.path.getmtime(path) < MISS:
            return got
    except (OSError, ValueError):
        pass
    first = artist.split(",")[0].strip()
    try:
        args, got = {"artist_name": first, "track_name": simple(title)}, {"lines": []}
        if seconds:
            try:
                got = shape(fetch("get", {**args, "duration": round(seconds)}))
            except urllib.error.HTTPError as e:
                if e.code != 404:
                    raise
        if not got["lines"] and not got.get("instrumental"):
            found = fetch("search", args)
            got = shape(pick(found if isinstance(found, list) else [], seconds))
    except (OSError, ValueError):
        return {"synced": False, "lines": [], "missing": True, "offline": True}
    got["missing"] = not got["lines"]
    os.makedirs(where, exist_ok=True)
    tmp = f"{path}.{os.getpid()}"
    with open(tmp, "w") as f:
        json.dump(got, f, ensure_ascii=False)
    os.replace(tmp, path)
    return got


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    g = get(sys.argv[1], sys.argv[2], float(sys.argv[3]) if len(sys.argv) > 3 else 0)
    print(len(g["lines"]), "lines,", "with times" if g["synced"] else "no times", "(offline)" if g.get("offline") else "")

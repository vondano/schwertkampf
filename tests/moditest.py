#!/usr/bin/env python3
"""Test der Koop-Modi mit echten Prozessen über eine schlechte Leitung: Arena (mit Wechsel
zur Belagerung), Verteidigung, Belagerung und Helikopter-Mission, je Host und ein Mitspieler.
Aufruf: tests/moditest.py PFAD/ZU/godot [modus ...]"""
import json, os, subprocess, sys, tempfile, threading, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from leitung import proxy

G = sys.argv[1]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Modus -> Sekunden Host, Sekunden Mitspieler, wann er dazukommt, Schalter Host, Schalter Mitspieler
RUNS = {"arena": (34, 28, 2, ["stark=1", "wechsel=belagerung", "treffer=1"], []),
        "verteidigung": (34, 22, 9, [], []),        # kommt mitten im Kampf dazu
        "belagerung": (32, 27, 2, ["einstieg=5"], []),
        "heli": (32, 20, 2, ["einstieg=6"], ["tausch=1"])}      # übernimmt das Steuer und geht früher
chosen = sys.argv[2:] or list(RUNS)
ok = True


def check(what, good, info=""):
    global ok
    ok &= bool(good)
    print("OK    " if good else "FEHLER", what, info, flush=True)


def start(name, *args):
    log = open(f"{tempfile.gettempdir()}/moditest_{name}.log", "w+")
    return subprocess.Popen([G, "--headless", "--path", ROOT, "-s", "tests/modi.gd", "--", *args], stdout=log, stderr=subprocess.STDOUT), log


def play(mode, port, out):
    long, short, late, for_host, for_mate = RUNS[mode]
    threading.Thread(target=proxy, args=(port + 1, port), daemon=True).start()
    procs = [start(mode + "_host", "rolle=host", f"modus={mode}", f"port={port}", f"sekunden={long}", *for_host)]
    time.sleep(late)
    procs.append(start(mode + "_mit", "rolle=client", f"adresse=127.0.0.1:{port + 1}", f"sekunden={short}", *for_mate))
    texts = []
    for p, log in procs:
        try:
            p.wait(60)
        except subprocess.TimeoutExpired:
            p.kill()
        log.seek(0)
        texts.append(log.read())
    out[mode] = texts


out, threads = {}, []
for n, mode in enumerate(chosen):
    threads.append(threading.Thread(target=play, args=(mode, 24600 + n * 10, out)))
    threads[-1].start()
for t in threads:
    t.join()


def pairs(host, mate):
    """Gleichzeitige Zeilen von Host und Mitspieler im selben Aufbau"""
    for r in mate:
        h = min(host, key=lambda x: abs(x["t"] - r["t"]))
        if abs(h["t"] - r["t"]) < 0.16 and h["modus"] == r["modus"] and h.get("gen") == r.get("gen"):
            yield h, r


def high(values, share=0.9):
    values = sorted(values)
    return values[int(len(values) * share)] if values else 1e9


for mode in chosen:
    print("--", mode)
    texts = out[mode]
    for who, text in zip(("Host", "Mitspieler"), texts):
        bugs = [l for l in text.splitlines() if "ERROR" in l and "leaked" not in l and "still in use" not in l]
        check(f"{who}: keine Skriptfehler", not bugs and "ENDE" in text, bugs[:3])
    host, mate = ([json.loads(l[2:]) for l in t.splitlines() if l.startswith("Z ")] for t in texts)
    both = list(pairs(host, mate))
    check("gleichzeitig gespielt", len(both) > 25, len(both))
    if mode == "arena":
        check("mehrere Runden geschafft", max(r["runde"] for r in host) >= 2, max(r["runde"] for r in host))
        check("Mitspieler sieht dieselbe Runde", sum(h["runde"] == r["runde"] for h, r in both) > len(both) * 0.9)
        check("Wechsel zur Belagerung kommt an", mate[-1]["modus"] == "belagerung" and "gen" in mate[-1], mate[-1]["modus"])
        check("Treffer kommen an", any(r.get("treffer", 0) >= 4 for r in mate))
        continue
    lab = [(h, r) for h, r in both if "gen" in r]
    check("Getroffene stimmen überein", high([abs(h["besiegt"] - r["besiegt"]) for h, r in lab]) < 45 and (host[-1]["besiegt"] > 0 or mode != "verteidigung"),
          high([abs(h["besiegt"] - r["besiegt"]) for h, r in lab]))
    walls = [max([abs(a - b) for a, b in zip(h["steine"], r["steine"])] or [0]) for h, r in lab]
    check("Mauern gleichen sich an", sorted(walls)[len(walls) // 2] < 30, f"Median {sorted(walls)[len(walls) // 2]} Steine")
    check("Mitspieler ist sichtbar", any(r.get("mates") == 1 for r in host) and any(r.get("mates") == 1 for r in mate))
    check("nach dem Gehen ist er weg", host[-1]["mates"] == 0)
    if mode == "verteidigung":
        gaps = []
        for h, r in lab:
            theirs = {g[0]: g for g in h["gruppen"]}
            gaps += [((g[1] - theirs[g[0]][1]) ** 2 + (g[2] - theirs[g[0]][2]) ** 2) ** 0.5 for g in r["gruppen"] if g[0] in theirs]
        check("Gegnergruppen stehen gleich", high(gaps) < 2.0, f"90 % unter {high(gaps):.2f} m")
        check("Wellen stimmen", sum(h["welle"] == r["welle"] for h, r in lab) > len(lab) * 0.85)
    else:
        check("Gebäude zerstört", min(r["haeuser"] for r in host) < host[0]["haeuser"])
        check("Gegner wehren sich bei beiden", any(r.get("luft", 0) > 0 for r in host) and any(r.get("luft", 0) > 0 for r in mate))
        check("Ziele stimmen überein", sum(abs(h["haeuser"] - r["haeuser"]) <= 1 for h, r in lab) > len(lab) * 0.85)
    if mode == "heli":
        check("späterer Einstieg kommt an", host[0].get("stufe", 6) == 6 and any(r.get("stufe") == 6 for r in mate))
        gaps = [sum((a - b) ** 2 for a, b in zip(h["heli"], r["heli"])) ** 0.5 for h, r in lab]
        check("beide sitzen im selben Helikopter", high(gaps) < 8.0, f"90 % unter {high(gaps):.1f} m")
        check("Plätze getauscht", any(h["pilot"] == r["id"] and not r["schuetze"] and h["schuetze"] for h, r in lab))
        check("geht der Pilot, fliegt der Host", host[-1]["pilot"] == 1)
print("ERGEBNIS:", "OK" if ok else "FEHLER")
sys.exit(not ok)

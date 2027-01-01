#!/usr/bin/env python3
"""Netztest mit echten Prozessen: Host und zwei Mitspieler über eine künstlich
schlechte Leitung (40-55 ms je Richtung, 2 % Verlust), dazu ein Mitspieler mit
falscher Version. Aufruf: tests/netztest.py PFAD/ZU/godot"""
import tempfile, heapq, json, os, random, select, socket, subprocess, sys, threading, time

G = sys.argv[1]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def proxy(listen, target):
    front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    front.bind(("127.0.0.1", listen))
    backs, heap, n = {}, [], 0
    while True:
        wait = max(0, min(0.05, heap[0][0] - time.time())) if heap else 0.05
        for s in select.select([front, *backs.values()], [], [], wait)[0]:
            try:
                data, addr = s.recvfrom(65535)
            except OSError:
                continue
            if s is front:
                if addr not in backs:
                    b = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                    b.bind(("127.0.0.1", 0))
                    backs[addr] = b
                out, to = backs[addr], ("127.0.0.1", target)
            else:
                out, to = front, next(a for a, b in backs.items() if b is s)
            if random.random() < 0.02:
                continue
            n += 1
            heapq.heappush(heap, (time.time() + random.uniform(0.04, 0.055), n, out, to, data))
        while heap and heap[0][0] <= time.time():
            _, _, out, to, data = heapq.heappop(heap)
            out.sendto(data, to)


def run(name, **opt):
    log = open(f"{tempfile.gettempdir()}/netztest_{name}.log", "w+")
    args = [G, "--headless", "--path", ROOT, "-s", "tests/netz.gd", "--", *[f"{k}={v}" for k, v in opt.items()]]
    return name, subprocess.Popen(args, stdout=log, stderr=subprocess.STDOUT), log


threading.Thread(target=proxy, args=(24556, 24555), daemon=True).start()
# Geht das Abmelden von b verloren, merkt der Host es erst nach bis zu 15 s. So lange muss er noch laufen.
procs = [run("host", rolle="host", sekunden=39)]
time.sleep(1.5)
bad = "127.0.0.1:24556"
procs += [run("a", rolle="client", adresse=bad, sekunden=43, waffe="Lanze"),      # bleibt bis nach dem Host
          run("b", rolle="client", adresse=bad, sekunden=20, waffe="Streitkolben"),      # geht früher
          run("alt", rolle="client", adresse=bad, sekunden=4, version="0.1"),
          run("host2", rolle="host", sekunden=2)]                  # Port schon belegt
text, rows = {}, {}
for name, p, log in procs:
    try:
        p.wait(55)
    except subprocess.TimeoutExpired:
        p.kill()
    log.seek(0)
    text[name] = log.read()
    rows[name] = [json.loads(l[2:]) for l in text[name].splitlines() if l.startswith("Z ")]

ok = True
def check(what, good, info=""):
    global ok
    ok &= bool(good)
    print("OK    " if good else "FEHLER", what, info)

for name in text:
    bugs = [l for l in text[name].splitlines() if "ERROR" in l and "Couldn't create an ENet host" not in l]
    check(f"{name}: keine Skriptfehler", not bugs, bugs[:3])
check("falsche Version abgelehnt", "Verschiedene Versionen" in text["alt"])
check("belegter Port: spielt nicht", not any(r["spielt"] for r in rows["host2"]))
check("Mitspieler merkt Ende des Hosts", "GESCHLOSSEN Die Verbindung zum Host ist weg." in text["a"])
players = [sum(f[0] > 0 for f in r["f"]) for r in rows["host"]]
check("Host sah 3 Spieler, am Ende 2", max(players) == 3 and players[-1] == 2, f"{max(players)}, {players[-1]}")
check("mehrere Runden gespielt", sum(rows["host"][-1]["siege"]) >= 1, rows["host"][-1]["siege"])

by = {n: [int(l.split()[1]) for l in text[n].splitlines() if l.startswith("TREFFER")] for n in ("host", "a", "b")}
check("Mitspieler landen Treffer", any(i > 1 for i in by["a"] + by["b"]),
      {n: f"ausgeteilt {sum(i > 0 for i in v)}, eingesteckt {sum(i < 0 for i in v)}" for n, v in by.items()})
check("jeder entscheidet nur eigene Treffer", not any(i > 1 for i in by["host"]))
own = sum(l.startswith("STOSS") for n in by for l in text[n].splitlines())
other = sum(l.startswith("FREMDSTOSS") for n in by for l in text[n].splitlines())
check("Wegstöße kommen bei den anderen an", own and other >= own, f"{own} gestoßen, {other} bei anderen gesehen")
print("       abgetrennt:", sum(l.endswith(" ab") for n in "ab" for l in text[n].splitlines()), "bei Mitspielern,",
      sum(l.endswith(" ab") for l in text["host"].splitlines()), "beim Host")
last = {f[0]: f[7] for r in rows["host"] for f in r["f"]}
check("Waffen kommen an", {2.0, 0.75} <= {round(v, 2) for v in last.values()}, last)
for name in "ab":
    pos, sword, hp, n = [], [], 0, 0
    own_damage = False
    for r in rows[name]:
        h = min(rows["host"], key=lambda x: abs(x["t"] - r["t"]))
        if abs(h["t"] - r["t"]) > 0.06 or h["runde"] != r["runde"] or not r["spielt"]:
            continue
        theirs = {f[0]: f for f in h["f"]}
        for f in r["f"]:
            o = theirs.get(f[0])
            if o and f[6] and o[6]:
                n += 1
                pos.append(((f[1] - o[1]) ** 2 + (f[2] - o[2]) ** 2) ** 0.5)
                sword.append(((f[3] - o[3]) ** 2 + (f[4] - o[4]) ** 2) ** 0.5)
                hp += abs(f[5] - o[5]) > 0.1 or f[8] != o[8]
            if f[0] == r["id"] and f[5] < 100:
                own_damage = True
    pos.sort(); sword.sort()
    check(f"{name}: Positionen stimmen überein", n > 100 and pos[int(n * .95)] < 0.45,
          f"n={n} Median {pos[n//2]:.2f} m, 95% {pos[int(n*.95)]:.2f} m" if n else "keine Daten")
    if n:
        check(f"{name}: Lebenspunkte und Arme stimmen überein", hp / n < 0.06, f"abweichend {100*hp/n:.1f}% (Laufzeit)")
        print("       Schwertwinkel Median %.2f, 95%% %.2f rad" % (sword[n//2], sword[int(n*.95)]))
        check(f"{name}: hat Treffer abbekommen", own_damage)
print("ERGEBNIS:", "OK" if ok else "FEHLER")
sys.exit(not ok)

#!/bin/bash
# Alle Tests, möglichst gleichzeitig. Aufruf: tests/alle.sh PFAD/ZU/godot
G=$1; cd "$(dirname "$0")/.." || exit 1
L=$(mktemp -d)
E=$(timeout 40 "$G" --headless --path . --import 2>&1 | grep -E 'ERROR|at:.*res://')
if [ -n "$E" ]; then echo "$E" | head -20; exit 1; fi
S() { timeout 55 "$G" --headless --path . --fixed-fps 60 -s tests/smoke.gd -- "$1" >"$L/$1" 2>&1; }
timeout 80 python3 tests/netztest.py "$G" >"$L/netz" 2>&1 & N=$!
P=(); for t in ki maus gore; do S $t & P+=($!); done; wait "${P[@]}"
P=(); for t in waffen stich ziel; do S $t & P+=($!); done; wait "${P[@]}"
P=(); for t in menue block treffer; do S $t & P+=($!); done; wait "${P[@]}"
P=(); for t in stichblock ausholen; do S $t & P+=($!); done; wait "${P[@]}"
wait $N
timeout 110 python3 tests/moditest.py "$G" >"$L/modi" 2>&1 & M=$!
timeout 55 "$G" --headless --path . --fixed-fps 60 -s tests/modi_allein.gd >"$L/allein" 2>&1
timeout 110 "$G" --headless --path . --fixed-fps 60 -s tests/neues.gd >"$L/neues" 2>&1
timeout 55 "$G" --headless --path . --fixed-fps 60 -s tests/labor.gd >"$L/labor" 2>&1
timeout 55 "$G" --headless --path . --fixed-fps 60 -s tests/arsenal.gd >"$L/arsenal" 2>&1
wait $M
S gruppe        # misst Rechenzeit, deshalb fast allein
for t in ki maus gore waffen stich ziel menue block stichblock ausholen treffer labor arsenal gruppe netz allein neues modi; do
	echo "== $t"; grep -vE '^$|Godot E|leaked|cleanup|^Knochen.*true|backtrace' "$L/$t" | head -75
done
! grep -LE 'ERGEBNIS: (alles )?OK' "$L"/* | grep .

#!/bin/zsh
# Two silent copies of the game play together on this Mac and check each other. tools/coop_test.sh FOLDER
# tools/coop_test.sh FOLDER online [DELAY JITTER LOSS]   the same with a room code, through the relay, over a poor connection (ms, ms, percent)
# tools/coop_test.sh FOLDER live      through the real server in data/online.cfg
# WHAT=share tools/coop_test.sh ...  the other half: turrets, barrier, lamp, driving the tank. WHAT=sharefall ... online  going down, connections that break
# The one place where two windows run at once: they share the graphics chip, so the frame times say nothing about speed. APP=... tests a built app.
D="${1:?folder for pictures and logs}"; cd "${0:A:h:h}"; mkdir -p "$D"; rm -f "$D/places.json" "$D/code.txt" "$D/"*.mark(N)
OPT=(--windowed --resolution 960x600); MORE=(--here); HELP=()
[[ "$2" == live ]] && MORE=()  # through the real server, as players do
if [[ "$2" == online ]]; then
	"${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}" --headless --path relay -s relay.gd -- port=24817 bind=127.0.0.1 > "$D/relay.txt" 2>&1 & HELP+=$!
	python3 tools/bad_internet.py 24818 24817 ${3:-45} ${4:-12} ${5:-2} & HELP+=$!
	MORE=(--relay=127.0.0.1:24818)
fi
go() { if [[ -n "$APP" ]]; then "$APP" --audio-driver Dummy "$@"; else tools/run.sh ${LIMIT:-170} "$@"; fi }
go $OPT --position 0,60 -- --window $MORE --coop=host$WHAT="$D" > "$D/host.txt" 2>&1 & A=$!
go $OPT --position 740,60 -- --window $MORE --coop=guest$WHAT="$D" > "$D/guest.txt" 2>&1 & B=$!
wait $A; wait $B
(( $#HELP )) && kill $HELP 2>/dev/null
for n in host guest; do echo "== $n"; grep -E "^(ok|FAIL|      |COOPTEST|SHARETEST)|SCRIPT ERROR|KILLED|Unknown news|^ERROR" -A1 "$D/$n.txt" | grep -v "^--" | cut -c1-170 | uniq | head -60; done
[[ -f "$D/relay.txt" && "$2" == online ]] && { echo "== relay"; grep -E "ERROR|rooms" -A3 "$D/relay.txt" | tail -12; }

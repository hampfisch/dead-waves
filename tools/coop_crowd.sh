#!/bin/zsh
# 250 zombies with a robot friend, through the real server; then the friend's game is killed. tools/coop_crowd.sh FOLDER
D="${1:?folder}"; cd "${0:A:h:h}"; mkdir -p "$D"; rm -f "$D/kill" "$D/code.txt"
tools/run.sh 130 --windowed --resolution 960x600 -- --window --coop=crowd="$D" > "$D/host.txt" 2>&1 & A=$!
until [[ -s "$D/code.txt" ]] || ! kill -0 $A 2>/dev/null; do sleep 0.3; done
"${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}" --path . --audio-driver Dummy --windowed --resolution 640x400 --position 800,60 -- --window --preset=low --coop=friend --code="$(cat "$D/code.txt")" > "$D/friend.txt" 2>&1 & B=$!
until [[ -e "$D/kill" ]] || ! kill -0 $A 2>/dev/null; do sleep 0.3; done
kill -9 $B; wait $A
grep -E "^(ok|FAIL|      |CROWDTEST|SCRIPT)" -A1 "$D/host.txt" | grep -v "^--" | cut -c1-170; grep -E "SCRIPT|Unknown news" -A3 "$D/friend.txt" | head

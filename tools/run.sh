#!/bin/zsh
# Run Godot with a time limit: tools/run.sh SECONDS [godot args...]
LIMIT=$1; shift
"${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}" --path "${0:A:h:h}" "$@" &
PID=$!
( sleep $LIMIT; kill -9 $PID 2>/dev/null && echo "KILLED after ${LIMIT}s" ) &
W=$!
wait $PID; CODE=$?
pkill -P $W 2>/dev/null; kill $W 2>/dev/null
exit $CODE

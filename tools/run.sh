#!/bin/zsh
# Run Godot with a time limit: tools/run.sh SECONDS [godot args...]
# Playing (no extra arguments) has sound. Everything else is a test or a tool and stays silent; SOUND=1 overrides.
LIMIT=$1; shift
QUIET=()
(( $# )) && [[ -z $SOUND ]] && QUIET=(--audio-driver Dummy)
"${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}" --path "${0:A:h:h}" $QUIET "$@" &
PID=$!
( sleep $LIMIT; kill -9 $PID 2>/dev/null && echo "KILLED after ${LIMIT}s" ) &
W=$!
wait $PID; CODE=$?
pkill -P $W 2>/dev/null; kill $W 2>/dev/null
exit $CODE

#!/bin/zsh
# Two copies of the game on this Mac. tools/play_together.sh          you host, and a robot friend joins and plays along (small, silent)
#                                     tools/play_together.sh two      two ordinary copies: switch between the windows yourself
# In your copy: Play together, Host a game, then Start the game.
APP="${0:A:h:h}/build/Dead Waves.app"
[[ -d "$APP" ]] || { echo "Build the app first: tools/export.sh"; exit 1; }
open -n "$APP" --args -- --here
if [[ "$1" == two ]]; then
	open -n "$APP" --args --windowed --resolution 960x600 -- --here
else
	open -gn "$APP" --args --windowed --resolution 640x400 --audio-driver Dummy -- --window --here --preset=low --coop=friend
fi

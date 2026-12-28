#!/bin/zsh
# Rebuild the desert after changing tools/bake_terrain.py or the scatter. Needs a screen: the
# headless renderer silently drops instance positions.
cd "${0:A:h:h}"
"$HOME/Applications/Blender.app/Contents/MacOS/Blender" -b --factory-startup -P tools/bake_terrain.py -- --no-tex 2>&1 | grep -E "SEALED|LEAK|WRECKS|Error" 
tools/run.sh 100 --headless --import 2>&1 | grep -E "ERROR"
tools/run.sh 100 --windowed --resolution 320x200 -s tools/build_world.gd 2>&1 | grep -E "ERROR|saved"
tools/run.sh 100 --headless -s tools/bake_walk_grid.gd 2>&1 | grep -E "SCRIPT|saved"

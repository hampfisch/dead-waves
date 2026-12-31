#!/bin/bash
# Turns all twelve people into zombies, three at a time (about 3 minutes). Then import: tools/run.sh 300 --headless --import
cd "$(dirname "$0")/.." && mkdir -p build/raw
ls assets_src/people | grep -v LICENSE | xargs -P 3 -I{} sh -c '~/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P tools/make_people.py -- {} > build/raw/{}.log 2>&1; grep -E "PERSON|Error|line [0-9]" build/raw/{}.log'

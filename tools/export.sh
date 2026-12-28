#!/bin/zsh
# Build the standalone app. Needs a screen: headless export silently skips shader baking,
# which turns a 10 s first launch into a 60 s one.
cd "${0:A:h:h}"
APP="build/Dead Meridian.app"
tools/run.sh 290 --windowed --resolution 320x200 --editor --export-release macOS "$APP" 2>&1 | grep -E "ERROR"
codesign --verify --deep "$APP" && du -sh "$APP" && (cd build && ditto -c -k --keepParent "Dead Meridian.app" "Dead Meridian.zip")

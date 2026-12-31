#!/bin/zsh
# Build the standalone app. Needs a screen: headless export silently skips shader baking,
# which turns a 10 s first launch into a 60 s one.
# Apple's shader compiler now and then loses a temporary file and leaves an empty shader, so a build
# with any such error is thrown away and made again. Full log: build/export.log
cd "${0:A:h:h}"
# Another name as first argument builds beside the usual app, for when that one is being played.
NAME="${1:-Dead Waves}"
APP="build/$NAME.app"
for try in 1 2 3; do
	tools/run.sh 290 --windowed --resolution 320x200 --editor --export-release macOS "$APP" > build/export.log 2>&1
	grep -qiE "metal.*(error|empty library)|cannot parse the debug map|KILLED|export.*fail" build/export.log || { GOOD=1; break; }
	echo "try $try had a shader compiler error, building again"
done
[[ -n $GOOD ]] || { echo "EXPORT FAILED three times, see build/export.log"; exit 1; }
grep -A1 "ERROR" build/export.log | sort | uniq -c
codesign --verify --deep "$APP" && du -sh "$APP" || exit 1
# NOZIP=1 skips the zip
[[ -n $NOZIP ]] || { rm -f "build/$NAME.zip"; (cd build && ditto -c -k --keepParent "$NAME.app" "$NAME.zip") || exit 1; }
echo "EXPORTED"

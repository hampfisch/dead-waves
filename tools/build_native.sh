#!/bin/zsh
# Builds the small macOS plugin that keeps the loading picture moving. Needs Xcode's command line tools.
cd "${0:A:h:h}"; mkdir -p addons/smooth_loading
xcrun clang -O2 -fobjc-arc -fvisibility=hidden -dynamiclib -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 -Wno-unused-parameter \
	-framework Cocoa -framework QuartzCore -framework CoreText -framework ImageIO -framework CoreGraphics \
	native/smooth_loading.m -o addons/smooth_loading/libsmooth_loading.dylib && codesign -s - -f addons/smooth_loading/libsmooth_loading.dylib

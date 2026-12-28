#!/bin/zsh
# Builds build/MouseMatch.app for Apple silicon and Intel. Extra arguments go to swiftc.
# SIGN="Developer ID Application: ..." signs it for other people's Macs. Without it, only this Mac opens it.
set -e
cd "$(dirname "$0")"
VERSION=1.0.0
APP=build/MouseMatch.app
rm -rf $APP && mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $arch-apple-macos13 "$@" app/*.swift -o build/$arch &
done
wait
lipo -create build/arm64 build/x86_64 -output $APP/Contents/MacOS/MouseMatch
rm build/arm64 build/x86_64
[ -f app/AppIcon.icns ] && cp app/AppIcon.icns $APP/Contents/Resources/
cp LICENSE-windows-pointer-linux $APP/Contents/Resources/
cat > $APP/Contents/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>kr.eklab.mousematch</string>
  <key>CFBundleName</key><string>MouseMatch</string>
  <key>CFBundleExecutable</key><string>MouseMatch</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
P
codesign --force --options runtime ${SIGN:+--timestamp} --sign "${SIGN:--}" $APP

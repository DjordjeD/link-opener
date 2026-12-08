#!/bin/zsh
# Builds Link Opener.app and installs it to ~/Applications.
set -e
cd "${0:A:h}"
APP="Link Opener.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/"
swiftc -O main.swift -o "$APP/Contents/MacOS/LinkOpener"
codesign --force -s - "$APP"
mkdir -p ~/Applications
pkill -x LinkOpener 2>/dev/null || true
rm -rf ~/Applications/"$APP"
cp -R "$APP" ~/Applications/
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f ~/Applications/"$APP"
echo "Installed ~/Applications/$APP"

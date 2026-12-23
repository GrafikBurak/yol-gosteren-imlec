#!/bin/zsh
# "Yol Gösteren İmleç.app" paketini derler ve imzalar. Uygulamayı çalıştırmaz.
# Geliştirici sertifikası varsa onunla imzalar (yeniden derleyince izin tekrar sorulmaz), yoksa yerel (ad hoc) imza.
set -e
cd "${0:A:h}"
A="Yol Gösteren İmleç.app"
rm -rf "$A"
mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
cp Info.plist "$A/Contents/Info.plist"
cp logo/simge.icns "$A/Contents/Resources/Simge.icns"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macosx14.0" kaynak/*.swift -o "$A/Contents/MacOS/YolGosterenImlec"
IMZA=$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/{print $2; exit}')
codesign --force --timestamp=none -s "${IMZA:--}" "$A"
codesign --verify --strict "$A"
echo "Hazır: $PWD/$A"

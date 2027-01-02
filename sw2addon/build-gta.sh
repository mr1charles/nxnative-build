#!/bin/bash
# build-gta.sh UPSTREAM OUT SDK : the add-on for GTA V. SDK is iphoneos or iphonesimulator
set -eo pipefail; U=$1/dm/host; O=$2; S=$3; cd "$(dirname "$0")"; mkdir -p "$O"
T=arm64-apple-ios26.0; [ $S = iphonesimulator ] && T=$(uname -m)-apple-ios26.0-simulator
# GTA V: the Bluetooth code, the screen and the virtual gamepad in one dylib. Addon.m's pointers get other names than the Bluetooth code's variables it looks up.
xcrun --sdk $S clang -c -fobjc-arc -O1 -mno-global-merge -Wall -DGTA -target $T -I"$U" -I"$U/.." -I"$U/../gfx" -I. Gta.m -o "$O/Gta.o"
xcrun --sdk $S clang -c -fobjc-arc -O1 -Wall -DGTA -Dg_front=a_front -Dg_central=a_central -Dg_delegate=a_delegate -Dg_sessions=a_sessions -Dg_joy=a_joy -target $T -I"$U" -I. Addon.m -o "$O/AddonGta.o"
xcrun --sdk $S swiftc -O -swift-version 5 -target $T -D GTA -module-name Switch2GTA -import-objc-header Addon.h -emit-library PairingScreen.swift Shims.swift "$O/AddonGta.o" "$O/Gta.o" \
  -framework CoreBluetooth -Xlinker -install_name -Xlinker @rpath/Switch2GTA.dylib -o "$O/Switch2GTA.dylib"

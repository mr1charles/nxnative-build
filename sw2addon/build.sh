#!/bin/bash
# build.sh UPSTREAM OUT SDK : the add-on dylib. SDK is iphoneos or iphonesimulator
set -eo pipefail; U=$1/dm/host; O=$2; S=$3; cd "$(dirname "$0")"; mkdir -p "$O"
T=arm64-apple-ios26.0; [ $S = iphonesimulator ] && T=$(uname -m)-apple-ios26.0-simulator
xcrun --sdk $S clang -c -fobjc-arc -O1 -Wall -target $T -I"$U" -I. Addon.m -o "$O/Addon.o"
xcrun --sdk $S swiftc -O -swift-version 5 -target $T -module-name Switch2Pairing -import-objc-header Addon.h -emit-library PairingScreen.swift Shims.swift "$O/Addon.o" \
  -framework CoreBluetooth -Xlinker -install_name -Xlinker @rpath/Switch2Pairing.dylib -o "$O/Switch2Pairing.dylib"

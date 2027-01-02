#!/bin/bash
# build.sh OUT SDK : the clips dylib
set -eo pipefail; O=$1; S=$2; cd "$(dirname "$0")"; mkdir -p "$O"
T=arm64-apple-ios26.0; [ $S = iphonesimulator ] && T=$(uname -m)-apple-ios26.0-simulator
xcrun --sdk $S clang -dynamiclib -fobjc-arc -Werror=return-type -O1 -Wall -Wno-deprecated-declarations -target $T Clips.m -framework UIKit -framework Foundation -framework AVFoundation -framework CoreMedia -framework CoreGraphics \
  -framework ReplayKit -framework UniformTypeIdentifiers -install_name @rpath/Clips.dylib -o "$O/Clips.dylib"

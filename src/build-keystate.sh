#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")"
build=$(mktemp -d .keystate-build.XXXXXXXX)
trap 'rm -rf -- "$build"' EXIT
wayland-scanner client-header keystate.xml "$build/keystate-client-protocol.h"
wayland-scanner private-code keystate.xml "$build/keystate-protocol.c"
cc -std=c11 -O2 -Wall -Wextra -Werror -I"$build" $(pkg-config --cflags wayland-client) \
    keystate.c "$build/keystate-protocol.c" -o "$build/keystate-watcher" $(pkg-config --libs wayland-client)
mv -- "$build/keystate-watcher" ./keystate-watcher

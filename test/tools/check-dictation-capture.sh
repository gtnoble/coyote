#!/bin/sh
set -eu
repo=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/coyote-dictation-capture.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
: "${CC:=cc}"
: "${GNATMAKE:=gnatmake}"
: "${TIMEOUT:=timeout}"
cd "$tmp"
"$CC" -std=c11 -Wall -Wextra -Wpedantic -Werror -g \
    -DCOYOTE_CAPTURE_TEST -c "$repo/src/coyote_dictation_capture_c.c" -o capture.o
"$CC" -std=c11 -Wall -Wextra -Wpedantic -Werror -g \
    -DCOYOTE_CAPTURE_TEST -c "$repo/test/native/dictation_capture_fake_sdl.c" -o fake_sdl.o
"$GNATMAKE" -q -gnat2022 -gnata -I"$repo/src" \
    "$repo/test/native/dictation_capture_test.adb" \
    -largs capture.o fake_sdl.o
"$TIMEOUT" 15s ./dictation_capture_test

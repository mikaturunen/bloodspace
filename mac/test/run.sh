#!/bin/sh
# Builds and runs the C tests of the shim: plain, then with the address, undefined behaviour and
# thread sanitizers. They need no permission and don't touch other apps.
cd "$(dirname "$0")/.." || exit 2
dir=$(mktemp -d) || exit 2
trap 'rm -rf "$dir"' EXIT
fail=0
for sanitizer in '' address,undefined thread; do
  echo "== ${sanitizer:-plain}"
  mkdir "$dir/files"
  clang -g -O1 -fobjc-arc -Wall -Wextra -Werror -mmacosx-version-min=15.0 \
    ${sanitizer:+"-fsanitize=$sanitizer" -fno-sanitize-recover=all} \
    shim_ax_*.m shim_ui*.m test/shim_test.m -o "$dir/test" \
    -framework AppKit -framework ApplicationServices -framework Carbon -framework CoreAudio \
    -framework Security || exit 1
  "$dir/test" test/golden.txt "$dir/files" || fail=1
  rm -rf "$dir/files"
done
exit $fail

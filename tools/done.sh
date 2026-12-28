#!/bin/sh
# The build loop stops only when this passes. Prints every gap and exits 1 if there is one.
cd "$(dirname "$0")/.." || exit 2
export PATH="$HOME/.blood/bin:$PATH"
gaps=0
gap() { echo "GAP: $*"; gaps=$((gaps + 1)); }

stubs=$(grep -rl 'not implemented yet' --include='*.blood' . 2>/dev/null | grep -v '/\.')
[ -z "$stubs" ] || gap "$(echo "$stubs" | wc -l | tr -d ' ') files still say 'not implemented yet'"
for d in common wm mac server app server_fake cli app_test login_item; do [ -d "$d" ] || gap "package $d is missing"; done
foreign=$(git ls-files -co --exclude-standard | grep -E '\.(m|mm|c|cc|cpp|h|swift)$' | while read -r f; do [ ! -f "$f" ] || echo "$f"; done)
[ -z "$foreign" ] || gap "$(echo "$foreign" | wc -l | tr -d ' ') files are Objective-C, C or Swift instead of Blood"
# Asking where clang is stays allowed, because Blood links with the same tools.
compilers=$(grep -nE '^[^#]*\b(clang|swiftc)\b' tools/*.sh | grep -v -e '^tools/done.sh:' -e '--find clang')
[ -z "$compilers" ] || gap "scripts call a C or Swift compiler: $compilers"
live=$(git ls-files -co --exclude-standard '*package.blood' | xargs grep -lE 'Dep \{ name: "(mac|app)"' | grep -vxE '(app|app_test)/package.blood')
[ -z "$live" ] || gap "only app and app_test may depend on the real macOS layer, not $live"
for f in README.md docs/ARCHITECTURE.md docs/BEHAVIOR.md docs/DESIGN.md docs/INSTALL.md \
  docs/USER_GUIDE.md docs/EFFECTIVE_USE.md docs/UNINSTALL.md docs/CONFORMANCE.md \
  tools/build-app.sh tools/install.sh tools/uninstall.sh tools/e2e.sh; do
  [ -s "$f" ] || gap "$f is missing"
done
for who in 'Mika Turunen' 'Nikita Bobko'; do
  grep -q "^Copyright .*$who" LICENSE 2>/dev/null || gap "LICENSE lacks the copyright line of $who"
done
[ ! -d legal ] || gap "legal/ is back; the only license file is LICENSE"
tools/check-docs.py --self-test >/dev/null 2>&1 || gap "the self-test of tools/check-docs.py fails"
tools/check-docs.py >/dev/null 2>&1 || gap "tools/check-docs.py finds mistakes in the documents"
blood check >/dev/null 2>&1 || gap "blood check fails"
lint=$(blood lint 2>&1 | grep -c ' lint\[')
[ "$lint" = 0 ] || gap "$lint lint findings"
blood test 2>&1 | tail -1 | grep -q '^ok ' || gap "blood test fails"
# `mac` has threads and raw memory, so its tests also run with the sanitizers, and not from the cache.
for option in --asan --tsan; do
  BLOOD_NO_VERDICT_CACHE=1 blood test mac "$option" 2>&1 | tail -1 | grep -q '^ok ' || gap "blood test mac $option fails"
done
for option in '' --asan --tsan; do
  app_test/run.sh $option >/dev/null 2>&1 || gap "app_test/run.sh $option fails or is missing"
done
cli/test/run.sh >/dev/null 2>&1 || gap "cli/test/run.sh fails or is missing"
[ ! -x tools/build-app.sh ] || tools/build-app.sh >/dev/null 2>&1 || gap "the app doesn't build"
if out=$(tools/test-install.sh 2>&1); then
  case $out in *"stub core"*) gap "tools/test-install.sh still uses a stub core" ;; esac
else
  gap "tools/test-install.sh fails or is missing"
fi
[ ! -x tools/e2e.sh ] || tools/e2e.sh >/dev/null 2>&1 || gap "the end-to-end test fails"
[ ! -s docs/CONFORMANCE.md ] || ! grep -q '| open |' docs/CONFORMANCE.md || gap "open conformance findings"
[ "$gaps" = 0 ] && echo "DONE" && exit 0
echo "$gaps gaps"
exit 1

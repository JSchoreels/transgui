#!/bin/sh
# Build the isolated tests only. No TransGUI app bundle or profile is needed.
set -eu
case "${1:---headless}" in
  --headless|--visible-menu) mode=${1:---headless} ;;
  *) echo "Usage: $0 [--headless|--visible-menu]" >&2; exit 64 ;;
esac
[ "$#" -le 1 ] || exit 64
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/transgui-menu.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/home"
clang -mmacosx-version-min=11.0 -O2 -Wall -Wextra -Werror -fno-objc-arc \
  -fobjc-weak -fno-modules -c tests/macos/lab.m -o "$work/lab.o"
for test in checkmenu menulab; do
  "${FPC:-fpc}" -Fu. -FU"$work" -FE"$work" -Fo"$work" -Cr -Co -Ci "tests/macos/$test.pas"
done
export HOME="$work/home" CFFIXED_USER_HOME="$work/home" TMPDIR="$work"
"$work/checkmenu"
"$work/menulab" "$mode"

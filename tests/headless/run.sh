#!/bin/sh
# Compile all fixtures outside the source tree. No TransGUI executable is run.
set -eu
: "${LAZARUS_DIR:?Set LAZARUS_DIR to the Lazarus source directory}"
laz=$(cd "$LAZARUS_DIR" && pwd)
compiler=${FPC:-fpc}
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/transgui-checks.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/home" "$work/unit" "$work/view" "$work/rpc"
export HOME="$work/home" CFFIXED_USER_HOME="$work/home" TMPDIR="$work"

build_fixture() {
  out=$1
  shift
  if ! "$compiler" -Sc -Sa -Fu. -Fu"$laz/components/lazutils" \
      -Fu"$laz/packager/registration" -FU"$out" -FE"$out" "$@" >"$out/build.log" 2>&1
  then
    tail -n 40 "$out/build.log" >&2
    exit 1
  fi
}

build_fixture "$work/unit" -O- -gh -gl -Cr -Ci -Co -Futests tests/responsiveness_test.lpr
HEAPTRC=haltonnotreleased "$work/unit/responsiveness_test" -a --format=plain
build_fixture "$work/unit" -Cr -Ci -Co tests/rpcresponse_test.lpr
"$work/unit/rpcresponse_test"
build_fixture "$work/view" -O3 tests/headless/viewcheck.lpr
"$work/view/viewcheck"

# The receiver named Main replaces just the UI and configuration in this build.
cd tests/headless
build_fixture "$work/rpc" -O2 -MObjFPC -Sh -dLCL -dNOGUI -dLCLnogui \
  -Fu../.. -Fu../../synapse/source/lib -Fi../../synapse/source/lib \
  -Fu"$laz/lcl/interfaces/nogui" -Fu"$laz/lcl/forms" -Fu"$laz/lcl/nonwin32" \
  -Fu"$laz/lcl" -Fu"$laz/lcl/widgetset" -Fi"$laz/lcl/include" \
  -Fu"$laz/components/freetype" -Fu"$laz/components/lazcontrols" \
  -Fu"$laz/components/synedit" -Fu"$laz/components/buildintf" rpccheck.lpr
python3 check_rpc.py "$work/rpc/rpccheck"

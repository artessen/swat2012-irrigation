#!/usr/bin/env bash
# Build the SWAT2012 rev 664 CO2 + irrigation executable with gfortran.
# Usage: ./build.sh [release|debug]   (output: build/swat_co2irr[_debug])
set -euo pipefail
mode="${1:-release}"
here="$(cd "$(dirname "$0")" && pwd)"
out="$here/build/$mode"
mkdir -p "$out"
cp "$here"/src/*.f "$here"/src/*.f90 "$out"/
cd "$out"
common="-fmessage-length=0 -ffixed-line-length-132"
if [[ "$mode" == "debug" ]]; then
  flags="-g -O0 -fbacktrace -fcheck=bounds -ffpe-trap=zero,overflow $common"
  exe="$here/build/swat_co2irr_debug"
else
  flags="-O2 $common"
  exe="$here/build/swat_co2irr"
fi
gfortran $flags -c modparm.f
gfortran $flags -o "$exe" ./*.f ./*.f90
echo "built $exe"

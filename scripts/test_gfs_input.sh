#!/usr/bin/env bash
# Smoke-test the NOMADS regional GFS filter using the cycle's initial and final fields.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
source "$REPO/scripts/gfs.sh"

cycle=${1:-}
gfs_cycle_valid "$cycle" || { echo "Usage: $0 YYYYMMDDHH (cycle hour 00/06/12/18)" >&2; exit 2; }
outdir=${2:-"$REPO/test-data/$cycle"}
mkdir -p "$outdir"

download_gfs_file "$cycle" 0 "$outdir"
sleep "$GFS_REQUEST_PAUSE"
download_gfs_file "$cycle" 384 "$outdir"

for f in "$outdir"/*.grib2; do
  [[ -s $f ]] || { echo "Missing/empty GRIB: $f" >&2; exit 1; }
  [[ $(head -c 4 "$f") == GRIB ]] || { echo "Invalid GRIB magic: $f" >&2; exit 1; }
  file "$f"
  du -h "$f"
done

echo "NOMADS regional GFS smoke test passed for $cycle (f000 and f384)."

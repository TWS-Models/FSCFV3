#!/usr/bin/env bash
# End-to-end smoke test: download three 12-hourly regional GFS files and decode them
# with WPS ungrib inside the FSCWRF image.
set -euo pipefail

REPO=${REPO:-/work}
source "$REPO/scripts/lib.sh"
source "$REPO/scripts/gfs.sh"
source "$REPO/config/domain.env"

cycle=${1:-}
gfs_cycle_valid "$cycle" || {
  echo "Usage: $0 YYYYMMDDHH (cycle hour 00/06/12/18)" >&2
  exit 2
}

ymd=${cycle:0:8}
hh=${cycle:8:2}
start_date=$(date -u -d "$ymd $hh:00:00" +%Y-%m-%d_%H:%M:%S)
end_date=$(date -u -d "$ymd $hh:00:00 + 24 hours" +%Y-%m-%d_%H:%M:%S)
data_dir="$REPO/test-data/$cycle"
mkdir -p "$data_dir"

for fhr in 0 12 24; do
  download_gfs_file "$cycle" "$fhr" "$data_dir"
  sleep "$GFS_REQUEST_PAUSE"
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
mkdir -p geogrid metgrid
cp /opt/WPS/geogrid/GEOGRID.TBL.ARW geogrid/GEOGRID.TBL
cp /opt/WPS/metgrid/METGRID.TBL.ARW metgrid/METGRID.TBL
cp /opt/WPS/ungrib/Variable_Tables/Vtable.GFS Vtable
ln -s "$data_dir/$(gfs_filename "$cycle" 0).grib2" GRIBFILE.AAA
ln -s "$data_dir/$(gfs_filename "$cycle" 12).grib2" GRIBFILE.AAB
ln -s "$data_dir/$(gfs_filename "$cycle" 24).grib2" GRIBFILE.AAC

START_DATE=$start_date
END_DATE=$end_date
render "$REPO/config/namelist.wps.template" namelist.wps

/opt/WPS/ungrib.exe > ungrib.log 2>&1 || {
  tail -n 100 ungrib.log
  die "WPS ungrib failed"
}
grep -q 'Successful completion of ungrib' ungrib.log || {
  tail -n 100 ungrib.log
  die "WPS ungrib did not report successful completion"
}

count=$(find . -maxdepth 1 -type f -name 'GFS:*' | wc -l)
[[ "$count" -ge 3 ]] || {
  ls -lah
  die "Expected at least three decoded GFS intermediate files, found $count"
}
echo "WPS ungrib smoke test passed for $cycle: decoded $count intermediate files."

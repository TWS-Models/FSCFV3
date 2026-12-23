#!/usr/bin/env bash
# Run one FSCWRF forecast cycle inside the prebuilt WRF/WPS container.
set -euo pipefail

REPO=${REPO:-/work}
CYCLE=${CYCLE:?CYCLE must be YYYYMMDDHH}
FORECAST_HOURS=${FORECAST_HOURS:-168}
WRF_NTASKS=${WRF_NTASKS:-4}

source "$REPO/scripts/lib.sh"
source "$REPO/scripts/gfs.sh"
source "$REPO/config/domain.env"

gfs_cycle_valid "$CYCLE" || die "Invalid GFS cycle: $CYCLE"
[[ "$FORECAST_HOURS" =~ ^(6|24|48|72|168)$ ]] || die "Unsupported forecast length: $FORECAST_HOURS"
[[ -s "$REPO/static/geo_em.d01.nc" ]] || die "Missing static/geo_em.d01.nc; run make-geo first"

ymd=${CYCLE:0:8}
hh=${CYCLE:8:2}
start_epoch=$(date -u -d "$ymd $hh:00:00" +%s)
# Add forecast duration arithmetically. Passing "+ N hours" in the same
# date string can be parsed as a timezone offset and shift WPS dates.
end_epoch=$((start_epoch + FORECAST_HOURS * 3600))
START_DATE=$(date -u -d "@$start_epoch" +%Y-%m-%d_%H:%M:%S)
END_DATE=$(date -u -d "@$end_epoch" +%Y-%m-%d_%H:%M:%S)
START_YEAR=$(date -u -d "@$start_epoch" +%Y)
START_MONTH=$(date -u -d "@$start_epoch" +%m)
START_DAY=$(date -u -d "@$start_epoch" +%d)
START_HOUR=$(date -u -d "@$start_epoch" +%H)
END_YEAR=$(date -u -d "@$end_epoch" +%Y)
END_MONTH=$(date -u -d "@$end_epoch" +%m)
END_DAY=$(date -u -d "@$end_epoch" +%d)
END_HOUR=$(date -u -d "@$end_epoch" +%H)

data_dir="$REPO/gfs-data/$CYCLE"
mkdir -p "$data_dir" "$REPO/output/$CYCLE"

echo "Checking parallel GFS worker downloads for $CYCLE through f$(printf '%03d' "$FORECAST_HOURS")"
for fhr in $(seq 0 3 "$FORECAST_HOURS"); do
  filename="$(gfs_filename "$CYCLE" "$fhr").grib2"
  file="$data_dir/$filename"
  if [[ ! -s "$file" ]]; then
    echo "Worker artifact missing $filename; downloading as a recovery fallback."
    download_gfs_file "$CYCLE" "$fhr" "$data_dir"
    if (( fhr < FORECAST_HOURS )); then sleep "$GFS_REQUEST_PAUSE"; fi
  fi
  [[ -s "$file" ]] || die "Missing GFS input after worker collection: $file"
  [[ "$(head -c 4 "$file")" == "GRIB" ]] || die "Invalid GRIB2 input: $file"
done
echo "All $((FORECAST_HOURS / 3 + 1)) GFS forecast files are present and valid."

# Keep the active run in stable paths so the host-side publisher can read
# WRF output and logs while the model is running.
run_root="$REPO/run"
rm -rf "$run_root"
wps_work="$run_root/wps"
wrf_work="$run_root/wrf"
mkdir -p "$wps_work" "$wrf_work"

# WPS: decode GRIB2 and interpolate onto the pre-generated FSCWRF domain.
cd "$wps_work"
mkdir -p geogrid metgrid
cp /opt/WPS/geogrid/GEOGRID.TBL.ARW geogrid/GEOGRID.TBL
cp /opt/WPS/metgrid/METGRID.TBL.ARW metgrid/METGRID.TBL
cp /opt/WPS/ungrib/Variable_Tables/Vtable.GFS Vtable
ln -s "$REPO/static/geo_em.d01.nc" geo_em.d01.nc

python3 - "$data_dir" "$CYCLE" "$FORECAST_HOURS" <<'PY'
import os
import sys
from pathlib import Path

folder, cycle, hours = sys.argv[1], sys.argv[2], int(sys.argv[3])
hour = cycle[8:10]
for index, fhr in enumerate(range(0, hours + 1, 3)):
    filename = f"gfs.t{hour}z.pgrb2.0p25.f{fhr:03d}.grib2"
    source = Path(folder) / filename
    if not source.is_file() or source.stat().st_size == 0:
        raise SystemExit(f"Missing GFS input: {source}")
    value = index
    suffix = ""
    for _ in range(3):
        suffix = chr(65 + value % 26) + suffix
        value //= 26
    os.symlink(source, f"GRIBFILE.{suffix}")
PY

BC_INTERVAL_S=10800
render "$REPO/config/namelist.wps.template" namelist.wps
/opt/WPS/ungrib.exe > ungrib.log 2>&1 || { tail -n 120 ungrib.log; die "ungrib failed"; }
grep -q "Successful completion of ungrib" ungrib.log || { tail -n 120 ungrib.log; die "ungrib did not complete"; }
/opt/WPS/metgrid.exe > metgrid.log 2>&1 || { tail -n 120 metgrid.log; die "metgrid failed"; }
grep -q "Successful completion of metgrid" metgrid.log || { tail -n 120 metgrid.log; die "metgrid did not complete"; }

first_met=$(find "$wps_work" -maxdepth 1 -type f -name "met_em.d01.*.nc" | sort | head -n1)
[[ -n "$first_met" ]] || die "No met_em files were created"
read -r NUM_METGRID_LEVELS NUM_METGRID_SOIL_LEVELS < <(
  python3 - "$first_met" <<'PY'
import sys
from netCDF4 import Dataset

with Dataset(sys.argv[1]) as dataset:
    print(len(dataset.dimensions["num_metgrid_levels"]),
          len(dataset.dimensions["num_st_layers"]))
PY
)

# WRF: generate initial/boundary files, then integrate the regional forecast.
export START_YEAR START_MONTH START_DAY START_HOUR
export END_YEAR END_MONTH END_DAY END_HOUR
export RUN_HOURS="$FORECAST_HOURS"
export HISTORY_INTERVAL BC_INTERVAL_S
export NUM_METGRID_LEVELS NUM_METGRID_SOIL_LEVELS
export DX E_WE E_SN E_VERT TIME_STEP REF_LAT REF_LON TRUELAT1 TRUELAT2

cd "$wrf_work"
render "$REPO/config/namelist.input.template" namelist.input
cp "$wps_work"/met_em.d01.*.nc .
# WRF runtime static data tables must be present in the run directory.
# The executables do not automatically read these from /opt/WRF/run.
wrf_table_dir=/opt/WRF/run
[[ -d "$wrf_table_dir" ]] || die "WRF runtime table directory is missing: $wrf_table_dir"
table_count=0
for table in "$wrf_table_dir"/*; do
  [[ -f "$table" ]] || continue
  name=$(basename "$table")
  # Keep generated files and the explicitly selected executables local.
  case "$name" in
    namelist.input|real.exe|wrf.exe) continue ;;
  esac
  [[ -e "$name" || -L "$name" ]] && continue
  ln -s "$table" "$name"
  ((table_count += 1))
done
[[ -e LANDUSE.TBL ]] || die "LANDUSE.TBL is missing from $wrf_table_dir"
echo "Linked $table_count WRF runtime data files; LANDUSE.TBL is present."

ln -s /opt/WRF/main/real.exe real.exe
ln -s /opt/WRF/main/wrf.exe wrf.exe
ulimit -s unlimited

rm -f rsl.out.* rsl.error.*
mpirun --allow-run-as-root -np "$WRF_NTASKS" ./real.exe > real.log 2>&1 || {
  tail -n 160 real.log
  tail -n 160 rsl.out.0000 2>/dev/null || true
  die "real.exe failed"
}
grep -h -q "SUCCESS COMPLETE REAL_EM INIT" real.log rsl.out.* 2>/dev/null || {
  tail -n 160 real.log
  tail -n 160 rsl.out.0000 2>/dev/null || true
  die "real.exe did not report successful completion"
}

rm -f rsl.out.* rsl.error.*
mpirun --allow-run-as-root -np "$WRF_NTASKS" ./wrf.exe > wrf.log 2>&1 || {
  tail -n 200 wrf.log
  tail -n 200 rsl.out.0000 2>/dev/null || true
  die "wrf.exe failed"
}
grep -h -q "SUCCESS COMPLETE WRF" wrf.log rsl.out.* 2>/dev/null || {
  tail -n 200 wrf.log
  tail -n 200 rsl.out.0000 2>/dev/null || true
  die "wrf.exe did not report successful completion"
}

output="$REPO/output/$CYCLE"
cp wrfout_d01_* "$output/"
cp real.log wrf.log rsl.out.* rsl.error.* "$output/" 2>/dev/null || true
cp "$wps_work/ungrib.log" "$wps_work/metgrid.log" "$output/"

# Build the completed forecast website: forecast-hour plots and interactive
# Web-Mercator layers (including simulated composite radar reflectivity).
site="$output/site"
mkdir -p "$site"
shopt -s nullglob
wrfout_files=("$wrf_work"/wrfout_d01_*)
(( ${#wrfout_files[@]} > 0 )) || die "WRF completed without producing wrfout files"
python3 "$REPO/scripts/plot.py" fcst --wrfout "${wrfout_files[@]}" --outdir "$site" --cycle "$CYCLE"
python3 "$REPO/scripts/tiles.py" "$site/map" "${wrfout_files[@]}"
cp "$REPO/web/live.html" "$site/live.html"
echo "FSCWRF forecast and website generated: cycle=$CYCLE hours=$FORECAST_HOURS"

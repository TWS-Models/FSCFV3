#!/usr/bin/env bash
# GFS 0.25-degree forecast input helpers for FSCWRF.
# Use a 12-hourly stream throughout the 384-hour forecast. Operational GFS
# 0.25-degree output is 3-hourly through f240 and 12-hourly thereafter.
# This avoids requesting nonexistent 6-hour records in the extended range.
set -euo pipefail

gfs_url() {
  local cycle=$1 fhr=$2 ymd=${cycle:0:8} hh=${cycle:8:2} ff
  printf -v ff '%03d' "$fhr"
  printf 'https://noaa-gfs-bdp-pds.s3.amazonaws.com/gfs.%s/%s/atmos/gfs.t%sz.pgrb2.0p25.f%s\n' "$ymd" "$hh" "$hh" "$ff"
}

gfs_forecast_hours() {
  # GFS 0.25 degree: 3-hourly through f240, 12-hourly from f240 to f384.
  # A 12-hourly subset is used consistently for WPS/WRF boundary forcing.
  seq 0 12 384
}

gfs_cycle_valid() {
  [[ ${1:-} =~ ^[0-9]{10}$ ]] && [[ ${1:8:2} =~ ^(00|06|12|18)$ ]]
}

gfs_cycle_available() {
  local cycle=$1
  gfs_cycle_valid "$cycle" || return 1
  curl -fsSI --max-time 25 --retry 1 "$(gfs_url "$cycle" 384)" >/dev/null 2>&1
}

download_gfs_cycle() {
  local cycle=$1 outdir=$2 fhr url target
  gfs_cycle_valid "$cycle" || { echo "Invalid GFS cycle: $cycle" >&2; return 2; }
  mkdir -p "$outdir"
  while read -r fhr; do
    url=$(gfs_url "$cycle" "$fhr")
    printf -v target '%s/gfs.f%03d.grib2' "$outdir" "$fhr"
    if [[ -s $target ]]; then
      echo "Already downloaded: $target"
      continue
    fi
    echo "Downloading GFS $cycle f$fhr"
    curl -fL --retry 4 --retry-delay 8 --retry-connrefused "$url" -o "$target"
  done < <(gfs_forecast_hours)
}

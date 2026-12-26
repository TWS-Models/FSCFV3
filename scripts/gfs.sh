#!/usr/bin/env bash
# Regional GFS 0.25-degree input helpers for FSCWRF.
# NOAA NOMADS performs the geographic GRIB2 subset server-side so the workflow
# never downloads full global files. Each download worker pauses 10 seconds
# between requests, in accordance with NOMADS guidance.
set -euo pipefail

NOMADS_GFS_FILTER=${NOMADS_GFS_FILTER:-https://nomads.ncep.noaa.gov/cgi-bin/filter_gfs_0p25.pl}
GFS_LEFTLON=${GFS_LEFTLON:--132}
GFS_RIGHTLON=${GFS_RIGHTLON:--111}
GFS_TOPLAT=${GFS_TOPLAT:-39}
GFS_BOTTOMLAT=${GFS_BOTTOMLAT:-27}
GFS_REQUEST_PAUSE=${GFS_REQUEST_PAUSE:-10}
GFS_PARALLEL=${GFS_PARALLEL:-4}

gfs_filename() {
  local cycle="$1" fhr="$2" hh ff
  # Bash expands every right-hand side in a local declaration before the
  # assignments take effect. Derive hh only after cycle has been assigned.
  hh=${cycle:8:2}
  printf -v ff '%03d' "$fhr"
  printf 'gfs.t%sz.pgrb2.0p25.f%s' "$hh" "$ff"
}

gfs_forecast_hours() {
  # 3-hourly boundaries out to 7 days.
  seq 0 3 168
}

gfs_cycle_valid() {
  [[ ${1:-} =~ ^[0-9]{10}$ ]] && [[ ${1:8:2} =~ ^(00|06|12|18)$ ]]
}

gfs_cycle_available() {
  local cycle=$1 hours=${2:-168} ymd hh fhr url
  gfs_cycle_valid "$cycle" || return 1
  [[ "$hours" =~ ^(6|12|24|48|72|168)$ ]] || return 1
  ymd=${cycle:0:8}; hh=${cycle:8:2}

  # Require both the analysis and the final boundary file needed by this run.
  # Checking f168 unconditionally wrongly rejects cycles that have enough data
  # for shorter forecasts, while checking only the nominal cycle accepts runs
  # whose products have not finished publishing.
  for fhr in 0 "$hours"; do
    url="https://noaa-gfs-bdp-pds.s3.amazonaws.com/gfs.${ymd}/${hh}/atmos/$(gfs_filename "$cycle" "$fhr")"
    curl -fsSI --max-time 20 --retry 1 "$url" >/dev/null 2>&1 || return 1
  done
  return 0
}

gfs_latest_available_cycle() {
  local candidate=$1 hours=$2 attempt candidate_epoch
  gfs_cycle_valid "$candidate" || return 1
  # Look back up to four days so delayed or temporarily missing cycles do not
  # prevent a forecast when a recent completed cycle is available.
  for attempt in $(seq 0 16); do
    if gfs_cycle_available "$candidate" "$hours"; then
      echo "$candidate"
      return 0
    fi
    candidate_epoch=$(date -u -d "${candidate:0:8} ${candidate:8:2}:00:00" +%s)
    candidate=$(date -u -d "@$((candidate_epoch - 6 * 3600))" +%Y%m%d%H)
  done
  echo "No completed GFS cycle with f000 and f$(printf '%03d' "$hours") found in the last 4 days." >&2
  return 1
}

download_gfs_file() {
  local cycle=$1 fhr=$2 outdir=$3 ymd hh filename target tmp
  ymd=${cycle:0:8}; hh=${cycle:8:2}
  filename=$(gfs_filename "$cycle" "$fhr")
  target="$outdir/$filename.grib2"
  [[ -s $target ]] && { echo "Already downloaded: $target"; return 0; }
  tmp="$target.part"
  rm -f "$tmp"
  echo "NOMADS regional subset: $filename ($GFS_LEFTLON..$GFS_RIGHTLON W, $GFS_BOTTOMLAT..$GFS_TOPLAT N)"
  curl -fsSL --retry 4 --retry-delay 8 --retry-connrefused --get \
    --data-urlencode "file=$filename" \
    --data-urlencode "all_lev=on" \
    --data-urlencode "all_var=on" \
    --data-urlencode "subregion=" \
    --data-urlencode "leftlon=$GFS_LEFTLON" \
    --data-urlencode "rightlon=$GFS_RIGHTLON" \
    --data-urlencode "toplat=$GFS_TOPLAT" \
    --data-urlencode "bottomlat=$GFS_BOTTOMLAT" \
    --data-urlencode "dir=/gfs.$ymd/$hh/atmos" \
    "$NOMADS_GFS_FILTER" -o "$tmp"
  if [[ $(head -c 4 "$tmp" 2>/dev/null || true) != GRIB ]]; then
    rm -f "$tmp"
    echo "NOMADS response was not a GRIB file for $filename" >&2
    return 1
  fi
  mv "$tmp" "$target"
}

# Download f000..fHOURS (3-hourly) with GFS_PARALLEL workers. Returns non-zero
# if any file fails.
download_gfs_range() {
  local cycle=$1 outdir=$2 hours=$3
  export -f gfs_filename download_gfs_file
  export NOMADS_GFS_FILTER GFS_LEFTLON GFS_RIGHTLON GFS_TOPLAT GFS_BOTTOMLAT GFS_REQUEST_PAUSE
  seq 0 3 "$hours" | xargs -P "$GFS_PARALLEL" -I{} bash -c \
    'set -euo pipefail; download_gfs_file "$1" "$2" "$3"; sleep "$GFS_REQUEST_PAUSE"' \
    _ "$cycle" {} "$outdir"
}

download_gfs_cycle() {
  local cycle=$1 outdir=$2 fhr
  gfs_cycle_valid "$cycle" || { echo "Invalid GFS cycle: $cycle" >&2; return 2; }
  mkdir -p "$outdir"
  while read -r fhr; do
    download_gfs_file "$cycle" "$fhr" "$outdir"
    sleep "$GFS_REQUEST_PAUSE"
  done < <(gfs_forecast_hours)
}

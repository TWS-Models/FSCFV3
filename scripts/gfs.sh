#!/usr/bin/env bash
# Regional GFS 0.25-degree input helpers for FSCWRF.
# NOAA NOMADS performs the geographic GRIB2 subset server-side so the workflow
# never downloads full global files. Requests are spaced by 10 seconds in
# accordance with NOMADS guidance.
set -euo pipefail

NOMADS_GFS_FILTER=${NOMADS_GFS_FILTER:-https://nomads.ncep.noaa.gov/cgi-bin/filter_gfs_0p25.pl}
GFS_LEFTLON=${GFS_LEFTLON:--125}
GFS_RIGHTLON=${GFS_RIGHTLON:--94}
GFS_TOPLAT=${GFS_TOPLAT:-49}
GFS_BOTTOMLAT=${GFS_BOTTOMLAT:-20}
GFS_REQUEST_PAUSE=${GFS_REQUEST_PAUSE:-10}

gfs_filename() {
  local cycle=$1 fhr=$2 hh=${cycle:8:2} ff
  printf -v ff '%03d' "$fhr"
  printf 'gfs.t%sz.pgrb2.0p25.f%s' "$hh" "$ff"
}

gfs_forecast_hours() {
  # GFS 0.25-degree output is 3-hourly through f240, then 12-hourly.
  # A 12-hour subset gives WPS/WRF one constant boundary interval.
  seq 0 12 384
}

gfs_cycle_valid() {
  [[ ${1:-} =~ ^[0-9]{10}$ ]] && [[ ${1:8:2} =~ ^(00|06|12|18)$ ]]
}

gfs_cycle_available() {
  local cycle=$1 ymd hh url
  gfs_cycle_valid "$cycle" || return 1
  ymd=${cycle:0:8}; hh=${cycle:8:2}
  url="https://noaa-gfs-bdp-pds.s3.amazonaws.com/gfs.${ymd}/${hh}/atmos/$(gfs_filename "$cycle" 384)"
  curl -fsSI --max-time 25 --retry 1 "$url" >/dev/null 2>&1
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
  curl -fL --retry 4 --retry-delay 8 --retry-connrefused --get \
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

download_gfs_cycle() {
  local cycle=$1 outdir=$2 fhr
  gfs_cycle_valid "$cycle" || { echo "Invalid GFS cycle: $cycle" >&2; return 2; }
  mkdir -p "$outdir"
  while read -r fhr; do
    download_gfs_file "$cycle" "$fhr" "$outdir"
    sleep "$GFS_REQUEST_PAUSE"
  done < <(gfs_forecast_hours)
}

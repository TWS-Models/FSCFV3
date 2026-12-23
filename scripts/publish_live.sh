#!/usr/bin/env bash
# Publish live FSCWRF frames to the repository's live branch while WRF runs.
set -uo pipefail

: "${CYCLE:?CYCLE must be YYYYMMDDHH}"
: "${GH_TOKEN:?GH_TOKEN is required}"
: "${IMAGE:?IMAGE is required}"
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
FORECAST_HOURS=${FORECAST_HOURS:-168}
source "$PWD/config/domain.env"
FRAME_HOURS=$((HISTORY_INTERVAL / 60))
ROOT=$PWD
LOG="$ROOT/run/wrf/rsl.error.0000"
mkdir -p "$ROOT/live_out"
done_frames=0

while true; do
  finished=0
  [[ -f /tmp/fscwrf_exit ]] && finished=1
  stage="Preparing GFS/WPS input"
  pct=0
  if [[ -f "$LOG" ]]; then
    stage="Initializing WRF"
    mapfile -t files < <(find "$ROOT/run/wrf" -maxdepth 1 -type f -name 'wrfout_d01_*' -size +0c | sort)
    now=$(grep 'Timing for main' "$LOG" | tail -n1 | grep -o '[0-9]\{10\}_[0-9:]\{8\}' | head -n1)
    if [[ -n "$now" ]]; then
      stage="Running WRF"
      start_epoch=$(date -u -d "${CYCLE:0:8} ${CYCLE:8:2}:00:00" +%s)
      now_epoch=$(date -u -d "${now/_/ }" +%s)
      pct=$(( (now_epoch - start_epoch) * 100 / (FORECAST_HOURS * 3600) ))
      (( pct < 0 )) && pct=0
      (( pct > 99 )) && pct=99
    fi
    if (( ${#files[@]} > done_frames )); then
      # `find` returns host-side absolute paths. Translate each basename to
      # the corresponding path inside the Docker-mounted /work directory;
      # prefix substitution on an absolute path would concatenate two roots.
      container_files=()
      for file in "${files[@]}"; do
        container_files+=("/work/run/wrf/$(basename "$file")")
      done
      if docker run --rm --cpu-shares 128 --user "$(id -u):$(id -g)" -e MPLCONFIGDIR=/tmp -v "$ROOT":/work "$IMAGE" \
        python3 /work/scripts/plot.py fcst --cycle "$CYCLE" --outdir /work/live_out --wrfout "${container_files[@]}"; then
        if docker run --rm --cpu-shares 128 --user "$(id -u):$(id -g)" -e MPLCONFIGDIR=/tmp -v "$ROOT":/work "$IMAGE" \
          python3 /work/scripts/tiles.py /work/live_out/map "${container_files[@]}"; then
          done_frames=${#files[@]}
        else
          echo "FSCWRF live map generation failed; will retry"
        fi
      fi
    fi
  fi
  if (( finished )); then
    if [[ $(cat /tmp/fscwrf_exit) == 0 ]]; then stage="Complete"; pct=100; else stage="Run failed"; fi
  fi

  rm -rf /tmp/fscwrf-pub
  mkdir -p /tmp/fscwrf-pub/map
  cp "$ROOT"/live_out/*.png /tmp/fscwrf-pub/ 2>/dev/null || true
  cp "$ROOT"/live_out/map/*.png "$ROOT"/live_out/map/layers.json /tmp/fscwrf-pub/map/ 2>/dev/null || true
  printf '{"stage":"%s","percent":%d,"frames":%d,"frame_hours":%d,"updated":%d,"run":"%s"}\n' \
    "$stage" "$pct" "$done_frames" "$FRAME_HOURS" "$(date +%s)" "${GITHUB_RUN_NUMBER:-0}" > /tmp/fscwrf-pub/status.json
  touch /tmp/fscwrf-pub/.nojekyll
  git -C /tmp/fscwrf-pub init -q -b live
  git -C /tmp/fscwrf-pub add -A
  git -C /tmp/fscwrf-pub -c user.name=fscwrf-bot -c user.email=fscwrf-bot@users.noreply.github.com commit -qm "FSCWRF live update"
  git -C /tmp/fscwrf-pub push -qf "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" live || echo "FSCWRF live branch push failed"

  (( finished )) && break
  sleep 120
done

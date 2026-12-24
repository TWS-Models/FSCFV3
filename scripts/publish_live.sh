#!/usr/bin/env bash
# Publish SCM1500M progress and completed reflectivity products to the live branch.
set -uo pipefail
ROOT="$(pwd)"
RUN="$ROOT/run"
OUT="$ROOT/out"
PUB=/tmp/scm1500m-live-pub
EXIT_FILE=/tmp/scm1500m_exit
LAST_SIGNATURE=""
LAST_PUSH=0
plotted=0
rm -rf "$ROOT/live_out"

mkdir -p "$OUT" "$ROOT/live_out"
while true; do
  finished=0
  [[ -f "$EXIT_FILE" ]] && finished=1
  stage="Preparing input data"
  pct=0
  cycle=""
  lat="${LAT:-}"
  lon="${LON:-}"
  frames=0

  if [[ -f "$RUN/cm1/cm1.log" ]]; then
    stage="Running CM1"
    n=$(find "$RUN/cm1" -maxdepth 1 -name 'cm1out_[0-9]*.nc' | wc -l)
    pct=$(( n * 100 / 61 )); (( pct > 99 )) && pct=99
  fi

  # Plot finished output files while CM1 runs. The newest file may still be
  # being written, so leave it for the next pass. Frames go in live_out because
  # out/ belongs to the container's root user.
  if (( finished == 0 )) && [[ -f "$RUN/cm1/sounding.json" ]]; then
    mapfile -t files < <(find "$RUN/cm1" -maxdepth 1 -name 'cm1out_[0-9]*.nc' | sort)
    ready=$(( ${#files[@]} - 1 ))
    if (( ready > plotted )); then
      inside=()
      for f in "${files[@]:0:ready}"; do inside+=("/work/run/cm1/${f##*/}"); done
      read -r cyc um vm < <(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["cycle"],d["umove"],d["vmove"])' "$RUN/cm1/sounding.json")
      image="ghcr.io/${GITHUB_REPOSITORY_OWNER,,}/scm1500m:latest"
      if docker run --rm --cpu-shares 128 --user "$(id -u):$(id -g)" -e MPLCONFIGDIR=/tmp \
          -v "$ROOT":/work "$image" python3 /work/scripts/plot_reflectivity.py "${inside[@]}" \
          --out /work/live_out/reflectivity --cycle "$cyc" --lat "$lat" --lon "$lon" --umove "$um" --vmove "$vm"; then
        plotted=$ready
      else
        echo "Live plotting failed; will retry"
      fi
    fi
  fi

  frame_dir="$ROOT/live_out/reflectivity"
  if (( finished )) && [[ -f "$OUT/reflectivity/frames.json" ]]; then frame_dir="$OUT/reflectivity"; fi

  if [[ -d "$frame_dir" ]]; then
    frames=$(find "$frame_dir" -maxdepth 1 -type f -name 'refl_*.png' 2>/dev/null | wc -l | tr -d ' ')
  fi
  if (( finished )); then
    if [[ "$(cat "$EXIT_FILE" 2>/dev/null)" == "0" ]]; then
      stage="Complete"; pct=100
    else
      stage="Run failed"
    fi
  fi

  signature="$stage|$pct|$frames|$(find "$frame_dir" -maxdepth 1 -type f -printf '%f %s %T@\n' 2>/dev/null | sort | tail -n 1)"
  now=$(date +%s)
  if [[ "$signature" != "$LAST_SIGNATURE" || $((now-LAST_PUSH)) -ge 120 || $finished -eq 1 ]]; then
    rm -rf "$PUB"
    mkdir -p "$PUB/reflectivity" "$PUB/logs"
    if [[ -d "$frame_dir" ]]; then cp -a "$frame_dir/." "$PUB/reflectivity/" 2>/dev/null || true; fi
    [[ -f "$OUT/run_metadata.json" ]] && cp "$OUT/run_metadata.json" "$PUB/"
    for f in "$RUN/cm1/cm1.log"; do
      [[ -f "$f" ]] && cp "$f" "$PUB/logs/"
    done
    cat > "$PUB/status.json" <<EOF
{"project":"SCM1500M","stage":"$stage","percent":$pct,"reflectivity_frames":$frames,"updated_utc":"$(date -u +%Y-%m-%dT%H:%M:%SZ)","run_number":"${GITHUB_RUN_NUMBER:-}","center":{"latitude":"$lat","longitude":"$lon"}}
EOF
    cat > "$PUB/index.html" <<'HTML'
<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>SCM1500M Live</title>
<style>body{font:15px system-ui;background:#101827;color:#e8eef7;max-width:1000px;margin:auto;padding:18px}a{color:#7cc4ff}.status{padding:12px;background:#1c2a3d;border-radius:8px}iframe{width:100%;height:850px;border:0;background:#101827}</style>
<h1>SCM1500M Live</h1><div class="status"><p id="stage">Loading status…</p><progress id="progress" max="100" value="0" style="width:100%"></progress><p id="detail"></p></div>
<p><a href="status.json">status.json</a> · <a href="run_metadata.json">run metadata</a> · <a href="logs/cm1.log">CM1 log</a></p>
<div id="viewer"></div><script>
async function refresh(){try{const s=await(await fetch('status.json?'+Date.now())).json();document.getElementById('stage').textContent=s.stage;document.getElementById('progress').value=s.percent;document.getElementById('detail').textContent=s.percent+'% · '+s.reflectivity_frames+' reflectivity frames · '+s.updated_utc;if(s.reflectivity_frames&&s.reflectivity_frames!==window.shown){window.shown=s.reflectivity_frames;document.getElementById('viewer').innerHTML='<iframe src="reflectivity/index.html?'+Date.now()+'"></iframe>'}}catch(e){document.getElementById('stage').textContent='Waiting for first status update'}}refresh();setInterval(refresh,30000);
</script></html>
HTML
    git -C "$PUB" init -q -b live
    git -C "$PUB" add -A
    git -C "$PUB" -c user.name=scm1500m-bot -c user.email=scm1500m-bot@users.noreply.github.com commit -qm "SCM1500M live update"
    if git -C "$PUB" push -qf "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" live; then
      LAST_SIGNATURE="$signature"; LAST_PUSH="$now"
      echo "Published SCM1500M live update: $stage ($pct%), $frames frames"
    else
      echo "SCM1500M live branch push failed"
    fi
  fi
  (( finished )) && break
  sleep "${POLL_S:-60}"
done

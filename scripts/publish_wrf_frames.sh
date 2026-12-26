#!/usr/bin/env bash
# While WRF runs, upload a composite reflectivity PNG for each finished output
# time to a prerelease for this run. Stops after forecast.done appears.
set -uo pipefail

tag="frames-\${GITHUB_RUN_ID}-\${GITHUB_RUN_ATTEMPT}"
mkdir -p frames
declare -A sent
created=0
failed=0

plot() { # $1 = wrfout file, $2 = png
  PYTHONPATH=scripts python3 - "$1" "$2" <<'PY'
import sys
import numpy as np
import plot
import matplotlib.pyplot as plt

d = plot.load([sys.argv[1]])
fig, ax = plt.subplots(figsize=(11, 6.5), dpi=110)
cmap = plot.ListedColormap(plot.REFL_COLORS)
mesh = ax.pcolormesh(d["lon"], d["lat"], np.ma.masked_less(d["refl"][0], 5), cmap=cmap,
                     norm=plot.BoundaryNorm(plot.REFL_LEVELS, cmap.N, clip=True), shading="auto")
plot.decorate(ax, d["lon"], d["lat"], d["hgt"], d["land"])
fig.colorbar(mesh, ax=ax, shrink=0.8, label="dBZ")
ax.set_title(f"WRF composite reflectivity, valid {d['times'][0]:%Y-%m-%d %H:%M} UTC")
fig.savefig(sys.argv[2], bbox_inches="tight")
PY
}

publish() { # $1 = 1 once the model has stopped
  local files f png i n
  shopt -s nullglob
  files=(run/wrf/wrfout_d01_*)
  n=\${#files[@]}
  # The newest file may still be being written while the model runs.
  if (( ! $1 )); then n=$((n - 1)); fi
  for ((i = 0; i < n; i++)); do
    f=\${files[i]}
    [[ -z \${sent[$f]:-} ]] || continue
    png="frames/refl_\${f##*wrfout_d01_}.png"
    png=\${png//:/-}
    plot "$f" "$png" || { failed=1; continue; }
    if (( ! created )); then
      gh release create "$tag" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" --prerelease \
        --title "Frames: GFS $CYCLE, run $GITHUB_RUN_NUMBER" --notes "WRF reflectivity, uploaded during the run." \
        || { failed=1; return; }
      created=1
    fi
    if gh release upload "$tag" "$png" --repo "$GITHUB_REPOSITORY" --clobber; then
      sent[$f]=1
      echo "Published $png"
    else
      failed=1
    fi
  done
}

while [[ ! -f forecast.done ]]; do
  publish 0
  sleep 30
done
publish 1
exit "$failed"

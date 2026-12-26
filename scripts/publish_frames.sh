#!/usr/bin/env bash
# While FV3 runs, upload each finished hourly frame (NetCDF + composite
# reflectivity PNG) to a prerelease for this run. Stops after forecast.done.
set -uo pipefail

tag="frames-${GITHUB_RUN_ID}-${GITHUB_RUN_ATTEMPT}"
mkdir -p frames
declare -A done_files
created=0
failed=0

publish() { # $1 = 1 once the model has stopped
  local f name
  while IFS= read -r f; do
    name=$(basename "$f")
    [[ -z ${done_files[$name]:-} ]] || continue
    # Skip a file that may still be being written.
    if (( ! $1 )) && (( $(date +%s) - $(sudo stat -c %Y "$f") < 90 )); then continue; fi
    if (( ! created )); then
      gh release create "$tag" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" --prerelease \
        --title "Frames: GFS $CYCLE, run $GITHUB_RUN_NUMBER" --notes "Hourly FV3 output, uploaded during the run." \
        || { failed=1; return; }
      created=1
    fi
    sudo install -m 644 -o "$(id -u)" "$f" "frames/$name"
    assets=("frames/$name")
    if [[ $name == phyf* ]]; then
      png="frames/refl_${name#phyf}"; png="${png%.nc}.png"
      python3 fscfv3/scripts/plot_frame.py "frames/$name" "$png" && assets+=("$png") || failed=1
    fi
    if gh release upload "$tag" "${assets[@]}" --repo "$GITHUB_REPOSITORY" --clobber; then
      done_files[$name]=1
      rm -f "frames/$name"
      echo "Published $name"
    else
      failed=1
    fi
  done < <(sudo find expt_dirs/southwest -type f \( -name 'dynf*.nc' -o -name 'phyf*.nc' \) 2>/dev/null | sort)
}

while [[ ! -f forecast.done ]]; do
  publish 0
  sleep 30
done
publish 1
exit "$failed"

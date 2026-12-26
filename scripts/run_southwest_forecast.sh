#!/usr/bin/env bash
# Run the FSCFV3 Southwest 15-km FV3-LAM forecast inside the NOAA SRW image.
set -euo pipefail
: "${CYCLE:?CYCLE is required}" "${FCST_HOURS:?FCST_HOURS is required}"
cd /work/srw

echo "=== Initialize the NOAA GNU/OpenMPI environment ==="
source etc/lmod-setup.sh linux
SPACK_MODS=/opt/spack-stack/spack-stack-1.9.2/envs/ufs-wm-env/install/modulefiles
module use "$SPACK_MODS"
[ ! -d "$SPACK_MODS/Core" ] || module use "$SPACK_MODS/Core"

missing=()
for m in stack-gcc stack-openmpi cmake jasper zlib libpng netcdf-c netcdf-fortran parallelio esmf fms bacio crtm g2 g2tmpl ip sp w3emc gftl-shared mapl nemsio sfcio sigio w3nco wrf-io; do
  module load "$m" >/dev/null 2>&1 || missing+=("$m")
done
module list 2>&1 || true
if (("${#missing[@]}" > 0)); then
  echo "Some module names were unavailable (ldd below is authoritative): ${missing[*]}"
fi

export OMP_NUM_THREADS=1 OMP_STACKSIZE=1G
export OMPI_ALLOW_RUN_AS_ROOT=1 OMPI_ALLOW_RUN_AS_ROOT_CONFIRM=1
export OMPI_MCA_btl_vader_single_copy_mechanism=none
ulimit -s unlimited

echo "=== Verify FV3 executables and shared libraries ==="
test -x exec/ufs_model
test -x exec/chgres_cube
ldd exec/ufs_model | tee /work/ufs-model-ldd.txt
ldd exec/chgres_cube | tee /work/chgres-ldd.txt
if grep -q "not found" /work/ufs-model-ldd.txt /work/chgres-ldd.txt; then
  echo "::error::An FV3 executable has unresolved shared libraries."
  exit 1
fi

echo "=== Install pinned SRW Python dependencies ==="
python3 -m venv /tmp/srw-python
source /tmp/srw-python/bin/activate
UWTOOLS_COMMIT=1bb756f66debb72ace90329e6191fc402b8f9079
python -m pip install --disable-pip-version-check --no-cache-dir \
  "git+https://github.com/ufs-community/uwtools.git@${UWTOOLS_COMMIT}#subdirectory=src" PyYAML Jinja2 f90nml

echo "=== Generate Southwest experiment ==="
python /work/fscfv3/scripts/make_southwest_config.py "$CYCLE" "$FCST_HOURS" ush/config.yaml
python /work/fscfv3/scripts/set_acoustic_steps.py parm/FV3.input.yml
python ush/generate_FV3LAM_wflow.py --config config.yaml

export EXPTDIR=/work/expt_dirs/southwest
export USHdir=/work/srw/ush
export JOBSdir=/work/srw/jobs
export SCRIPTSdir=/work/srw/scripts
test -d "$EXPTDIR"
cp -f "$USHdir"/wrappers/*.sh "$EXPTDIR"/
cd "$EXPTDIR"

run_task() {
  local task="$1"
  echo
  echo "================================================================"
  echo "STARTING $task"
  echo "================================================================"
  local started ended elapsed
  started=$(date +%s)
  bash "./$task.sh" 2>&1 | tee "$EXPTDIR/log.$task"
  ended=$(date +%s)
  elapsed=$((ended - started))
  printf "COMPLETED %s in %02d:%02d:%02d (hh:mm:ss)\n" "$task" "$((elapsed / 3600))" "$(((elapsed % 3600) / 60))" "$((elapsed % 60))"
}

# Standalone SRW task order: prepare grid, stage forcing, initialize, then run.
run_task run_make_grid
run_task run_get_ics
run_task run_get_lbcs
run_task run_make_orog
# Surface climatology depends only on the grid, so reuse it between runs.
if compgen -G "/work/sfc-cache/*.nc" >/dev/null; then
  echo "Reusing cached surface climatology"
  mkdir -p "$EXPTDIR/sfc_climo"
  cp /work/sfc-cache/*.nc "$EXPTDIR/sfc_climo/"
  python3 "$USHdir/link_fix.py" --path-to-defns "$EXPTDIR/var_defns.yaml" --file-group sfc_climo
  touch "$EXPTDIR/sfc_climo/make_sfc_climo_task_complete.txt"
else
  run_task run_make_sfc_climo
  rm -rf /work/sfc-cache /work/sfc-cache.tmp
  mkdir /work/sfc-cache.tmp
  cp "$EXPTDIR"/sfc_climo/*.nc /work/sfc-cache.tmp/
  chmod -R a+rX /work/sfc-cache.tmp
  mv /work/sfc-cache.tmp /work/sfc-cache
fi
run_task run_make_ics
run_task run_make_lbcs
run_task run_fcst

test -n "$(find "$EXPTDIR" -name 'dynf*.nc' -size +1M -print -quit)" || {
  echo "::error::No forecast output was written."
  exit 1
}
echo "FV3 Southwest forecast completed: $CYCLE, $FCST_HOURS h"

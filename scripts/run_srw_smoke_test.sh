#!/usr/bin/env bash
# Run the official UFS SRW v3.0.0 12-hour FV3-LAM community case.
# This is an integration smoke test on GitHub Actions, not yet the FSCFV3
# Southwest regional configuration.
set -euo pipefail

cd /work/srw

echo "=== Load the same GNU/OpenMPI stack used to build FV3 ==="
source etc/lmod-setup.sh linux
SPACK_MODS=/opt/spack-stack/spack-stack-1.9.2/envs/ufs-wm-env/install/modulefiles
module use "$SPACK_MODS"
[ ! -d "$SPACK_MODS/Core" ] || module use "$SPACK_MODS/Core"

missing=()
for m in stack-gcc stack-openmpi cmake jasper zlib libpng netcdf-c netcdf-fortran parallelio esmf fms bacio crtm g2 g2tmpl ip sp w3emc gftl-shared mapl nemsio sfcio sigio w3nco wrf-io; do
  if ! module load "$m" >/dev/null 2>&1; then missing+=("$m"); fi
done
module list 2>&1 || true
if [ "${#missing[@]}" -gt 0 ]; then
  echo "Some optional module names were unavailable: ${missing[*]}"
fi

export OMP_NUM_THREADS=1
export OMP_STACKSIZE=1G
export OMPI_ALLOW_RUN_AS_ROOT=1
export OMPI_ALLOW_RUN_AS_ROOT_CONFIRM=1
# Docker blocks the ptrace-based shared-memory copy OpenMPI tries by default.
export OMPI_MCA_btl_vader_single_copy_mechanism=none
ulimit -s unlimited

echo "=== Verify executables and libraries ==="
test -x exec/ufs_model
test -x exec/chgres_cube
ldd exec/ufs_model | tee /work/ufs-model-ldd.txt
ldd exec/chgres_cube | tee /work/chgres-ldd.txt
if grep -q "not found" /work/ufs-model-ldd.txt /work/chgres-ldd.txt; then
  echo "::error::An FV3 executable has unresolved shared libraries."
  exit 1
fi

echo "=== Install SRW experiment-generation Python dependencies ==="
python3 -m venv /tmp/srw-python
source /tmp/srw-python/bin/activate
# SRW v3.0.0 requires uwtools 2.3.x. NOAA does not publish it on PyPI, so install
# the v2.3.4 tag from the official repository, pinned by commit.
UWTOOLS_COMMIT=1bb756f66debb72ace90329e6191fc402b8f9079
python -m pip install --disable-pip-version-check --no-cache-dir \
  "git+https://github.com/ufs-community/uwtools.git@${UWTOOLS_COMMIT}#subdirectory=src" PyYAML Jinja2 f90nml

echo "=== Verify official case inputs and static files ==="
FIXROOT=/work/case-data/fix/fix
GFSROOT=/work/case-data/gst/input_model_data/FV3GFS/grib2/2019061518
for d in "$FIXROOT/fix_am" "$FIXROOT/fix_orog" "$FIXROOT/fix_sfc_climo"; do
  test -d "$d" || { echo "::error::Missing fixed-data directory: $d"; exit 1; }
done
for f in "$GFSROOT"/gfs.t18z.pgrb2.0p25.f000 "$GFSROOT"/gfs.t18z.pgrb2.0p25.f006 "$GFSROOT"/gfs.t18z.pgrb2.0p25.f012; do
  test -s "$f" || { echo "::error::Missing required GFS input: $f"; exit 1; }
done

echo "=== Write official 12-hour SRW case configuration ==="
cat > ush/config.yaml <<'YAML'
metadata:
  description: FSCFV3 first FV3-LAM integration smoke test
user:
  RUN_ENVIR: community
  MACHINE: linux
  ACCOUNT: community
platform:
  WORKFLOW_MANAGER: none
  SCHED: none
  NCORES_PER_NODE: 4
  RUN_CMD_UTILS: "mpirun --allow-run-as-root --oversubscribe -n 4"
  RUN_CMD_FCST: 'mpirun --allow-run-as-root --oversubscribe -n ${PE_MEMBER01}'
  # Not "time": SRW also runs this without eval, and the image has no /usr/bin/time.
  RUN_CMD_SERIAL: "env"
  RUN_CMD_POST: ""
  EXTRN_MDL_DATA_STORES: "disk"
  FIXgsm: /work/case-data/fix/fix/fix_am
  FIXaer: /work/case-data/fix/fix/fix_aer
  FIXlut: /work/case-data/fix/fix/fix_lut
  FIXorg: /work/case-data/fix/fix/fix_orog
  FIXsfc: /work/case-data/fix/fix/fix_sfc_climo
workflow:
  EXPT_BASEDIR: /work/expt_dirs
  EXPT_SUBDIR: fscfv3-smoke-2019061518
  EXPTDIR: /work/expt_dirs/fscfv3-smoke-2019061518
  PREEXISTING_DIR_METHOD: delete
  DATE_FIRST_CYCL: '2019061518'
  DATE_LAST_CYCL: '2019061518'
  FCST_LEN_HRS: 12
  CCPP_PHYS_SUITE: FV3_GFS_v16
  PREDEF_GRID_NAME: RRFS_CONUS_25km
  COMPILER: gnu
  SYMLINK_FIX_FILES: true
  VERBOSE: true
task_get_extrn_ics:
  EXTRN_MDL_NAME_ICS: FV3GFS
  FV3GFS_FILE_FMT_ICS: grib2
  USE_USER_STAGED_EXTRN_FILES: true
  EXTRN_MDL_SOURCE_BASEDIR_ICS: '/work/case-data/gst/input_model_data/FV3GFS/grib2/2019061518'
task_get_extrn_lbcs:
  EXTRN_MDL_NAME_LBCS: FV3GFS
  FV3GFS_FILE_FMT_LBCS: grib2
  LBC_SPEC_INTVL_HRS: 6
  USE_USER_STAGED_EXTRN_FILES: true
  EXTRN_MDL_SOURCE_BASEDIR_LBCS: '/work/case-data/gst/input_model_data/FV3GFS/grib2/2019061518'
task_run_fcst:
  OMP_NUM_THREADS_RUN_FCST: 1
  # 3x1 compute ranks + 1 write rank = 4 MPI tasks, matching the runner's 4 cores.
  # (The grid's default is 5x2 + 2 = 12.)
  LAYOUT_X: 3
  LAYOUT_Y: 1
  WRTCMP_write_groups: 1
  WRTCMP_write_tasks_per_group: 1
YAML

echo "=== Generate the SRW experiment ==="
python ush/generate_FV3LAM_wflow.py --config config.yaml

export EXPTDIR=/work/expt_dirs/fscfv3-smoke-2019061518
export USHdir=/work/srw/ush
export JOBSdir=/work/srw/jobs
export SCRIPTSdir=/work/srw/scripts
export OMP_NUM_THREADS=1
test -d "$EXPTDIR"
cp -f "$USHdir"/wrappers/*.sh "$EXPTDIR"/
cd "$EXPTDIR"

run_task() {
  local task="$1"
  echo
  echo "================================================================"
  echo "STARTING $task"
  echo "================================================================"
  bash "./$task.sh" 2>&1 | tee "$EXPTDIR/log.$task"
  echo "COMPLETED $task"
}

# Official SRW standalone task order. Tasks are run sequentially on the
# four-core GitHub-hosted runner to avoid competing for memory.
run_task run_make_grid
run_task run_get_ics
run_task run_get_lbcs
run_task run_make_orog
run_task run_make_sfc_climo
run_task run_make_ics
run_task run_make_lbcs
run_task run_fcst

echo "=== Forecast output inventory ==="
find "$EXPTDIR" -type f -printf '%s %p\n' | sort -nr | head -n 100
echo "=== NetCDF output inventory ==="
find "$EXPTDIR" -type f -name '*.nc' -size +1M -printf '%s %p\n' | sort -nr | head -n 100

cat > "$EXPTDIR/FSCFV3_FV3_FORECAST_COMPLETED.txt" <<EOF
FSCFV3 FV3-LAM smoke forecast completed.
Upstream: ufs-srw-v3.0.0
Case: 2019061518
Grid: RRFS_CONUS_25km
Physics: FV3_GFS_v16
Forecast length: 12 hours
GFS LBC interval: 6 hours (the bundled case provides f000, f006, f012)
EOF

echo "FV3 forecast workflow completed successfully."

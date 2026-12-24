#!/usr/bin/env bash
# Build UFS SRW v3.0.0 (FV3-LAM) inside the NOAA GNU spack-stack container.
# Run from the SRW source root. SRW v3.0.0 has no build_linux_gnu modulefile,
# so modules are loaded here and CMake is called directly instead of devbuild.sh.
set -eo pipefail

source etc/lmod-setup.sh linux
SPACK_MODS=/opt/spack-stack/spack-stack-1.9.2/envs/ufs-wm-env/install/modulefiles
module use "$SPACK_MODS"
[ -d "$SPACK_MODS/Core" ] && module use "$SPACK_MODS/Core"

missing=()
try_load() { module load "$1" >/dev/null 2>&1 && echo "loaded $1" || missing+=("$1"); }

# Compiler and MPI first: they expose the rest of the module tree.
for m in stack-gcc stack-openmpi; do try_load "$m"; done
# Default versions from the image, not the older pins in srw_common.lua.
for m in cmake jasper zlib libpng netcdf-c netcdf-fortran parallelio esmf fms \
         bacio crtm g2 g2tmpl ip sp w3emc gftl-shared mapl nemsio sfcio sigio \
         w3nco wrf-io; do
  try_load "$m"
done
module list 2>&1
# Some may not exist in this image; CMake reports any that are really required.
if [ "${#missing[@]}" -gt 0 ]; then
  echo "WARNING: modules not loaded: ${missing[*]}"
  module -t avail 2>&1
fi

export CC=mpicc CXX=mpicxx FC=mpif90 CMAKE_Platform=linux.gnu
git config --global --add safe.directory '*'

cmake -S . -B build \
  -DBUILD_MACHINE=linux -DAPP=ATM -DCCPP_SUITES=FV3_GFS_v16 \
  -DCMAKE_BUILD_TYPE=RELEASE \
  -DCMAKE_INSTALL_PREFIX="$PWD" -DCMAKE_INSTALL_BINDIR=exec \
  -DBUILD_UFS=ON -DBUILD_UFS_UTILS=ON -DBUILD_UPP=ON \
  2>&1 | tee log.cmake
make -C build -j "$(nproc)" install 2>&1 | tee log.make

test -x exec/ufs_model
test -x exec/chgres_cube
echo "FV3 build succeeded"
ls -lh exec
